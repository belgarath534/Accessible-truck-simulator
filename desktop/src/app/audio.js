// All game audio, following the iPhone's AudioSynth: the synthesizer (in an AudioWorklet) plus every recording:
// engine loops, effects, horns, ambience, weather, the CB radio voices and the truck radio.
// SimCore (through the bridge) says what to play; this class plays it.

const FOUR_LOOPS = [
  ['engine_idle', 600],
  ['engine_low', 1000],
  ['engine_mid', 1400],
  ['engine_high', 1850],
];
const QUICK_LOOPS = new Set(['loop_tire_squeal', 'wind_moto', 'road_dirt']);
const RUMBLE_OFFSET = 0.9;

export class GameAudio {
  constructor() {
    this.ctx = null;
    this.node = null;
    this.manifest = {};
    this.buffers = new Map();
    this.loading = new Map();
    this.layers = [];
    this.single = null;
    this.sampledAmp = 0;
    this.volume = 0.8;
    this.weatherVolume = 0.5;
    this.ambienceVolume = 0.8;
    this.radioVoiceVolume = 0.9;
    this.muted = false;
    this.ambience = new Map(); // name -> {source, gain, level}
    this.weatherLoops = new Map();
    this.weather = 'clear';
    this.trafficSlots = [null, null, null, null];
    this.pending = {};
    this.hornFile = 'horn';
    this.radioVoice = null;
    this.onRadioVoiceDone = null;
    this.state = {};
  }

  /** Creates the audio graph and loads the list of recordings. Safe to call more than once. */
  async init() {
    if (this.ctx) return;
    this.ctx = new AudioContext({ latencyHint: 'interactive' });
    this.master = this.ctx.createGain();
    this.master.connect(this.ctx.destination);
    await this.ctx.audioWorklet.addModule(new URL('./worklet.js', import.meta.url));
    this.node = new AudioWorkletNode(this.ctx, 'truck-synth', { numberOfInputs: 0, outputChannelCount: [2] });
    this.node.connect(this.master);
    try {
      this.manifest = await (await fetch(new URL('../sounds.json', import.meta.url))).json();
    } catch {
      this.manifest = {};
    }
    // The radio voices go through a band-pass filter, like a real CB.
    this.radioBus = this.ctx.createBiquadFilter();
    this.radioBus.type = 'bandpass';
    this.radioBus.frequency.value = 1400;
    this.radioBus.Q.value = 0.6;
    this.radioGain = this.ctx.createGain();
    this.radioBus.connect(this.radioGain).connect(this.master);
    await Promise.all(['engine_start', 'engine_stop', 'air_brake', 'horn', ...FOUR_LOOPS.map(([n]) => n)].map((n) => this.load(n)));
  }

  /** Names of every recording the game has (sent to SimCore so it knows which radio voices exist). */
  get soundNames() {
    return Object.keys(this.manifest);
  }

  has(name) {
    return name in this.manifest;
  }

  /** Loads a recording once; resolves to its buffer, or null if there isn't one. */
  load(name) {
    if (this.buffers.has(name)) return Promise.resolve(this.buffers.get(name));
    if (this.loading.has(name)) return this.loading.get(name);
    const file = this.manifest[name];
    if (!file || !this.ctx) return Promise.resolve(null);
    const p = fetch(new URL(`../sounds/${file}`, import.meta.url))
      .then((r) => (r.ok ? r.arrayBuffer() : null))
      .then((data) => (data ? this.ctx.decodeAudioData(data) : null))
      .then((buffer) => {
        if (buffer) this.buffers.set(name, buffer);
        return buffer;
      })
      .catch(() => null)
      .finally(() => this.loading.delete(name));
    this.loading.set(name, p);
    return p;
  }

  set(values) {
    Object.assign(this.pending, values);
  }

  trigger(name) {
    this.node?.port.postMessage({ trigger: name });
  }

  flush() {
    if (!this.node) return;
    this.node.port.postMessage({ set: this.pending });
    this.pending = {};
  }

  setVolumes({ volume, weatherVolume, ambienceVolume, radioVoiceVolume }) {
    if (volume != null) this.volume = volume;
    if (weatherVolume != null) this.weatherVolume = weatherVolume;
    if (ambienceVolume != null) this.ambienceVolume = ambienceVolume;
    if (radioVoiceVolume != null) this.radioVoiceVolume = radioVoiceVolume;
  }

  // MARK: Drives

  /** A new drive: this vehicle's engine (its own recording, the four shared loops, or the synthesizer). */
  async start(cmd) {
    if (!this.ctx) return;
    this.ctx.resume();
    this.stopLoops();
    this.hornFile = cmd.horn || 'horn';
    this.load(this.hornFile);
    this.muted = false;
    let useSampled = false;
    if (cmd.recorded && cmd.loopFile && this.has(cmd.loopFile)) {
      const buffer = await this.load(cmd.loopFile);
      if (buffer) {
        this.single = { idle: Math.max(1, cmd.idleRPM), max: Math.max(cmd.maxRPM, cmd.idleRPM + 1) };
        this.layers = [this.makeLoop(buffer, cmd.idleRPM)];
        useSampled = true;
      }
    } else if (cmd.recorded && !cmd.electric && this.buffers.has('engine_idle')) {
      this.single = null;
      for (const [name, rpm] of FOUR_LOOPS) {
        const buffer = this.buffers.get(name);
        if (buffer) this.layers.push(this.makeLoop(buffer, rpm));
      }
      useSampled = true;
    }
    this.set({ useSampledEngine: useSampled, hasStartSample: cmd.truckSounds && this.buffers.has('engine_start'), muted: false });
    this.flush();
  }

  makeLoop(buffer, rpm) {
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    source.loop = true;
    const gain = this.ctx.createGain();
    gain.gain.value = 0;
    source.connect(gain).connect(this.master);
    source.start();
    return { source, gain, rpm };
  }

  stop() {
    this.stopLoops();
    for (const loops of [this.ambience, this.weatherLoops]) {
      for (const l of loops.values()) this.stopSource(l.source);
      loops.clear();
    }
    this.radioVoice?.stop?.();
    this.set({
      engineRunning: false, cranking: false, speed: 0, rumble: 0, signalOn: false, pumping: false, siren: false,
      backupAlarm: false, engineBrake: false, beaconDistance: -1000, muted: true,
      traffic: [0, 1, 2, 3].map(() => ({ gain: 0 })),
    });
    this.flush();
  }

  stopSource(source) {
    try { source.stop(); } catch { /* already stopped */ }
    source.disconnect();
  }

  stopLoops() {
    for (const l of this.layers) this.stopSource(l.source);
    this.layers = [];
    this.single = null;
    this.sampledAmp = 0;
  }

  /** Every frame: the synthesizer's state, the engine recordings, ambience, weather and traffic. */
  frame(reply) {
    const s = reply.synth;
    if (s) {
      this.state = s;
      this.volume = s.volume;
      this.weatherVolume = s.weatherVolume;
      this.ambienceVolume = s.ambienceVolume;
      this.radioVoiceVolume = s.radioVoiceVolume;
      this.set({ ...s, lanePan: Math.max(-1, Math.min(1, s.laneOffset / RUMBLE_OFFSET)) });
      this.updateSampled(s.rpm, s.load, s.engineRunning);
    }
    if (reply.traffic) this.updateTraffic(reply.traffic);
    if (reply.ambience) this.updateAmbience(reply.ambience);
    this.updateWeather();
    for (const c of reply.commands ?? []) this.command(c);
    this.flush();
  }

  command(c) {
    switch (c.cmd) {
      case 'audioStart': this.start(c); break;
      case 'audioStop': this.stop(); break;
      case 'effect': this.play(c.name, c.volume ?? 1, c.pan ?? 0); break;
      case 'trigger': this.trigger(c.name); break;
      case 'crash': if (this.play(c.name, 1)) this.trigger('crashShort'); else this.trigger('crash'); break;
      case 'horn': if (!this.play(this.hornFile, 0.55)) this.trigger('horn'); break;
      case 'radioVoice': this.playRadioVoice(c.name); break;
      case 'thunder': if (!this.play('weather_thunder', this.weatherVolume * 0.9)) this.trigger('thunder'); break;
      case 'weather': this.setWeather(c.weather); break;
      case 'muted': this.setMuted(c.muted); break;
      default: break;
    }
  }

  setMuted(m) {
    this.muted = m;
    this.set({ muted: m });
    if (this.radioVoice && m) this.radioGain.gain.value = 0;
  }

  /** Recorded engine: one loop sped up with the revs (each truck's own), or a crossfade of the four shared loops. */
  updateSampled(rpm, load, running) {
    if (!this.layers.length) return;
    this.sampledAmp += ((running ? 1 : 0) - this.sampledAmp) * (running ? 0.15 : 0.06);
    const now = this.ctx.currentTime;
    const vol = this.muted ? 0 : this.volume;
    if (this.single) {
      const revs = Math.min(1, Math.max(0, (rpm - this.single.idle) / (this.single.max - this.single.idle)));
      const layer = this.layers[0];
      layer.source.playbackRate.setTargetAtTime(1 + 1.2 * revs, now, 0.02);
      layer.gain.gain.setTargetAtTime((0.6 + 0.4 * load) * (0.85 + 0.15 * revs) * this.sampledAmp * vol, now, 0.02);
      return;
    }
    const sorted = [...this.layers].sort((a, b) => a.rpm - b.rpm);
    const r = Math.max(rpm, 1);
    const gains = sorted.map(() => 0);
    if (r <= sorted[0].rpm) gains[0] = 1;
    else if (r >= sorted.at(-1).rpm) gains[gains.length - 1] = 1;
    else {
      for (let i = 0; i < sorted.length - 1; i++) {
        if (r >= sorted[i].rpm && r <= sorted[i + 1].rpm) {
          const t = (r - sorted[i].rpm) / (sorted[i + 1].rpm - sorted[i].rpm);
          gains[i] = Math.cos((t * Math.PI) / 2);
          gains[i + 1] = Math.sin((t * Math.PI) / 2);
          break;
        }
      }
    }
    const level = (0.6 + 0.4 * load) * this.sampledAmp * vol;
    sorted.forEach((layer, i) => {
      layer.source.playbackRate.setTargetAtTime(Math.min(2, Math.max(0.5, r / layer.rpm)), now, 0.02);
      layer.gain.gain.setTargetAtTime(gains[i] * level, now, 0.02);
    });
  }

  /** Town sounds drift in and out; wind, tyres and dirt follow the driving right away. */
  updateAmbience(targets) {
    for (const name of Object.keys(targets)) {
      if (!this.ambience.has(name) && this.has(name)) {
        const entry = { source: null, gain: null, level: 0 };
        this.ambience.set(name, entry);
        this.load(name).then((buffer) => {
          if (!buffer || this.ambience.get(name) !== entry) return;
          entry.source = this.ctx.createBufferSource();
          entry.source.buffer = buffer;
          entry.source.loop = true;
          entry.gain = this.ctx.createGain();
          entry.gain.gain.value = 0;
          entry.source.connect(entry.gain).connect(this.master);
          entry.source.start();
        });
      }
    }
    for (const [name, entry] of this.ambience) {
      const target = this.muted ? 0 : (targets[name] ?? 0);
      const quick = QUICK_LOOPS.has(name);
      entry.level += (target - entry.level) * (quick ? 0.2 : 0.02);
      if (Math.abs(entry.level - target) < 0.002) entry.level = target;
      if (entry.gain) entry.gain.gain.value = entry.level * this.volume * (quick ? 1 : this.ambienceVolume);
      if (entry.level <= 0.001 && target === 0 && entry.source) {
        this.stopSource(entry.source);
        this.ambience.delete(name);
      }
    }
  }

  /** Recorded rain (light or storm), wipers and wet tyres; snow is just the wipers. */
  setWeather(weather) {
    this.weather = weather;
    for (const l of this.weatherLoops.values()) this.stopSource(l.source);
    this.weatherLoops.clear();
    if (!this.ctx || weather === 'clear') return;
    const rain = weather === 'storm' ? 'weather_rain_storm' : 'weather_rain_light';
    const names = weather === 'snow' ? ['weather_wipers'] : [rain, 'weather_wipers', 'weather_wet_tires'];
    for (const name of names) {
      this.load(name).then((buffer) => {
        if (!buffer || this.weather !== weather || this.weatherLoops.has(name)) return;
        const source = this.ctx.createBufferSource();
        source.buffer = buffer;
        source.loop = true;
        const gain = this.ctx.createGain();
        gain.gain.value = 0;
        source.connect(gain).connect(this.master);
        source.start();
        this.weatherLoops.set(name, { source, gain });
      });
    }
  }

  updateWeather() {
    if (this.weather === 'clear') return;
    const on = this.muted ? 0 : this.volume * this.weatherVolume;
    const storm = this.weather === 'storm';
    const s = this.state;
    const setGain = (name, v) => { const l = this.weatherLoops.get(name); if (l) l.gain.gain.value = v; };
    setGain(storm ? 'weather_rain_storm' : 'weather_rain_light', on * (storm ? 0.85 : 0.6));
    setGain('weather_wipers', s.engineRunning || s.cranking ? on * 0.45 : 0);
    setGain('weather_wet_tires', on * Math.min(1, (s.speed ?? 0) / 20) * (storm ? 0.8 : 0.6));
  }

  /** Places each nearby vehicle in the stereo field, louder when close, pitched up while approaching. */
  updateTraffic(sounds) {
    const free = [0, 1, 2, 3];
    const assignment = new Map();
    this.trafficSlots.forEach((id, slot) => {
      const s = id != null && sounds.find((x) => x.id === id);
      if (s) {
        assignment.set(slot, s);
        free.splice(free.indexOf(slot), 1);
      }
    });
    for (const s of sounds) {
      if ([...assignment.values()].some((a) => a.id === s.id)) continue;
      if (!free.length) break;
      assignment.set(free.shift(), s);
    }
    const traffic = [0, 1, 2, 3].map((slot) => {
      const s = assignment.get(slot);
      if (!s) {
        this.trafficSlots[slot] = null;
        return { gain: 0 };
      }
      this.trafficSlots[slot] = s.id;
      const d = Math.max(3, Math.hypot(s.distance, s.lateral));
      return {
        gain: (s.truck ? 1.3 : 1) / (1 + (d / 22) ** 2),
        pitch: Math.min(1.25, Math.max(0.8, 343 / (343 - s.closingSpeed))),
        speed: Math.abs(s.closingSpeed),
        truck: s.truck,
        behind: s.distance < -4,
        pan: Math.max(-1, Math.min(1, (s.lateral / Math.max(5, Math.abs(s.distance))) * 1.5)),
      };
    });
    this.set({ traffic });
  }

  /** A one-shot recording, panned (-1 left ... 1 right). Returns false if it isn't loaded yet. */
  play(name, volume = 1, pan = 0) {
    if (!this.ctx || this.muted) return false;
    const buffer = this.buffers.get(name);
    if (!buffer) {
      // Load it for next time (and play it now, a moment late, if it's quick to load).
      if (this.has(name)) this.load(name).then((b) => b && this.playBuffer(b, volume, pan));
      return this.has(name);
    }
    this.playBuffer(buffer, volume, pan);
    return true;
  }

  playBuffer(buffer, volume, pan) {
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    const gain = this.ctx.createGain();
    gain.gain.value = volume * this.volume;
    const panner = this.ctx.createStereoPanner();
    panner.pan.value = Math.max(-1, Math.min(1, pan));
    source.connect(gain).connect(panner).connect(this.master);
    source.start();
    return source;
  }

  /** A recorded dispatcher, DJ or CB line, with a crackle before and after. */
  async playRadioVoice(name) {
    const buffer = await this.load(name);
    if (!buffer || this.muted) {
      this.onRadioVoiceDone?.();
      return;
    }
    this.trigger('crackle');
    this.radioVoice?.stop?.();
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    this.radioGain.gain.value = Math.min(1, this.volume * this.radioVoiceVolume) * 1.6;
    source.connect(this.radioBus);
    source.onended = () => {
      if (this.radioVoice === source) this.radioVoice = null;
      this.onRadioVoiceDone?.();
    };
    this.radioVoice = source;
    source.start();
  }

  /** The garage's "Hear the Engine": idle, a rev up and back down, about four seconds. */
  async preview(c) {
    if (!this.ctx) return;
    this.ctx.resume();
    this.stopPreview();
    const own = c.recorded && c.loopFile && this.has(c.loopFile);
    const name = own ? c.loopFile : 'engine_idle';
    const buffer = await this.load(name);
    if (!buffer) return;
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    source.loop = true;
    const gain = this.ctx.createGain();
    const t = this.ctx.currentTime;
    const top = own ? 2.2 : 2.6;
    source.playbackRate.setValueAtTime(1, t);
    source.playbackRate.linearRampToValueAtTime(1, t + 1.2);
    source.playbackRate.linearRampToValueAtTime(top, t + 2.4);
    source.playbackRate.linearRampToValueAtTime(1, t + 3.6);
    gain.gain.setValueAtTime(0, t);
    gain.gain.linearRampToValueAtTime(this.volume * 0.8, t + 0.15);
    gain.gain.setValueAtTime(this.volume * 0.8, t + 3.6);
    gain.gain.linearRampToValueAtTime(0, t + 4.2);
    source.connect(gain).connect(this.master);
    source.start();
    source.stop(t + 4.3);
    this.previewSource = source;
  }

  stopPreview() {
    if (this.previewSource) { try { this.previewSource.stop(); } catch { /* done */ } }
    this.previewSource = null;
  }
}
