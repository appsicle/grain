# After Hours

[Landing page](https://getgrain.pages.dev/) · [38-second film](https://getgrain.pages.dev/grain.mp4) · [Media credits](https://getgrain.pages.dev/credits.txt)

The site lives in [release/web](release/web). The film is a [Remotion composition](src/index.jsx) with 12 scenes, 1,152 frames at 30 fps and an [original score](src/score.py) at 150 BPM. The production photo library and source clips stay out of Git. The commands below work from this directory.

## Preview the site

```sh
npm ci
npm run preview
```

Open the printed HTML file. The preview uses your local markup, styles, fonts and JavaScript. Photos, videos and the DMG load from the public Grain site. To test the two screen sizes, run `npx playwright install chromium` and `node capture/check-site.cjs`. The test checks the print interactions, video seeking, all six demo tabs and reduced motion.

## Render a sample

Use Node 22 and Python 3.11 or later. Remotion can install a browser or use a local one set in `CHROME_BIN`.

```sh
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r requirements.txt
mkdir -p film
python3 src/score.py
cp film/Contact.wav public/
npm run sample
```

The sample renders the first 12 frames with bundled artwork and audio. For a full-length test with stand-ins, run `REMOTION_SAMPLE=1 npm run render`. The output is `film/Grain.mp4`. Set the same variable for `npm run studio` to browse the scenes.

## Use your own footage

Run `npm run render` without the sample flag after preparing these inputs inside `public/`. Check that you have permission to distribute what you choose.

- `prints/p<ID>.jpg` holds photos. See the array and individual shots in [index.jsx](src/index.jsx).
- `night/v<ID>-<frame>.jpg` holds clips numbered 0 to 59. The film uses clip IDs 5, 10, 24, 38, 45 and 49.
- `media/connect.png` and `media/linked.png` are the onboarding shots.
- `rolls/<name>-<frame>.jpg` holds the recorded app frames. The six names are board, roll, pin, world, pick and video. Put the corresponding movies in `public/media`, make the `public/rolls` directory and run `bash capture/decode.sh board roll pin world pick video`.

The [capture tools](capture) include the sample catalog generator, camera moves, frame recorder, contact sheets and website tests. The Mac scripts build a separate copy inside `capture/work`. The full run uses `capture/work/night/list.tsv` with relative media paths in the [sample format](../docs/guide.md#build-and-test). Run `bash capture/night.sh` on a Mac with Blood and ffmpeg. Copy the resulting movies from `capture/work/take3` to `public/media`. The scripted camera moves target the sample catalog and may need adjustment for other libraries.

## Publish your own site

The preview is separate from production. Replace the canonical URLs in `release/index.template.html`, supply the licensed media under `release/web`, and put your verified installer in `release/build`. Run `bash capture/pack-media.sh` for individual previews. The combined demo reel must match the chapter starts in `release/web/site.js`. Supply the final `grain.mp4`, poster, share image and credits.

The publishing tools use GNU coreutils, the Python packages in [requirements.txt](requirements.txt) and the Cloudflare cf CLI. Set `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN` and `GRAIN_PAGES_PROJECT` for your own Pages project. Keep the token in your environment.

Copy the final DMG and signed `appcast.xml` from [Mac packaging](../dmg/README.md) into `release/build/`. From `release/` run `./package-public.sh <verified-sha256>`, then `python publish.py` for a preview. Run `python verify.py --preview` when it is ready. Publish the GitHub release before running `python publish.py --live`, then run `python verify.py`.
