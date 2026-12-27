// PhotoKit writes always use the immutable item list captured at the click.
// IDs 1...7 mean download, favorite, unfavorite, add, delete, remove from album, open in Google.
#import <AVKit/AVKit.h>
static PHAssetCollection *currentAlbum;
static NSDictionary<NSString *, NSNumber *> *assetIndices;
static NSData *albumRows;
static NSString *albumTitle;
static NSOperationQueue *downloads;
static _Atomic BOOL cancelDownload;
static _Atomic uint32_t exportDone, exportOK;

static BOOL simulated(void) { return gDev_ || getenv("GRAIN_SCRIPT") || getenv("GRAIN_BENCH") || getenv("GRAIN_SHOT"); }
static BOOL grReviewGoogle(uint32_t op, const uint32_t *ix, size_t n, BOOL cleanup);
static void doneBulk(uint32_t op, uint32_t status, uint32_t count) {
  pushAsync((GrEvent){17, op, status, count});
}

// Export into a fresh directory. A single item may include an image, a
// paired motion resource for Live Photos, or an alternate RAW resource.
static BOOL saveOriginal(id asset, NSURL *dir, uint32_t seq) {
  if ([asset isKindOfClass:NSString.class]) {
    NSURL *source = [NSURL fileURLWithPath:asset];
    NSString *name = [NSString stringWithFormat:@"%05u - %@", seq, source.lastPathComponent];
    return [NSFileManager.defaultManager copyItemAtURL:source
                                                 toURL:[dir URLByAppendingPathComponent:name]
                                                 error:nil];
  }
  BOOL primary = NO;
  for (PHAssetResource *res in [PHAssetResource assetResourcesForAsset:asset]) {
    if (res.type != PHAssetResourceTypePhoto && res.type != PHAssetResourceTypeVideo &&
        res.type != PHAssetResourceTypePairedVideo && res.type != PHAssetResourceTypeAlternatePhoto)
      continue;
    if (res.type == PHAssetResourceTypePhoto || res.type == PHAssetResourceTypeVideo)
      primary = YES;
    NSString *name = [NSString stringWithFormat:@"%05u - %@", seq, res.originalFilename.lastPathComponent];
    NSURL *dest = [dir URLByAppendingPathComponent:name];
    if ([NSFileManager.defaultManager fileExistsAtPath:dest.path])
      return NO;
    NSURL *part = [dir URLByAppendingPathComponent:[@"." stringByAppendingString:NSUUID.UUID.UUIDString]];
    PHAssetResourceRequestOptions *opts = [PHAssetResourceRequestOptions new];
    opts.networkAccessAllowed = YES;
    dispatch_semaphore_t gate = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    [PHAssetResourceManager.defaultManager
        writeDataForAssetResource:res
                           toFile:part
                          options:opts
                completionHandler:^(NSError *err) {
                  ok = !err && [NSFileManager.defaultManager moveItemAtURL:part toURL:dest error:nil];
                  if (!ok)
                    [NSFileManager.defaultManager removeItemAtURL:part error:nil];
                  dispatch_semaphore_signal(gate);
                }];
    dispatch_semaphore_wait(gate, DISPATCH_TIME_FOREVER);
    if (!ok)
      return NO;
  }
  return primary;
}
static void exportInto(NSArray *assets, NSURL *folder) {
  NSString *stamp = [NSDateFormatter localizedStringFromDate:NSDate.date
                                                   dateStyle:NSDateFormatterShortStyle
                                                   timeStyle:NSDateFormatterMediumStyle];
  NSString *name = [NSString
      stringWithFormat:@"Grain %@ - %@", [stamp stringByReplacingOccurrencesOfString:@"/" withString:@"-"],
                       [NSUUID.UUID.UUIDString substringToIndex:6]];
  NSURL *dir = [folder URLByAppendingPathComponent:[name stringByReplacingOccurrencesOfString:@":"
                                                                                   withString:@"."]
                                       isDirectory:YES];
  if (![NSFileManager.defaultManager createDirectoryAtURL:dir
                              withIntermediateDirectories:NO
                                               attributes:@{
                                                 NSFilePosixPermissions : @0700
                                               }
                                                    error:nil]) {
    doneBulk(1, 2, 0);
    return;
  }
  exportDone = exportOK = 0;
  downloads = [NSOperationQueue new];
  downloads.maxConcurrentOperationCount = 2;
  downloads.qualityOfService = NSQualityOfServiceUtility;
  uint32_t n = (uint32_t)assets.count;
  for (uint32_t k = 0; k < n; k++) {
    [downloads addOperationWithBlock:^{
      @autoreleasepool {
        if (!cancelDownload && saveOriginal(assets[k], dir, k + 1))
          exportOK++;
        uint32_t count = ++exportDone;
        if (count == n) {
          if (trace)
            fprintf(stderr, "EXPORTED %u %u\n", exportOK, n);
          doneBulk(1, exportOK == n ? 1 : 4, exportOK);
        } else if (!cancelDownload && (n < 100 || count % 10 == 0))
          pushAsync((GrEvent){18, 0, count, n});
      }
    }];
  }
}
void gr_cancel_export(void) { cancelDownload = YES; }

static void startExport(NSArray *items, NSURL *folder) {
  cancelDownload = NO;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    exportInto(items, folder);
  });
}

static void chooseExport(NSArray *items) {
  if (simulated()) {
    const char *dir = getenv("GRAIN_TEST_EXPORT");
    if (gDev_ && dir)
      startExport(items, [NSURL fileURLWithPath:@(dir) isDirectory:YES]);
    else
      doneBulk(1, 3, 0);
    return;
  }
  NSOpenPanel *panel = NSOpenPanel.openPanel;
  panel.canChooseDirectories = YES;
  panel.canChooseFiles = NO;
  panel.canCreateDirectories = YES;
  panel.prompt = @"Download Originals";
  panel.message = [NSString
      stringWithFormat:@"Save %lu originals in a new Grain folder. Live Photos include the motion clip.",
                       (unsigned long)items.count];
  [panel beginSheetModalForWindow:gWin
                completionHandler:^(NSModalResponse response) {
                  if (response == NSModalResponseOK)
                    startExport(items, panel.URL);
                  else
                    doneBulk(1, 0, 0);
                }];
}

static void applyPhotoChanges(uint32_t op, NSArray<PHAsset *> *items, PHAssetCollection *album,
                              NSString *newTitle) {
  if (simulated()) {
    doneBulk(op, 3, 0);
    return;
  }
  __block BOOL applied = YES;
  [PHPhotoLibrary.sharedPhotoLibrary
      performChanges:^{
        if (op == 5)
          [PHAssetChangeRequest deleteAssets:items];
        else if (op == 2 || op == 3) {
          for (PHAsset *a in items)
            [PHAssetChangeRequest changeRequestForAsset:a].favorite = (op == 2);
        } else if (op == 4 || op == 6) {
          PHAssetCollectionChangeRequest *change =
              album ? [PHAssetCollectionChangeRequest changeRequestForAssetCollection:album]
                    : (newTitle.length ? [PHAssetCollectionChangeRequest
                                             creationRequestForAssetCollectionWithTitle:newTitle]
                                       : nil);
          if (!change) {
            applied = NO;
            return;
          }
          if (op == 4)
            [change addAssets:items];
          else
            [change removeAssets:items];
        } else
          applied = NO;
      }
      completionHandler:^(BOOL ok, NSError *error) {
        doneBulk(op, ok && applied ? 1 : 2, (uint32_t)items.count);
      }];
}
// PhotoKit can throw for unsupported edits. Check the full batch before
// creating any change requests, off the event loop.
static void updatePhotos(uint32_t op, NSArray<PHAsset *> *items, PHAssetCollection *album,
                         NSString *newTitle) {
  if (simulated()) {
    doneBulk(op, 3, 0);
    return;
  }
  dispatch_async(gLoadQ, ^{
    if (op == 2 || op == 3) {
      for (PHAsset *a in items) {
        if (![a canPerformEditOperation:PHAssetEditOperationProperties]) {
          doneBulk(op, 5, 0);
          return;
        }
      }
    } else if ((op == 6 && ![album canPerformEditOperation:PHCollectionEditOperationRemoveContent]) ||
               (op == 4 && album && ![album canPerformEditOperation:PHCollectionEditOperationAddContent])) {
      doneBulk(op, 5, 0);
      return;
    }
    applyPhotoChanges(op, items, album, newTitle);
  });
}

static void showDelete(NSArray *items, BOOL cleanup, NSUInteger videos) {
  NSAlert *a = [NSAlert new];
  a.alertStyle = NSAlertStyleWarning;
  a.messageText =
      [NSString stringWithFormat:@"Delete %lu items from Apple Photos?", (unsigned long)items.count];
  a.informativeText =
      [NSString stringWithFormat:@"Includes %lu photos and %lu videos. This also removes them from iCloud "
                                 @"Photos and your synced devices. You can recover them in Recently Deleted.",
                                 (unsigned long)(items.count - videos), (unsigned long)videos];
  [a addButtonWithTitle:@"Cancel"];
  NSButton *remove = [a addButtonWithTitle:@"Delete"];
  remove.hasDestructiveAction = YES;
  [a beginSheetModalForWindow:gWin
            completionHandler:^(NSModalResponse response) {
              if (response != NSAlertSecondButtonReturn) {
                if (cleanup)
                  pushAsync((GrEvent){EvDeleted});
                else
                  doneBulk(5, 0, 0);
              } else if (cleanup) {
                [PHPhotoLibrary.sharedPhotoLibrary
                    performChanges:^{
                      [PHAssetChangeRequest deleteAssets:items];
                    }
                    completionHandler:^(BOOL ok, NSError *error) {
                      pushAsync((GrEvent){EvDeleted, 0, ok, ok ? 0 : 2});
                    }];
              } else
                updatePhotos(5, items, nil, nil);
            }];
}
static void confirmDelete(NSArray *items, BOOL cleanup) {
  if (simulated()) {
    if (cleanup)
      push((GrEvent){EvDeleted, 0, 0, 1});
    else
      doneBulk(5, 3, 0);
    return;
  }
  dispatch_async(gLoadQ, ^{
    NSUInteger videos = 0;
    for (PHAsset *asset in items) {
      if (![asset isKindOfClass:PHAsset.class] || ![asset canPerformEditOperation:PHAssetEditOperationDelete]) {
        if (cleanup)
          pushAsync((GrEvent){EvDeleted, 0, 0, 3});
        else
          doneBulk(5, 5, 0);
        return;
      }
      if (asset.mediaType == PHAssetMediaTypeVideo)
        videos++;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      showDelete(items, cleanup, videos);
    });
  });
}
static void readAlbum(PHAssetCollection *album) {
  dispatch_async(gLoadQ, ^{
    if (!assetIndices) {
      NSMutableDictionary *map = [NSMutableDictionary dictionaryWithCapacity:gAssets.count];
      for (uint32_t i = 0; i < gAssets.count; i++)
        map[idOf(i)] = @(i);
      assetIndices = map;
    }
    PHFetchResult<PHAsset *> *result = [PHAsset fetchAssetsInAssetCollection:album options:nil];
    NSMutableIndexSet *ids = [NSMutableIndexSet new];
    [result enumerateObjectsUsingBlock:^(PHAsset *asset, NSUInteger idx, BOOL *stop) {
      NSNumber *i = assetIndices[asset.localIdentifier];
      if (i)
        [ids addIndex:i.unsignedIntegerValue];
    }];
    NSMutableData *data = [NSMutableData new];
    [ids enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
      uint32_t i = (uint32_t)idx;
      [data appendBytes:&i length:4];
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
      currentAlbum = album;
      albumTitle = album.localizedTitle ?: @"Album";
      albumRows = data;
      push((GrEvent){20, 0, (uint32_t)ids.count, 1});
      wake();
    });
  });
}
uint32_t gr_album(uint32_t *out, size_t n, uint8_t *name, size_t cap) {
  if (n && albumRows.length)
    memcpy(out, albumRows.bytes, MIN(n * 4, albumRows.length));
  NSData *text = [albumTitle dataUsingEncoding:NSUTF8StringEncoding];
  size_t len = MIN(text.length, cap);
  memcpy(name, text.bytes, len);
  return (uint32_t)len;
}

static void pickAlbum(NSArray *items) {
  BOOL adding = items != nil;
  if (simulated()) {
    if (adding)
      doneBulk(4, 3, 0);
    else
      pushAsync((GrEvent){20});
    return;
  }
  dispatch_async(gLoadQ, ^{
    PHFetchResult *albums =
        [PHAssetCollection fetchAssetCollectionsWithType:PHAssetCollectionTypeAlbum
                                                 subtype:PHAssetCollectionSubtypeAlbumRegular
                                                 options:nil];
    NSMutableArray<PHAssetCollection *> *choices = [NSMutableArray new];
    for (PHAssetCollection *album in albums)
      if (!adding || [album canPerformEditOperation:PHCollectionEditOperationAddContent])
        [choices addObject:album];
    [choices sortUsingComparator:^NSComparisonResult(PHAssetCollection *a, PHAssetCollection *b) {
      return [a.localizedTitle localizedCaseInsensitiveCompare:b.localizedTitle];
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
      NSAlert *alert = [NSAlert new];
      alert.messageText =
          adding ? [NSString stringWithFormat:@"Add %lu items to an album", (unsigned long)items.count]
                 : @"Open album";
      if (!adding && !choices.count) {
        alert.informativeText = @"Select photos and choose Album to create your first one.";
        [alert beginSheetModalForWindow:gWin
                      completionHandler:^(NSModalResponse r) {
                        pushAsync((GrEvent){20});
                      }];
        return;
      }
      NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 330, adding ? 68 : 32)];
      NSPopUpButton *menu = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, adding ? 38 : 0, 330, 28)
                                                       pullsDown:NO];
      if (adding)
        [menu addItemWithTitle:@"New album…"];
      for (PHAssetCollection *a in choices) {
        NSMenuItem *entry = [[NSMenuItem alloc] initWithTitle:a.localizedTitle ?: @"Untitled"
                                                       action:nil
                                                keyEquivalent:@""];
        entry.representedObject = a;
        [menu.menu addItem:entry];
      }
      [menu selectItemAtIndex:0];
      [box addSubview:menu];
      NSTextField *title = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 330, 26)];
      if (adding) {
        title.placeholderString = @"New album name";
        [box addSubview:title];
        [title bind:NSHiddenBinding toObject:menu withKeyPath:@"indexOfSelectedItem" options:nil];
      }
      alert.accessoryView = box;
      [alert addButtonWithTitle:adding ? @"Add" : @"Open"];
      [alert addButtonWithTitle:@"Cancel"];
      [alert beginSheetModalForWindow:gWin
                    completionHandler:^(NSModalResponse response) {
                      PHAssetCollection *album = menu.selectedItem.representedObject;
                      if (adding)
                        [title unbind:NSHiddenBinding];
                      if (response != NSAlertFirstButtonReturn) {
                        if (adding)
                          doneBulk(4, 0, 0);
                        else
                          pushAsync((GrEvent){20});
                        return;
                      }
                      if (!adding) {
                        readAlbum(album);
                        return;
                      }
                      NSString *name = [title.stringValue
                          stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                      if (!album && !name.length) {
                        doneBulk(4, 2, 0);
                        return;
                      }
                      updatePhotos(4, items, album, name);
                    }];
    });
  });
}
void gr_albums(void) {
  if (!simulated() && (![NSUserDefaults.standardUserDefaults boolForKey:@"grain.sources.apple"] ||
                       !grHasPhotos())) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Connect Apple Photos to use albums";
    alert.informativeText = @"Open Sources in the Grain menu.";
    [alert beginSheetModalForWindow:gWin completionHandler:^(NSModalResponse r){pushAsync((GrEvent){20});}];
    return;
  }
  pickAlbum(nil);
}
void gr_bulk(uint32_t op, const uint32_t *ix, size_t n) {
  NSMutableArray *items = [NSMutableArray arrayWithCapacity:n];
  for (size_t k = 0; k < n; k++)
    if (ix[k] < gAssets.count)
      [items addObject:gAssets[ix[k]]];
  if (!n || items.count != n) {
    doneBulk(op, 2, 0);
    return;
  }
  if (op != 1 && !simulated()) {
    for (id item in items) if (![item isKindOfClass:PHAsset.class]) {
      if (grReviewGoogle(op, ix, n, NO))
        return;
      doneBulk(op, 5, 0);
      return;
    }
  }
  if (op == 7) {
    doneBulk(op, simulated() ? 3 : 5, 0);
    return;
  }
  if (op == 1)
    chooseExport(items);
  else if (op == 4)
    pickAlbum(items);
  else if (op == 5)
    confirmDelete(items, NO);
  else
    updatePhotos(op, items, op == 6 ? currentAlbum : nil, nil);
}
