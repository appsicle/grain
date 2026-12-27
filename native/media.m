// The main thread owns the window and the Metal bindings. Workers read only
// the immutable asset and cancellation bit.
#import <AVKit/AVKit.h>
@interface GrMedia : NSObject {
@public
  uint32_t index;
  id asset;
  _Atomic BOOL cancelled;
  BOOL video, requested, localMiss, full, online, playing, posterStarted;
  uint32_t attempted;
  PHImageRequestID request, poster;
  id<MTLTexture> texture, fitted;
  AVPlayerView *playerView;
}
@end

static NSMutableDictionary<NSNumber *, GrMedia *> *windowJobs;
static GrMedia *front;
static uint32_t frontSlot;
static uint32_t sides[2] = {UINT32_MAX, UINT32_MAX};
static BOOL mediaDirty, scanningPreview;
static NSOperationQueue *photoDecode, *preloadDecode;
static uint32_t viewWidth = 2240, viewHeight = 1060;
static BOOL zoomDetail, memoryPressure;
enum { MaxWarm = 22, MaxDetail = 8192, PreviewEdge = 1024 };
static uint32_t candidates[MaxWarm], recent[2] = {UINT32_MAX, UINT32_MAX};
static size_t candidateCount;
static NSMutableArray<GrMedia *> *warmPhotos;
static uint64_t photoBudget;
static dispatch_source_t pressure;
static void flushMedia(void);
static AVPlayerView *movie;
static NSRect movieFrame;

@implementation GrMedia
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)obj
                        change:(NSDictionary *)change
                       context:(void *)ctx {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->cancelled)
      return;
    AVPlayer *player = self->playerView.player;
    if (obj == player && player.status == AVPlayerStatusReadyToPlay && !self->playing && player.rate == 0) {
      [player prerollAtRate:1 completionHandler:nil];
    }
    if (self->playing && movie == self->playerView && movie.isReadyForDisplay)
      movie.alphaValue = 1;
  });
}
@end

static void discardJob(GrMedia *job) {
  job->cancelled = YES;
  if (job->request != PHInvalidImageRequestID)
    [gIM cancelImageRequest:job->request];
  if (job->poster != PHInvalidImageRequestID)
    [gIM cancelImageRequest:job->poster];
  if (job->playerView) {
    [job->playerView removeObserver:job forKeyPath:@"readyForDisplay"];
    [job->playerView.player removeObserver:job forKeyPath:@"status"];
    [job->playerView.player cancelPendingPrerolls];
    [job->playerView.player pause];
    [job->playerView removeFromSuperview];
    job->playerView = nil;
  }
}

void gr_stop_movie(void) {
  if (movie && trace)
    fprintf(stderr, "PLAYER position=%.3f status=%ld\n", CMTimeGetSeconds(movie.player.currentTime),
            (long)movie.player.currentItem.status);
  if (front)
    front->playing = NO;
  AVPlayerView *old = movie;
  movie = nil;
  if (!old)
    return;
  old.hidden = YES;
  [gWin makeFirstResponder:gView];
  [old.player pause];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (movie == old)
      return;
    [old removeFromSuperview];
    [old.player seekToTime:kCMTimeZero toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
  });
}
void gr_movie_rect(float x, float y, float w, float h) {
  movieFrame = NSMakeRect(x, y, w, h);
  if (movie && !NSEqualRects(movie.frame, movieFrame))
    movie.frame = movieFrame;
}
static void showPlayer(GrMedia *job) {
  if (front != job || !job->playing || !job->playerView || movie)
    return;
  movie = job->playerView;
  movie.frame = movieFrame;
  movie.hidden = NO;
  movie.alphaValue = movie.isReadyForDisplay ? 1 : 0.001;
  if (!movie.superview)
    [gView addSubview:movie];
  movie.player.muted = YES;
  [movie.player play];
  if (trace)
    fprintf(stderr, "PLAYER started\n");
  pushAsync((GrEvent){19, 0, 1, job->index});
}
void gr_play_movie(uint32_t i) {
  if (!front || front->index != i || !front->video) {
    pushAsync((GrEvent){19, 0, 0, i});
    return;
  }
  front->playing = YES;
  mediaDirty = YES;
}

static void prepareClip(GrMedia *job) {
  if (job->playerView) {
    showPlayer(job);
    return;
  }
  if (job->requested || (job->localMiss && job != front))
    return;
  job->requested = YES;
  job->online = job == front;
  void (^complete)(AVPlayerItem *) = ^(AVPlayerItem *item) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (job->cancelled)
        return;
      job->request = PHInvalidImageRequestID;
      if (!item) {
        job->requested = NO;
        job->localMiss = YES;
        if (job == front) {
          if (!job->online)
            prepareClip(job);
          else if (job->playing) {
            job->playing = NO;
            pushAsync((GrEvent){19, 0, 0, job->index});
          }
        }
        return;
      }
      // Prepare a paused first frame. No speculative clip is attached or played.
      AVPlayerView *v = [[AVPlayerView alloc] initWithFrame:NSMakeRect(0, 0, 640, 360)];
      v.wantsLayer = YES;
      v.layer.cornerRadius = 10;
      v.layer.masksToBounds = YES;
      v.controlsStyle = AVPlayerViewControlsStyleFloating;
      v.player = [AVPlayer playerWithPlayerItem:item];
      v.player.muted = YES;
      job->playerView = v;
      [v addObserver:job forKeyPath:@"readyForDisplay" options:0 context:nil];
      [v.player addObserver:job forKeyPath:@"status" options:NSKeyValueObservingOptionInitial context:nil];
      if (job == front)
        showPlayer(job);
    });
  };
  if ([job->asset isKindOfClass:NSString.class]) {
    BOOL opened = job->online;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      if (!job->cancelled)
        complete(opened || localFile(job->asset)
                     ? [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:job->asset]] : nil);
    });
    return;
  }
  PHVideoRequestOptions *options = [PHVideoRequestOptions new];
  options.deliveryMode = PHVideoRequestOptionsDeliveryModeHighQualityFormat;
  options.networkAccessAllowed = job->online;
  job->request = [gIM requestPlayerItemForVideo:job->asset
                                        options:options
                                  resultHandler:^(AVPlayerItem *item, NSDictionary *info) {
                                    complete(item);
                                  }];
}

// The long edge of the fitted image in physical screen pixels. Leave a little
// room for tilt and spring motion. Bucket changes so resizing can reuse a decode.
static uint32_t originalEdge(uint32_t i) { return MIN(MaxDetail, MAX(row(i)->w, row(i)->h)); }
static uint32_t screenEdge(uint32_t i) {
  double w = MAX(1, row(i)->w), h = MAX(1, row(i)->h);
  double pixels = MAX(w, h) * MIN(viewWidth / w, viewHeight / h);
  uint32_t size = MAX(1280, (uint32_t)ceil(pixels * 1.08 / 256.0) * 256);
  return MIN(size, originalEdge(i));
}
static uint32_t longEdge(id<MTLTexture> texture) { return (uint32_t)MAX(texture.width, texture.height); }
static BOOL sharp(GrMedia *job) {
  return job->texture && (job->full || longEdge(job->texture) >= screenEdge(job->index));
}

void gr_viewport(uint32_t w, uint32_t h) {
  if (!w || !h || (viewWidth == w && viewHeight == h))
    return;
  viewWidth = w;
  viewHeight = h;
  mediaDirty = YES;
}

void gr_detail(uint32_t i) {
  if (!front || front->index != i || front->video || scanningPreview || zoomDetail)
    return;
  zoomDetail = YES;
  beginMedia(i, frontSlot, YES);
  mediaDirty = YES;
}

// A late poster or a smaller resize must never replace the sharper texture.
static void publish(GrMedia *job, id<MTLTexture> texture, BOOL full) {
  if (!texture || job->cancelled || job->full || (job->texture && longEdge(texture) < longEdge(job->texture)))
    return;
  // Returning to fit after zoom shouldn't evict an entire row of neighbors.
  if (full && sharp(job) && longEdge(job->texture) < longEdge(texture))
    job->fitted = job->texture;
  job->texture = texture;
  job->full = full;
  if (job != front)
    return;
  uint32_t slot = frontSlot;
  gBig[slot] = texture;
  readyBig[slot] = job->index;
  finalBig[slot] = full;
  pushAsync((GrEvent){EvBig, 0, job->index, slot, sharp(job), 0, texture.width, texture.height});
}

static void prepareImage(GrMedia *job);
static void pumpPhotos(void);
static void finishImage(GrMedia *job, id<MTLTexture> texture) {
  if (job->cancelled)
    return;
  job->request = PHInvalidImageRequestID;
  job->requested = NO;
  if (texture)
    publish(job, texture, longEdge(texture) >= originalEdge(job->index));
  if (!texture || longEdge(texture) < job->attempted) {
    job->localMiss = YES;
    // A failed local request may be retried online only on explicit selection.
    if (!job->online)
      job->attempted = 0;
  }
  if (job == front && !scanningPreview)
    prepareImage(job); // zoom or selection may have happened mid-request
  pumpPhotos();
}

static void prepareImage(GrMedia *job) {
  BOOL selected = job == front && !scanningPreview;
  BOOL detail = selected && zoomDetail;
  BOOL file = [job->asset isKindOfClass:NSString.class];
  uint32_t original = originalEdge(job->index);
  // Optimized Photos libraries often have a 1024px derivative locally, but
  // request the cloud asset even for 1080px. Get that first, then refine.
  BOOL preview = !file && !detail && !job->texture && !job->localMiss && original > PreviewEdge;
  uint32_t cap = preview ? PreviewEdge : detail ? original : screenEdge(job->index);
  if (job->requested || job->full || (job->localMiss && !selected) ||
      (cap < original && job->texture && longEdge(job->texture) >= cap) || job->attempted >= cap)
    return;
  job->requested = YES;
  job->attempted = cap;
  job->online = selected && !preview;
  NSOperationQueue *queue = selected ? photoDecode : preloadDecode;
  if (file) {
    [queue addOperationWithBlock:^{
      @autoreleasepool {
        if (job->cancelled)
          return;
        CGImageRef im = selected || localFile(job->asset) ? loadImage(job->asset, cap) : NULL;
        id<MTLTexture> texture = im && !job->cancelled ? texFromImage(im, cap) : nil;
        if (im)
          CGImageRelease(im);
        dispatch_async(dispatch_get_main_queue(), ^{
          finishImage(job, texture);
        });
      }
    }];
    return;
  }
  PHImageRequestOptions *opt = [PHImageRequestOptions new];
  opt.networkAccessAllowed = job->online;
  opt.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
  opt.resizeMode = PHImageRequestOptionsResizeModeExact;
  CGSize target =
      cap >= MAX(row(job->index)->w, row(job->index)->h) ? PHImageManagerMaximumSize : CGSizeMake(cap, cap);
  job->request = [gIM requestImageForAsset:job->asset
                                targetSize:target
                               contentMode:PHImageContentModeAspectFit
                                   options:opt
                             resultHandler:^(NSImage *im, NSDictionary *info) {
                               if (job->cancelled || (im && [info[PHImageResultIsDegradedKey] boolValue]))
                                 return;
                               [queue addOperationWithBlock:^{
                                 @autoreleasepool {
                                   if (job->cancelled)
                                     return;
                                   CGImageRef cg = [im CGImageForProposedRect:NULL context:nil hints:nil];
                                   id<MTLTexture> texture = cg ? texFromImage(cg, cap) : nil;
                                   dispatch_async(dispatch_get_main_queue(), ^{
                                     finishImage(job, texture);
                                   });
                                 }
                               }];
                             }];
}

// Scrubbing and video posters use the local derivative too. FastFormat can
// return only 64px, smaller than the image already in the filmstrip.
static void preparePoster(GrMedia *job) {
  if (job->texture || job->posterStarted || (!job->video && (!scanningPreview || job->requested)))
    return;
  job->posterStarted = YES;
  if ([job->asset isKindOfClass:NSString.class]) {
    [photoDecode addOperationWithBlock:^{
      @autoreleasepool {
        if (job->cancelled)
          return;
        fetchLocal(job->asset, 1200, ^(CGImageRef cg, BOOL last) {
          if (cg && !job->cancelled) {
            id<MTLTexture> texture = texFromImage(cg, 1200);
            dispatch_async(dispatch_get_main_queue(), ^{
              publish(job, texture, NO);
            });
          }
        });
      }
    }];
    return;
  }
  PHImageRequestOptions *opt = [PHImageRequestOptions new];
  opt.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
  opt.resizeMode = PHImageRequestOptionsResizeModeExact;
  opt.networkAccessAllowed = NO;
  job->poster = [gIM requestImageForAsset:job->asset
                               targetSize:CGSizeMake(PreviewEdge, PreviewEdge)
                              contentMode:PHImageContentModeAspectFit
                                  options:opt
                            resultHandler:^(NSImage *im, NSDictionary *info) {
                              if (job->cancelled || !im)
                                return;
                              [photoDecode addOperationWithBlock:^{
                                @autoreleasepool {
                                  if (job->cancelled)
                                    return;
                                  CGImageRef cg = [im CGImageForProposedRect:NULL context:nil hints:nil];
                                  if (!cg)
                                    return;
                                  id<MTLTexture> texture = texFromImage(cg, PreviewEdge);
                                  dispatch_async(dispatch_get_main_queue(), ^{
                                    publish(job, texture, NO);
                                  });
                                }
                              }];
                            }];
}
static void startPhotoPool(void) {
  if (windowJobs)
    return;
  windowJobs = [NSMutableDictionary new];
  warmPhotos = [NSMutableArray new];
  // A click never has to queue behind the rest of the grid.
  photoDecode = [NSOperationQueue new];
  photoDecode.maxConcurrentOperationCount = 2;
  photoDecode.qualityOfService = NSQualityOfServiceUserInitiated;
  preloadDecode = [NSOperationQueue new];
  preloadDecode.maxConcurrentOperationCount = 2;
  preloadDecode.qualityOfService = NSQualityOfServiceUtility;
  photoBudget = MIN(256ull << 20, NSProcessInfo.processInfo.physicalMemory / 128);
  pressure = dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE, 0,
                                    DISPATCH_MEMORYPRESSURE_NORMAL | DISPATCH_MEMORYPRESSURE_WARN |
                                        DISPATCH_MEMORYPRESSURE_CRITICAL,
                                    dispatch_get_main_queue());
  dispatch_source_set_event_handler(pressure, ^{
    memoryPressure = (dispatch_source_get_data(pressure) & DISPATCH_MEMORYPRESSURE_NORMAL) == 0;
    mediaDirty = YES;
    flushMedia();
  });
  dispatch_resume(pressure);
}

static GrMedia *jobFor(uint32_t i) {
  GrMedia *job = windowJobs[@(i)];
  if (job)
    return job;
  startPhotoPool();
  job = [GrMedia new];
  job->index = i;
  job->asset = gAssets[i];
  job->request = job->poster = PHInvalidImageRequestID;
  job->video = (row(i)->flags & FVideo) != 0;
  for (uint32_t s = 0; s < 4; s++) {
    if (readyBig[s] == i && !job->video && (finalBig[s] || longEdge(gBig[s]) >= screenEdge(i))) {
      job->texture = gBig[s];
      job->full = finalBig[s];
      break;
    }
  }
  windowJobs[@(i)] = job;
  return job;
}

void gr_prefetch(const uint32_t *ids, size_t count) {
  candidateCount = MIN(count, MaxWarm);
  if (candidateCount)
    memcpy(candidates, ids, candidateCount * sizeof *ids);
  mediaDirty = YES;
}

void gr_nearby(uint32_t prev, uint32_t next) {
  sides[0] = prev;
  sides[1] = next;
  mediaDirty = YES;
}
void gr_clear_media(void) {
  gr_stop_movie();
  front = nil;
  candidateCount = 0;
  scanningPreview = NO;
  gr_nearby(UINT32_MAX, UINT32_MAX);
}

static uint32_t selectMedia(uint32_t i, uint32_t slot, BOOL quick) {
  if (i >= gAssets.count || slot >= 4)
    return 0;
  if (!quick)
    beginMedia(i, slot, NO);
  else
    mediaStart = 0;
  zoomDetail = NO;
  scanningPreview = quick;
  if (quick || slot == 3)
    gr_nearby(UINT32_MAX, UINT32_MAX);
  front = jobFor(i);
  if (!quick && !front->video && slot < 3 && recent[0] != i) {
    recent[1] = recent[0];
    recent[0] = i;
  }
  frontSlot = slot;
  mediaDirty = YES;
  readyBig[slot] = UINT32_MAX;
  finalBig[slot] = NO;
  if (trace && (slot == 3 || !quick))
    fprintf(stderr, "CACHE %s %s\n", quick ? "scrub" : front->video ? "video" : "photo",
            front->video ? (front->playerView ? "hit" : "miss") : (sharp(front) ? "hit" : "miss"));
  if (!front->texture) {
    gBig[slot] = emptyBig;
    return 0;
  }
  readyBig[slot] = i;
  finalBig[slot] = front->full;
  gBig[slot] = front->texture;
  return sharp(front) ? 1 : 2;
}
uint32_t gr_quick(uint32_t i, uint32_t slot) { return selectMedia(i, slot, YES); }
uint32_t gr_big(uint32_t i, uint32_t slot) { return selectMedia(i, slot, NO); }

// Bound the actual PhotoKit requests too. A local miss gives up its lane
// immediately, and a selected photo gets its own lane outside this queue.
static void pumpPhotos(void) {
  int available = 2;
  for (GrMedia *job in warmPhotos)
    if (job->requested)
      --available;
  // Fill the whole strip before upgrading neighbors that already have an image.
  for (int pass = 0; pass < 2; ++pass) {
    for (GrMedia *job in warmPhotos) {
      if (available <= 0)
        return;
      if (job->requested || job->cancelled || job == front || (job->texture != nil) != (pass == 1))
        continue;
      prepareImage(job);
      if (job->requested)
        --available;
    }
  }
}

// Reserve the fitted photo including all mip levels. Keep a zoomed texture
// only when its actual allocation fits. Never pay for a second copy.
static uint64_t warmBytes(uint32_t i, GrMedia *job) {
  double w = MAX(1, row(i)->w), h = MAX(1, row(i)->h);
  double ratio = screenEdge(i) / MAX(w, h);
  uint64_t estimate = (uint64_t)(w * h * ratio * ratio * 16.0 / 3.0) + 65536;
  return job && job->texture ? MAX(estimate, job->texture.allocatedSize) : estimate;
}

// Metal retains a submitted frame. Drop bindings as soon as the outgoing
// slide or close animation ends, even when no new photo has been selected.
static void releaseUnusedSlots(uint32_t visible) {
  for (uint32_t k = 0; k < 4; ++k) {
    if ((visible & (1u << k)) || (front && k == frontSlot) || readyBig[k] == UINT32_MAX)
      continue;
    readyBig[k] = UINT32_MAX;
    finalBig[k] = NO;
    gBig[k] = emptyBig;
  }
}

static void flushMedia(void) {
  if (!mediaDirty)
    return;
  mediaDirty = NO;
  if (!windowJobs && !candidateCount && !front && sides[0] == UINT32_MAX && sides[1] == UINT32_MAX)
    return;
  startPhotoPool();
  if (memoryPressure && !front)
    releaseUnusedSlots(0);
  [warmPhotos removeAllObjects];
  uint64_t remaining = memoryPressure ? 0 : photoBudget;
  for (size_t j = 0; remaining && j < candidateCount + 4; j++) {
    uint32_t i = j < 2 ? sides[j] : j < 4 ? recent[j - 2] : candidates[j - 4];
    if (i >= gAssets.count || (front && i == front->index) || row(i)->flags & FVideo)
      continue;
    GrMedia *job = windowJobs[@(i)];
    if (job && job->fitted) {
      job->texture = job->fitted;
      job->fitted = nil;
      job->full = NO;
      job->attempted = longEdge(job->texture);
    }
    BOOL revisiting = j == 2 || j == 3;
    if (revisiting && (!job || !job->texture))
      continue; // never initiate speculative work just to keep a history
    if (job && [warmPhotos containsObject:job])
      continue;
    uint64_t cost = warmBytes(i, job);
    if (cost > remaining)
      continue;
    if (job && job->online && (job->requested || !sharp(job))) {
      // Cancel work for the old selection without throwing away the local
      // copy. A late response belongs to the discarded job, never this one.
      discardJob(job);
      [windowJobs removeObjectForKey:@(i)];
      if (job->texture) {
        GrMedia *kept = jobFor(i);
        kept->texture = job->texture;
        kept->full = job->full;
        kept->localMiss = job->localMiss;
      }
    }
    [warmPhotos addObject:jobFor(i)];
    remaining -= cost;
  }
  for (NSNumber *key in windowJobs.allKeys) {
    GrMedia *job = windowJobs[key];
    BOOL clip =
        job->video && (job->index == sides[0] || job->index == sides[1]) && (!job->online || job->playerView);
    if (job == front || clip || [warmPhotos containsObject:job])
      continue;
    discardJob(job);
    [windowJobs removeObjectForKey:key];
  }
  if (front) {
    if (!scanningPreview) {
      if (front->video)
        prepareClip(front);
      else
        prepareImage(front);
    }
    preparePoster(front);
  }
  for (int j = 0; j < 2; j++) {
    uint32_t i = sides[j];
    if (i < gAssets.count && (!front || i != front->index) && (row(i)->flags & FVideo))
      prepareClip(jobFor(i));
  }
  pumpPhotos();
}
