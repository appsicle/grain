# Grain

A photo and video organizer for macOS 15 and up. Built in Blood 0.0.24 with Metal, PhotoKit, Vision and Core Text.

## Updates

Choose **Grain → About Grain** to see your version. If you have 0.9.3 or earlier, finish any Clean Up picks, quit Grain and replace the app in Applications with the [latest download](https://getgrain.pages.dev/).

Starting with 0.9.4, the Mac release checks for a signed update once a day while Grain is open. You choose when to download and restart. The check sends no library content. Turn off **Grain → Automatically Check for Updates** to check manually with **Grain → Check for Updates…**. Local development builds skip the updater.

## Sources

Open Sources on the Magnet board or press ⌘, from any view. Pick one or more sources and click Open Grain. You can remove a link later without changing any originals.

- Apple Photos follows the Mac system photo library. Enable iCloud Photos in Photos to see items added on your other devices. Allow Photos access when prompted.
- Google Photos **Open ↗** uses your signed-in browser without importing the library. You can also choose View → Open Google Photos. For Grain’s timeline and search, export just the albums you want with [Takeout](https://takeout.google.com/settings/takeout/custom/photos). Unzip the export, keep the JSON files beside the media, then click **Import…**. These copies are a snapshot. [Google limits account-wide access](https://developers.google.com/photos/support/updates).
- On an imported photo or video, **Google Photos ↗** opens the original when the export includes a matching link. You can also select Google items and step through their links. With **Delete in Google…**, check the account and item in Google Photos before you choose Move to trash. For a batch, choose Open library and [select the items in Google Photos](https://support.google.com/photos/answer/6128858?co=GENIE.Platform%3DDesktop&hl=en). The selection does not transfer. Cloud deletions affect synced devices. Grain keeps the local export unchanged.
- Folders can be on this Mac, a drive or a locally synced service such as Dropbox or OneDrive. Mark cloud files available offline. Grain watches connected folders while open. Save & refresh rescans. First scans read file contents to identify exact duplicates across folders. Apple Photos assets remain separate.
- The timeline, search, boards, map, viewer and downloads share one catalog. Add `google`, `local` or `apple` to searches. PhotoKit handles Apple edits. Folders are read-only. A mixed selection can download originals but cannot change or delete them. There is no copying between services.
- New items appear after you leave the viewer, search, selection or cleanup. The cache of thumbnails, recognition and scores stays on this Mac. Disconnecting hides items without clearing that cache.
- Initial indexing uses previews available on the Mac. Cloud-only items can appear blank until you browse them. The overview uses smaller tiles as the library grows. Each tile size has a separate cache with a 256 MiB write limit. Older caches, search data and original files are separate. The photo viewer keeps its own display resolution.

## Using Grain

- Magnet opens on your last board. Drag prints to rearrange them. Click to open a print, or right-click to flip it over for its date, location when available, and dimensions. Click again to turn it face up.
- Use the bottom arrows to switch places. The ticket or place name opens the entire set. Reset restores that board’s layout. Arrangements stay on this Mac and leave your Photos library alone.
- ⌘-click one to six items, then choose Pin to board to replace My prints. On a board, ⌘A selects only its visible prints. The Library button opens the full strip.
- Classic brings back the original layout and its five color finishes. Click **Exit Classic** at the bottom right or press **⌘1** (View → Show Magnet) to return to Magnet. Grain remembers the layout you choose.
- Click the strip to open a section. Click any visible photo to open it, including photos around an open shot. Drag or scroll the filmstrip to reach other dates. Double-click or pinch to zoom.
- Click a photo or video to set your spot. Hold Left or Right to move through the entire filmstrip and loop around either end. Release to settle on a sharp photo or play the video. Up and Down move by a row.
- In a new search, album or place, Right starts at the first item and Left at the last. Browsing past the results keeps that grid available when you close the viewer. Browsing past a date section brings the next section into view. Moving around never changes your bulk selection.
- Grain prepares the prints on the board or both ends of the strip when it starts, then prioritizes visible tiles, the pointer and nearby photos in your direction of travel. Preloading uses local files only. The photo cache reserves up to 256 MiB for nearby images and releases them under memory pressure.
- Opening a photo loads enough pixels for the window and display scale. Zooming keeps that image onscreen while loading more detail, up to 8192 pixels on the long edge. A selected photo may need iCloud. Downloads still save originals.
- Type a name saved in Photos, `me in New York`, `me videos`, or `beach last summer`. Combine names to find people together. Use `person:Sam`, `place:Paris`, `object:dog`, or `text:Sam` to limit the source. Seasons in relative searches use Northern Hemisphere months.
- With full Photos access, Grain reads the default Mac Photos library’s local indexes in the background. Names stay in memory. Only items visible to Grain qualify. Reopen Grain after renaming people in Photos. These indexes are undocumented and may change with macOS. If unavailable, Grain keeps its own dates, cities, media filters, and Vision tags. Search results follow filmstrip order.
- The right side of Search has Videos, Favorites and Albums. Open a video to play it automatically. Clips start muted. Use the player controls to unmute, pause or scrub. The poster has a duration badge. Video frames never enter Clean up.
- In a set, click Select. From anywhere, ⌘-click individual items. Shift-click to extend a range. ⌘A selects the current results, section or album. On the home strip it selects the full library. Escape clears the selection.
- Download saves originals to a new folder in the location you choose. Live Photos include a motion clip. Grain retrieves missing originals from iCloud when available. Stop skips queued items and lets the current files finish.
- Favorite adds the selection to Favorites. Select only favorites to get Unfavorite. Album adds the selection to an existing album or creates one. Open Albums to browse or remove items from an album while keeping the originals.
- In Apple Photos, Delete asks you to confirm the photo and video counts. This can sync to other devices. Recover items in Photos under Recently Deleted. Reopen Grain to pick up edits made in other apps.
- Pinch on Earth to zoom from 1× to 12× around the pointer. Drag, flick or use a two-finger scroll to move around. Escape returns to the full globe. Click a city or its thumbnail for the matching photos. The arcs join consecutive photographed places. They are approximate.
- In Clean up, the short line marks the suggestion. Choose another thumbnail or use the arrows to change it. K keeps a shot, X marks one for removal. Return keeps the displayed shot and any unreviewed favorites, then marks the other remaining shots in the group for removal. Only the separate Delete button asks Photos to remove the marked shots.
- Choosing a different shot and keeping it adjusts the scoring weights on this Mac. Grain caches ten scores per candidate, without saving face crops or landmarks. Camera direction and eye openness are estimates. No score guarantees the person was looking at the camera.

## Build and test

From the Mac project folder, run `./tools/test.sh` and `./build.sh`. The build produces `out/Grain.app` and verifies its signature. By default it signs locally. Set GRAIN_SIGN_IDENTITY to your Developer ID Application certificate name to sign with it. macOS may prompt again for Photos access. The app cache is in `~/Library/Application Support/Grain`. The theme and learned weights are in the app's user defaults.

The search tests use temporary databases. To check the local Photos index against the existing Grain cache, run `out/search_test --library` after the tests. It prints counts and timings only. The installed app writes aggregate coverage to `~/Library/Application Support/Grain/search-status.plist`.

The sample library lives outside this repository. Use a local folder containing `list.tsv` with nine tab-separated columns for local seconds since 1970, latitude, longitude, pixel width, pixel height, flags, RGB, fingerprint and relative media path. Videos have flag 32 and a tenth column for duration in seconds. The scripted checks use the 6,896-row development sample and a 1280 × 860 window. Only sample mode uses those files. No automated script or benchmark can delete photos.

```sh
export GRAIN_DEV="$HOME/GrainSample"
bin=out/Grain.app/Contents/MacOS/Grain
./tools/actions.sh "$bin" 2>out/actions.log
./tools/magnet.sh "$bin" 2>out/magnet.log
./tools/google.sh "$bin" 2>out/google.log
python3 tools/timing.py out/actions.log >out/timings.csv
GRAIN_MUTE=1 GRAIN_BENCH=50000 "$bin"
# For a separate playback and original export check, use a four-second 640 × 360 clip.
GRAIN_VIDEO="$HOME/GrainSample/test.mp4" ./tools/video.sh "$bin"
```

The action run plays a fixed set of pointer, keyboard and trackpad inputs through the app and checks the resulting state. To avoid capturing input or covering the user's work, the benchmark sends a translucent sample window through the display compositor. Sound and hardware cursor changes are disabled. The offscreen test mode, `GRAIN_SHOT=1`, omits presentation times. The bulk action checks simulate requests to Photos. The video check automatically plays two entries of a local clip and compares two exported copies with the original. Speed runs repeat the sample's thumbnails. They do not measure iCloud downloads or unique originals.

The CSV reports milliseconds. Handler time ends after input processing. CPU time includes the handler, layout and drawing commands, excluding drawable and GPU waits. GPU time is the Metal command duration. Screen time runs from scripted input dispatch to the first frame reported presented by Metal. It includes display scheduling, excludes mouse hardware and OS event delivery, and ends before animations and original downloads finish. The phases can overlap. The separate zoom run reports intervals between app frames.

## Photo and video benchmarks

Generate the local fixtures once with ffmpeg. These checks need a visible macOS desktop for frame presentation.

```sh
./tools/media_fixture.sh
./tools/photos.sh
./tools/cleanup.sh
./tools/media.sh
GRAIN_DEV="$HOME/GrainSample" ./tools/scan.sh
```

The photo run generates 24 JPEGs with ffmpeg. It checks launch, a 24 MP neighbor, grid clicks, jumps across the filmstrip, revisits and key release. A separate fresh process clicks a search result immediately and verifies a cache miss. The media run uses five distinct 4032 × 3024 JPEGs and three 3840 × 2160 H.264 videos. Use `RUNS=5` to change the repeat count. Scripts expect a 1280 × 860 window on a 2× display. These local measurements exclude iCloud.

Photo time starts at input and ends when Metal presents the expected image at full opacity. The `fit` measurement checks the window-sized image. The `photo` measurement starts at zoom and checks the original pixel dimensions. Both may appear during the opening or zoom motion. With `GRAIN_SHOT=1 ./tools/photos.sh`, OFFSCREEN measures GPU completion only. It never counts as presentation. Video time ends at the first sampled frame when AVKit reports ready for display with a 4K presentation size. A separate row checks that the playhead advanced at least one frame.

The Clean up run generates two groups of 12 MP portrait shots. It measures the initial load separately. After warmup it checks that the fitted photo appears on the first presented frame for arrow presses, reversals, thumbnail jumps, wrapping, key release and advancing to the next group. It also checks that each step during a hold finds a fitted photo ready.

Apple Photos can keep a 1,024-pixel preview on the Mac even when a larger copy requires iCloud. Grain loads these local previews first, then fills in more detail. Only the selected photo can fetch its larger copy from iCloud. Zoom requests the original up to an 8,192-pixel long edge. Available sizes and download times vary by library.

The scan run injects key down and key up, tests acceleration and direction changes, and checks that the center thumbnail follows the open photo on every step. `out/scan-pair.log` covers two favorites and a two-photo date section, wrapping both ways through a library of eight items. The scan clock starts after the initial hold delay. See `out/scan.log` for items, milliseconds and frame counts. The separate `out/scan-hd.log` measures time from release to fitted detail and video playback. A temporary manifest uses the actual sizes of the development sample images. This keeps the small stand-ins separate from the high-resolution checks.
