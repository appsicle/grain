# Artwork and sounds

The app ships with the output of these tools. You can build the app without running them.

Run in a scratch copy of this directory. These scripts write generated files to the current directory.

- `sounds.py` synthesizes the original interface sounds using NumPy.
- `deck6.py` and `bead.py` render the classic themes with Blender's Python module and Cycles. For each of ice, black, holo, cobalt and ruby, run `python deck6.py app 2560 ice` and `python deck6.py sprites 1456 ice` with the corresponding last argument. Run `python bead.py`, then `python sprites.py` to cut the sprite sheets. The latter uses Pillow. The Michroma font and license are included.
- `packpng.py` uses pyoxipng, Pillow and NumPy for lossless compression. It checks the RGBA values against the source images.
- `earth.py` packs the globe textures. It expects the original Blue Marble, water and topology files from three-globe and the clouds and lights files from three.js. See [credits](../../docs/credits.md).
