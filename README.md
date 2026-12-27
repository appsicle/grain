<div align="center">
  <img src="icon.png" width="108" alt="">
  <h1>Grain</h1>
  <p>One camera roll for Apple Photos, Google Takeout and folders on your Mac.</p>
  <p><a href="https://github.com/appsicle/grain/releases/latest/download/Grain-0.9.dmg"><strong>Download for Mac</strong></a> &nbsp; · &nbsp; <a href="https://getgrain.pages.dev/">Website</a> &nbsp; · &nbsp; <a href="https://getgrain.pages.dev/grain.mp4">Watch the film</a> &nbsp; · &nbsp; <a href="docs/guide.md">User guide</a></p>
</div>

![Grain’s Magnet board with six prints from a sample trip to Tokyo](docs/board.jpg)

Drag prints around a board, turn one over to see when it was taken, or open a set and hold an arrow key to fly through the whole roll. Grain preloads nearby photos and plays videos as you reach them.

- **Search** by place, date, media type, text in an image, or people named in Apple Photos.
- **Earth** lets you spin the globe, pinch to zoom and open photos from a city.
- **Clean up** compares similar shots and learns from your picks. Review the selection before deleting anything.
- **Organize** favorites, albums and original exports in batches. Local folders and Takeout exports stay read-only.

![The Earth view, with photos grouped by city](docs/globe.jpg)

## Install

The [signed and notarized DMG](https://github.com/appsicle/grain/releases/latest) requires Apple silicon and macOS 15 or newer. Open it and drag Grain into Applications. Press **⌘,** to manage sources.

Coming from 0.9.3 or earlier? Replace your copy once. Starting with 0.9.4, Grain checks for updates daily while open and asks before installing. Use **Grain → Check for Updates…** anytime.

Apple Photos follows your Mac’s system photo library, including iCloud if enabled. For Google Photos, choose **Open ↗** in Sources to use the web library without downloading it. To bring selected albums into Grain, choose **Import…** and point it at an unzipped [Takeout export](https://takeout.google.com/settings/takeout/custom/photos). Keep the JSON files with the photos.

## Build from source

Install Xcode with the macOS SDK and [Blood 0.0.24](https://github.com/anomalyco/blood/releases/tag/v0.0.24). The compiler version is pinned in [package.blood](package.blood).

```sh
git clone https://github.com/appsicle/grain.git
cd grain
export PATH="$HOME/.blood/bin:$PATH"
./tools/test.sh
./build.sh
open out/Grain.app
```

Local builds use an ad hoc signature by default. To exercise the board without opening your Photos library, run `./tools/magnet.sh` after building. It creates a temporary sample from the app icon. See the [benchmark guide](docs/guide.md#photo-and-video-benchmarks) for tests with large photos and 4K video.

## Privacy and edits

Grain keeps its catalog, thumbnails and ranking data on your Mac. Disconnecting a source hides its items and leaves cached data in place. With full Photos access, people search can read the local Photos search indexes. Those indexes are undocumented and may change across macOS versions. Grain also uses Vision for local image analysis.

**Deletes and edits in Apple Photos can sync through iCloud.** Grain asks before deleting. You can recover deleted items in Photos under Recently Deleted while they remain there.

**Google Photos handles cloud changes in your browser.** Grain can open an original using the link in its export. To delete a group, select it in Google Photos and confirm Move to trash there. [Google’s API](https://developers.google.com/photos/library/reference/rest) has no photo deletion method. Changes in Google Photos leave the export unchanged.

## Code

| Area | Where to start |
| --- | --- |
| Blood app, navigation and boards | [main.blood](main.blood), [navigation.blood](navigation.blood), [magnet.blood](magnet.blood) |
| Photo loading and playback | [native/media.m](native/media.m), [native/library.m](native/library.m) |
| Search and best-shot ranking | [search.blood](search.blood), [native/search.m](native/search.m), [native/judge.m](native/judge.m) |
| Drawing and Metal | [draw.blood](draw.blood), [grain.metal](assets/grain.metal) |
| Installer and signing | [dmg](dmg/README.md) |
| Landing page, film, original music and capture tools | [launch](launch/README.md) |

## License

Grain’s original source code is available under the [MIT License](LICENSE). See [credits](docs/credits.md) for fonts, data, images, demo footage and third-party terms.
