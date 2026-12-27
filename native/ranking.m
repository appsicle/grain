// This file shares PhotoKit's read-only fetch path in library.m. Only the 10
// summary numbers per shot are cached. No landmarks or face crops leave judge().
#include "judge.m"

typedef struct {
  float f[JN];
} Features;
static NSOperationQueue *rankQueue;
static dispatch_queue_t scoreIO;
static NSMutableDictionary<NSString *, NSData *> *scores; // scoreIO only
static NSMutableDictionary<NSNumber *, NSData *> *ranked; // main thread only
static float weights[JN];
static NSString *weightsKey;
static BOOL pendingSave;
static _Atomic uint32_t watching = UINT32_MAX;
static uint32_t completedRanks, totalRanks;

static NSString *rankKey(uint32_t first, uint32_t n) {
  NSMutableString *key = [NSMutableString new];
  for (uint32_t i = first; i < first + n; i++) {
    PHAsset *a = gAssets[i];
    [key appendFormat:@"%@/%.3f|", idOf(i), [a isKindOfClass:PHAsset.class] ? a.modificationDate.timeIntervalSince1970 : 0];
  }
  return key;
}

static void analyzeStack(uint32_t first, uint32_t n, NSString *key, NSString *path) {
  [rankQueue addOperationWithBlock:^{
    @autoreleasepool {
      Judged *items = calloc(n, sizeof(Judged));
      __block BOOL complete = YES;
      for (uint32_t j = 0; j < n; j++) {
        @autoreleasepool {
          fetchLocal(gAssets[first + j], 960, ^(CGImageRef im, BOOL last) {
            if (!im)
              complete = NO;
            else
              judge(im, &items[j]);
          });
        }
      }
      NSMutableData *result = [NSMutableData dataWithLength:n * sizeof(Features)];
      float *sc = calloc(n, sizeof(float));
      judge_best(items, n, kJudge, sc, result.mutableBytes, NULL);
      free(sc);
      free(items);
      dispatch_async(scoreIO, ^{
        if (complete) {
          scores[key] = result;
          if (!pendingSave) {
            pendingSave = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * 2), scoreIO, ^{
              [scores writeToFile:path atomically:YES];
              pendingSave = NO;
            });
          }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
          ranked[@(first)] = complete ? result : [NSData data];
          completedRanks++;
          if (watching == first) {
            push((GrEvent){15, 0, first});
            wake();
          }
          if (completedRanks == totalRanks && trace)
            fprintf(stderr, "RANKED %u\n", completedRanks);
        });
      });
    }
  }];
}

void gr_rank(const uint32_t *ranges, size_t len) {
  if (!len || rankQueue || getenv("GRAIN_BENCH"))
    return;
  ranked = [NSMutableDictionary new];
  rankQueue = [NSOperationQueue new];
  rankQueue.maxConcurrentOperationCount = 2;
  rankQueue.qualityOfService = NSQualityOfServiceUtility;
  if (!scoreIO) scoreIO = dispatch_queue_create(
      "grain.score", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
  NSString *path = [gData stringByAppendingPathComponent:gDev_ ? @"dev-scores-v1.plist" : @"scores-v1.plist"];
  weightsKey = gDev_ ? @"testWeights1" : @"weights1";
  NSData *saved = [NSUserDefaults.standardUserDefaults dataForKey:weightsKey];
  memcpy(weights, !gDev_ && saved.length == sizeof weights ? saved.bytes : kJudge, sizeof weights);
  NSData *copy = [NSData dataWithBytes:ranges length:len * sizeof *ranges];
  totalRanks = (uint32_t)(len / 2);
  dispatch_async(scoreIO, ^{
    const uint32_t *r = copy.bytes;
    scores = [NSMutableDictionary dictionaryWithContentsOfFile:path] ?: [NSMutableDictionary new];
    NSMutableDictionary *hits = [NSMutableDictionary new];
    for (size_t k = 0; k + 1 < len; k += 2) {
      @autoreleasepool {
        uint32_t first = r[k], n = r[k + 1];
        if (!n || (size_t)first + n > gAssets.count)
          continue;
        NSString *key = rankKey(first, n);
        NSData *data = scores[key];
        if (data.length == n * sizeof(Features))
          hits[@(first)] = data;
        else
          analyzeStack(first, n, key, path);
      }
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      [ranked addEntriesFromDictionary:hits];
      completedRanks += (uint32_t)hits.count;
      if (trace)
        fprintf(stderr, "RANK_CACHE %lu %u\n", (unsigned long)hits.count, totalRanks);
      if (hits[@(watching)]) {
        push((GrEvent){15, 0, watching});
        wake();
      }
    });
  });
}

// High byte = reason. Low 24 bits = one-based position. Zero means still preparing.
uint32_t gr_best(uint32_t first, const uint8_t *marks, size_t n) {
  watching = first;
  NSData *data = ranked[@(first)];
  if (!data)
    return 0;
  if (!n || data.length != n * sizeof(Features))
    return UINT32_MAX;
  const Features *f = data.bytes;
  float top = -INFINITY, second = -INFINITY;
  uint32_t best = 0, runner = 0;
  for (uint32_t i = 0; i < n; i++) {
    if (marks[i])
      continue;
    float score = 0;
    for (int j = f[i].f[9] > 0 ? 0 : 6; j < JN; j++)
      score += f[i].f[j] * weights[j];
    if (score > top) {
      runner = best;
      second = top;
      top = score;
      best = i;
    } else if (score > second) {
      runner = i;
      second = score;
    }
  }
  uint32_t why = isfinite(second) ? 0 : 10;
  if (isfinite(second) && top - second > .15) {
    static const uint8_t reasons[JN] = {1, 2, 8, 4, 4, 3, 3, 6, 7, 5};
    float gain = .1;
    for (int j = f[best].f[9] > 0 ? 0 : 6; j < JN; j++) {
      float delta = weights[j] * (f[best].f[j] - f[runner].f[j]);
      if (delta > gain) {
        gain = delta;
        why = reasons[j];
      }
    }
  }
  return (why << 24) | (best + 1);
}

// A bounded pairwise preference update after an explicit override only.
void gr_prefer(uint32_t first, uint32_t keep, uint32_t over) {
  NSData *data = ranked[@(first)];
  const Features *f = data.bytes;
  if (keep == over || MAX(keep, over) >= data.length / sizeof(Features))
    return;
  for (int j = 0; j < JN; j++) {
    float step = .18f * (f[keep].f[j] - f[over].f[j]);
    weights[j] = clampf(weights[j] + step, .7f * kJudge[j], 1.4f * kJudge[j]);
  }
  if (!gDev_)
    [NSUserDefaults.standardUserDefaults setObject:[NSData dataWithBytes:weights length:sizeof weights]
                                            forKey:weightsKey];
}

// Drain producers before reusing a row number. No disk or Vision wait on
// the window thread. In-flight photo requests own immutable, cancelled jobs.
uint32_t gr_swap_sources(void) {
  if (!gNextCatalog || gDraining || gState!=2) return 0;
  NSArray *items=gNextCatalog;
  gNextCatalog=nil;
  gDraining=YES;
  gState=3;
  gSearch=nil;
  gr_clear_media();
  for(GrMedia *job in windowJobs.allValues) discardJob(job);
  [windowJobs removeAllObjects];
  [warmPhotos removeAllObjects];
  recent[0]=recent[1]=UINT32_MAX;
  for(int i=0;i<4;i++){readyBig[i]=UINT32_MAX;finalBig[i]=NO;}
  pending.count=0;
  for (int i=0;i<1152;i++) gWant[i]=UINT32_MAX;
  watching=UINT32_MAX;
  dispatch_async(gLoadQ, ^{
    dispatch_sync(gThumbQ, ^{});
    dispatch_sync(gTagQ, ^{});
    dispatch_sync(gRequests, ^{});
    [gMidQ cancelAllOperations];
    [gMidQ waitUntilAllOperationsAreFinished];
    if(scoreIO) dispatch_sync(scoreIO, ^{});
    [rankQueue cancelAllOperations];
    [rankQueue waitUntilAllOperationsAreFinished];
    if(scoreIO) dispatch_sync(scoreIO, ^{
      if(pendingSave) [scores writeToFile:[gData stringByAppendingPathComponent:@"scores-v1.plist"] atomically:YES];
    });
    dispatch_async(dispatch_get_main_queue(), ^{
      rankQueue=nil;
      ranked=nil;
      totalRanks=completedRanks=0;
      currentAlbum=nil;
      albumRows=nil;
      assetIndices=nil;
      dispatch_async(gLoadQ, ^{grLoad(items);});
    });
  });
  return 1;
}
