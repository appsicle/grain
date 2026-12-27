// Set up a local motion test with the public screenshots. Never replace a real shot.
import {mkdir,copyFile,constants} from 'node:fs/promises';
import {dirname} from 'node:path';
const targets = {
  '../docs/board.jpg': ['public/demo-board.jpg'],
  '../docs/globe.jpg': ['public/demo-globe.jpg'],
  '../assets/earth.jpg': ['public/demo-earth.jpg'],
};
for (const [source, files] of Object.entries(targets)) {
  for (const file of files) {
    await mkdir(dirname(file), {recursive:true});
    try { await copyFile(source, file, constants.COPYFILE_EXCL); }
    catch(error) { if (error.code !== 'EEXIST') throw error; }
  }
}
