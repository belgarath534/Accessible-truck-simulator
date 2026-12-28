// Copies the game's recordings, music and Turkish table from the iPhone app folder, so both versions share them.
// Also lists the recordings in src/sounds.json, so the game knows what it can play.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '..', '..');
const src = path.join(here, '..', 'src');
const copies = [
  [path.join(repo, 'App', 'Sounds'), path.join(src, 'sounds'), ['.wav', '.m4a']],
  [path.join(repo, 'App', 'Music'), path.join(src, 'music'), ['.m4a']],
  // Sounds only the Windows version has (updates).
  [path.join(here, '..', 'assets', 'sounds'), path.join(src, 'sounds'), ['.wav', '.m4a']],
];
const manifest = {};
for (const [from, to, exts] of copies) {
  fs.mkdirSync(to, { recursive: true });
  for (const name of fs.readdirSync(from).sort()) {
    if (!exts.includes(path.extname(name))) continue;
    fs.copyFileSync(path.join(from, name), path.join(to, name));
    if (to.endsWith('sounds')) manifest[path.basename(name, path.extname(name))] = name;
  }
  console.log(`Copied ${from} -> ${to}`);
}
fs.writeFileSync(path.join(src, 'sounds.json'), JSON.stringify(manifest));
fs.mkdirSync(path.join(src, 'sim'), { recursive: true });
fs.copyFileSync(path.join(repo, 'Packages', 'SimCore', 'Sources', 'SimCore', 'Resources', 'tr.json'), path.join(src, 'sim', 'tr.json'));
console.log(`${Object.keys(manifest).length} recordings listed in sounds.json`);
if (!fs.existsSync(path.join(src, 'sim', 'simcore.wasm'))) {
  console.warn('src/sim/simcore.wasm is missing: run scripts/build-wasm.sh (needs Swift and its WebAssembly SDK).');
}
