// The Voice Pack on Windows: Kokoro-82M, the same voices as the iPhone version, running in a worker thread so the
// game never waits for it. The model (about 89 MB) is downloaded once into the app's own folder.
import { parentPort, workerData } from 'node:worker_threads';
import fs from 'node:fs';
import path from 'node:path';

const MODEL = 'onnx-community/Kokoro-82M-v1.0-ONNX';
const cacheDir = workerData.cacheDir;
let tts = null;
let loading = null;

/** True once the model files are on this computer. */
function installed() {
  const dir = path.join(cacheDir, MODEL, 'onnx');
  try { return fs.statSync(path.join(dir, 'model_quantized.onnx')).size > 50e6; } catch { return false; }
}

async function load(progress) {
  if (tts) return tts;
  if (loading) return loading;
  loading = (async () => {
    const { env } = await import('@huggingface/transformers');
    env.cacheDir = cacheDir;
    env.allowRemoteModels = true;
    const { KokoroTTS } = await import('kokoro-js');
    tts = await KokoroTTS.from_pretrained(MODEL, {
      dtype: 'q8', device: 'cpu',
      progress_callback: (p) => {
        if (p.status === 'progress' && p.file?.endsWith('.onnx')) progress?.(p.progress / 100);
      },
    });
    return tts;
  })();
  try { return await loading; } finally { loading = null; }
}

// Lines to make, one at a time, newest generation only: a newer line replaces the ones still waiting.
const queue = [];
let current = 0;
let working = false;

async function work() {
  if (working) return;
  working = true;
  while (queue.length) {
    const m = queue.shift();
    if (m.gen < current) { parentPort.postMessage({ id: m.id, skipped: true }); continue; }
    try {
      const engine = await load();
      const out = await engine.generate(m.text, { voice: m.voice || 'bm_lewis', speed: m.speed || 1.1 });
      const samples = out.audio instanceof Float32Array ? out.audio : Float32Array.from(out.audio);
      parentPort.postMessage({ id: m.id, samples, rate: out.sampling_rate }, [samples.buffer]);
    } catch (err) {
      parentPort.postMessage({ id: m.id, error: String(err?.message ?? err) });
    }
  }
  working = false;
}

parentPort.on('message', async (m) => {
  if (m.type === 'speak') {
    current = Math.max(current, m.gen ?? 0);
    queue.push(m);
    work();
    return;
  }
  if (m.type === 'cancel') {
    current = Math.max(current, m.gen ?? 0);
    parentPort.postMessage({ id: m.id, ok: true });
    return;
  }
  try {
    if (m.type === 'status') {
      parentPort.postMessage({ id: m.id, installed: installed(), loaded: !!tts });
    } else if (m.type === 'download') {
      await load((fraction) => parentPort.postMessage({ type: 'progress', fraction }));
      parentPort.postMessage({ id: m.id, installed: installed() });
    } else if (m.type === 'delete') {
      tts = null;
      fs.rmSync(path.join(cacheDir, MODEL), { recursive: true, force: true });
      parentPort.postMessage({ id: m.id, installed: false });
    }
  } catch (err) {
    parentPort.postMessage({ id: m.id, error: String(err?.message ?? err) });
  }
});
