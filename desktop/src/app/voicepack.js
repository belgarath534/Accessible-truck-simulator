// The Voice Pack: a natural voice (Kokoro, the same voices as the iPhone version) for everything the game says,
// made on this computer. Like the iPhone's LiveVoice: high priority replaces what hasn't been said yet, lines are
// made a sentence at a time, and short lines said before are remembered so menus read instantly the second time.

export const VOICES = [
  ['bm_lewis', 'Lewis', 'British man, the Dungeon Descent narrator'],
  ['bm_george', 'George', 'British man'],
  ['bf_emma', 'Emma', 'British woman'],
  ['am_michael', 'Michael', 'American man'],
  ['am_fenrir', 'Fenrir', 'American man, deeper'],
  ['am_puck', 'Puck', 'American man, lively'],
  ['af_heart', 'Heart', 'American woman, the clearest voice'],
  ['af_bella', 'Bella', 'American woman'],
  ['am_santa', 'Santa', 'for the holidays'],
];

export const SPEEDS = [[1.0, 'Normal'], [1.2, 'Faster'], [1.4, 'Fast'], [1.65, 'Very fast']];

/** Sentences, with emoji taken out; long ones split at commas. */
export function sentences(text) {
  const clean = text.replace(/\p{Extended_Pictographic}/gu, '');
  const out = [];
  let cur = '';
  for (const w of clean.split(/\s+/).filter(Boolean)) {
    cur += (cur ? ' ' : '') + w;
    if (/[.!?]$/.test(w) && cur.length > 12) { out.push(cur); cur = ''; }
  }
  if (cur.trim()) out.push(cur);
  return out.flatMap((s) => (s.length > 220 ? s.split(',') : [s])).map((s) => s.trim()).filter(Boolean);
}

export class VoicePack {
  constructor(audio, settings) {
    this.audio = audio; // GameAudio: its AudioContext
    this.settings = settings;
    this.installed = false;
    this.generation = 0;
    this.queue = []; // AudioBuffers ready to play
    this.pending = 0;
    this.playing = null;
    this.cache = new Map(); // "voice|speed|text" -> Float32Array, newest last
    this.onSpeakingChanged = null;
  }

  get api() { return window.truckSim?.voicePack; }
  get available() { return !!this.api; }
  get busy() { return !!this.playing || this.pending > 0 || this.queue.length > 0; }

  async refresh() {
    if (!this.api) return false;
    const r = await this.api({ type: 'status' });
    this.installed = !!r.installed;
    return this.installed;
  }

  async download(onProgress) {
    window.truckSim.onVoicePackProgress?.(onProgress);
    const r = await this.api({ type: 'download' });
    if (r.error) throw new Error(r.error);
    this.installed = !!r.installed;
    return this.installed;
  }

  async remove() {
    this.stop();
    await this.api({ type: 'delete' });
    this.installed = false;
    this.cache.clear();
  }

  stop() {
    this.generation++;
    // Lines still waiting to be made are dropped too.
    this.api?.({ type: 'cancel', gen: this.generation });
    this.queue = [];
    if (this.playing) { try { this.playing.stop(); } catch { /* done */ } }
    this.playing = null;
    this.idle();
  }

  idle() {
    if (!this.busy) this.onSpeakingChanged?.(false);
  }

  /** Says `text`. high: replace what hasn't been said; low: skipped while talking. */
  speak(text, priority = 'normal') {
    if (!text?.trim() || !this.api) return;
    if (priority === 'low' && this.busy) return;
    if (priority === 'high') this.stop();
    const gen = this.generation;
    const voice = this.settings.voicePackVoice || 'bm_lewis';
    const speed = this.settings.voicePackSpeed || 1.1;
    this.onSpeakingChanged?.(true);
    for (const part of sentences(text)) {
      const key = `${voice}|${speed}|${part}`;
      const cached = this.cache.get(key);
      if (cached) {
        this.enqueue(cached, 24000, gen);
        continue;
      }
      this.pending++;
      this.api({ type: 'speak', text: part, voice, speed, gen }).then((r) => {
        this.pending--;
        if (r.skipped || r.error || !r.samples) { this.idle(); return; }
        const samples = r.samples instanceof Float32Array ? r.samples : new Float32Array(r.samples);
        if (part.length <= 100) {
          this.cache.set(key, samples);
          if (this.cache.size > 150) this.cache.delete(this.cache.keys().next().value);
        }
        this.enqueue(samples, r.rate || 24000, gen);
      });
    }
  }

  enqueue(samples, rate, gen) {
    if (gen !== this.generation || !this.audio.ctx) return;
    const buffer = this.audio.ctx.createBuffer(1, samples.length, rate);
    buffer.copyToChannel(samples, 0);
    this.queue.push(buffer);
    if (!this.playing) this.next();
  }

  next() {
    const buffer = this.queue.shift();
    if (!buffer) { this.playing = null; this.idle(); return; }
    const ctx = this.audio.ctx;
    ctx.resume();
    const source = ctx.createBufferSource();
    source.buffer = buffer;
    const gain = ctx.createGain();
    // Above half, louder than full scale (like the iPhone's boost), so it can be heard over the engine and rain.
    gain.gain.value = (this.settings.voicePackVolume ?? 0.8) * 2 * Math.min(1, (this.settings.volume ?? 0.8) * 1.1);
    const limiter = ctx.createDynamicsCompressor();
    limiter.threshold.value = -3;
    limiter.ratio.value = 12;
    source.connect(gain).connect(limiter).connect(ctx.destination);
    source.onended = () => { if (this.playing === source) this.next(); };
    this.playing = source;
    source.start();
  }
}
