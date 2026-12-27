// The iPhone game's SimCore, as the Windows app runs it: a job drive talks and makes sounds.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { WASI } from 'node:wasi';

const wasmPath = new URL('../src/sim/simcore.wasm', import.meta.url);
const hasWasm = fs.existsSync(wasmPath);

async function load() {
  const wasi = new WASI({ version: 'preview1' });
  const { instance } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), wasi.getImportObject());
  wasi.initialize(instance);
  const ex = instance.exports, enc = new TextEncoder(), dec = new TextDecoder();
  return (op, fields = {}) => {
    const b = enc.encode(JSON.stringify({ op, ...fields }));
    const p = ex.bridge_alloc(b.length);
    new Uint8Array(ex.memory.buffer, p, b.length).set(b);
    const r = ex.bridge_call(p, b.length);
    return JSON.parse(dec.decode(new Uint8Array(ex.memory.buffer, r, ex.bridge_result_len())));
  };
}

test('a job drive speaks, starts the engine and moves', { skip: !hasWasm && 'build simcore.wasm first' }, async () => {
  const call = await load();
  const sounds = Object.keys(JSON.parse(fs.readFileSync(new URL('../src/sounds.json', import.meta.url))));
  const init = call('init', { settings: { units: 'metric', traffic: true }, sounds, hour: 12 });
  assert.match(init.menu.money, /\$500/);
  const jobs = call('jobs').jobs;
  assert.equal(jobs.length, 3);
  const start = call('startDrive', { mode: 'job', id: jobs[0].id });
  assert.match(start.say[0].text, /^Job: deliver/);
  assert.ok(start.commands.some((c) => c.cmd === 'audioStart'));
  const on = call('frame', { dt: 1 / 60, actions: ['toggleEngine'] });
  assert.ok(on.commands.some((c) => c.cmd === 'effect' && c.name === 'engine_start'));
  let r;
  for (let i = 0; i < 60 * 20; i++) r = call('frame', { dt: 1 / 60, throttle: 1 });
  assert.ok(r.view.speed > 5, `moving: ${r.view.speed}`);
  assert.ok(r.synth.engineRunning);
  const paused = call('frame', { dt: 1 / 60, actions: ['pause'] });
  assert.equal(paused.paused, true);
  assert.ok(paused.tripStatus.length > 0);
});

test('the career is saved and loads again', { skip: !hasWasm && 'build simcore.wasm first' }, async () => {
  const call = await load();
  call('init', { settings: {}, sounds: [] });
  call('startDrive', { mode: 'freeDrive' });
  call('frame', { dt: 1 / 60, actions: ['toggleEngine'] });
  for (let i = 0; i < 60 * 30; i++) call('frame', { dt: 1 / 60, throttle: 1 });
  call('pause');
  const ended = call('endFreeDrive');
  assert.ok(ended.careerSave, 'saved after getting paid');
  const again = await load();
  const menu = again('init', { career: ended.careerSave, settings: {}, sounds: [] }).menu;
  assert.notEqual(menu.money, 'Bank: $500');
});
