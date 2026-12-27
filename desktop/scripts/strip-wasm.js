// Removes debug and name sections from a WebAssembly file (custom sections, id 0): a much smaller download.
import fs from 'node:fs';

const [input, output] = process.argv.slice(2);
const src = fs.readFileSync(input);
const parts = [src.subarray(0, 8)];
let i = 8;
function leb() {
  let result = 0, shift = 0, byte;
  do { byte = src[i++]; result |= (byte & 0x7f) << shift; shift += 7; } while (byte & 0x80);
  return result >>> 0;
}
while (i < src.length) {
  const start = i;
  const id = src[i++];
  const size = leb();
  const end = i + size;
  if (id !== 0) parts.push(src.subarray(start, end));
  i = end;
}
fs.writeFileSync(output, Buffer.concat(parts));
console.log(`${input}: ${(src.length / 1e6).toFixed(1)} MB -> ${output}: ${(fs.statSync(output).size / 1e6).toFixed(1)} MB`);
