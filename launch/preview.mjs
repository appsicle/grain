// Load the demo media and signed installer from the live site, with local markup and code.
import { mkdir, readFile, writeFile, copyFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const web = fileURLToPath(new URL('./release/web/', import.meta.url));
const dest = fileURLToPath(new URL('./release/build/preview/', import.meta.url));
const origin = 'https://getgrain.pages.dev/';
await mkdir(dest, {recursive: true});
await copyFile(join(web,'grain-icon.png'), join(dest,'grain-icon.png'));

// File URLs cannot load web fonts cross-origin. Inline only the bundled fonts.
let css = await readFile(join(web,'style.css'),'utf8');
for (const name of ['grain','jakarta','mono']) {
  const path = 'media/' + name + '.woff2';
  const data = await readFile(join(web,path),'base64');
  css = css.replaceAll(path, 'data:font/woff2;base64,' + data);
}
await writeFile(join(dest, 'style.css'), css);
for (const path of ['index.html', 'site.js']) {
  const code = await readFile(join(web, path), 'utf8');
  const result = code.replace(/<link rel="preload" as="font".*?>/g,'')
    .replace(/(["'])(media\/|Grain-0\.9\.dmg|grain\.mp4)/g, (_, quote, file) => quote + origin + file);
  await writeFile(join(dest, path), result);
}
console.log(join(dest, 'index.html'));
