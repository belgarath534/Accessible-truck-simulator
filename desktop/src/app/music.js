// The menu music and the truck radio, like the iPhone's MusicPlayer: Big Rig Radio (the game's songs, with the DJ
// between songs now and then), or the player's own songs from a folder they choose (Settings, Truck radio).
//
// Music plays through Web Audio, the same way as every other sound in the game: the installed Windows app reads
// all its sounds this way reliably.

const SONGS = ['radio_1_country_rock', 'radio_2_classic_rock', 'radio_3_southern_groove'];
const DJ = ['dj_1', 'dj_2', 'dj_3', 'dj_4'];

export class MusicPlayer {
  constructor() {
    this.mode = 'off';
    this.index = 0;
    this.volume = 0.45;
    this.ducked = false;
    this.paused = false;
    this.weather = 'clear';
    this.language = 'en';
    this.audio = null; // GameAudio: its AudioContext, and the DJ's radio voice
    this.source = 'gameRadio'; // or 'myMusic'
    this.myFiles = []; // [{name, url}]
    this.track = null; // {source, gain, buffer, startedAt, offset, loop}
    this.generation = 0;
  }

  get ctx() { return this.audio?.ctx; }

  /** The songs the radio plays now. */
  get playlist() {
    if (this.source === 'myMusic' && this.myFiles.length) return this.myFiles;
    return SONGS.map((s) => ({ name: s, url: new URL(`../music/${s}.m4a`, import.meta.url).href }));
  }

  get songName() {
    if (this.mode !== 'radio') return null;
    const song = this.playlist[this.index % this.playlist.length];
    if (!song) return null;
    const base = song.name.replace(/\.[^.]+$/, '').replace(/^radio_\d+_/, '');
    return base.split(/[_-]+/).filter(Boolean).map((w) => w[0].toUpperCase() + w.slice(1)).join(' ');
  }

  applyVolume() {
    if (this.track) this.track.gain.gain.value = Math.max(0, Math.min(1, this.volume * (this.ducked ? 0.35 : 1)));
  }

  /** Loads and plays one file. Newer requests replace older ones still loading. */
  async playUrl(url, loop) {
    const gen = ++this.generation;
    this.stopTrack();
    if (!this.ctx) return;
    let buffer = null;
    try {
      const r = await fetch(url);
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      buffer = await this.ctx.decodeAudioData(await r.arrayBuffer());
    } catch (err) {
      console.warn('Music could not play', url, err);
      if (gen === this.generation && this.mode === 'radio' && !loop) setTimeout(() => this.skip(gen), 500);
      return;
    }
    if (gen !== this.generation) return;
    this.startBuffer(buffer, loop, 0, gen);
  }

  startBuffer(buffer, loop, offset, gen) {
    this.ctx.resume();
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    source.loop = loop;
    const gain = this.ctx.createGain();
    source.connect(gain).connect(this.ctx.destination);
    this.track = { source, gain, buffer, loop, offset, startedAt: this.ctx.currentTime, gen };
    this.applyVolume();
    source.onended = () => {
      if (this.track?.source !== source || this.track.stopping) return;
      this.track = null;
      this.ended(gen);
    };
    source.start(0, offset % buffer.duration);
    if (this.paused) this.pauseTrack();
  }

  stopTrack() {
    if (!this.track) return;
    this.track.stopping = true;
    try { this.track.source.stop(); } catch { /* done */ }
    this.track.source.disconnect();
    this.track = null;
  }

  pauseTrack() {
    const t = this.track;
    if (!t || t.pausedAt != null) return;
    t.pausedAt = t.offset + (this.ctx.currentTime - t.startedAt);
    t.stopping = true;
    try { t.source.stop(); } catch { /* done */ }
  }

  resumeTrack() {
    const t = this.track;
    if (!t || t.pausedAt == null) return;
    this.startBuffer(t.buffer, t.loop, t.pausedAt, t.gen);
  }

  playMenu() {
    if (this.mode === 'menu' && this.track) return;
    this.mode = 'menu';
    this.paused = false;
    this.playUrl(new URL('../music/menu_theme.m4a', import.meta.url).href, true);
  }

  startRadio() {
    this.mode = 'radio';
    this.paused = false;
    const list = this.playlist;
    this.index %= list.length;
    this.playUrl(list[this.index].url, false);
    this.onSong?.(this.songName);
  }

  nextSong() { this.index = (this.index + 1) % this.playlist.length; this.startRadio(); }
  previousSong() { this.index = (this.index + this.playlist.length - 1) % this.playlist.length; this.startRadio(); }

  skip(gen) {
    if (gen === this.generation && this.mode === 'radio') this.nextSong();
  }

  stop() {
    this.mode = 'off';
    this.generation++;
    this.stopTrack();
  }

  setPaused(p) {
    this.paused = p;
    if (p) this.pauseTrack(); else this.resumeTrack();
  }

  setDucked(d) {
    this.ducked = d;
    this.applyVolume();
  }

  ended(gen) {
    if (this.mode !== 'radio' || gen !== this.generation) return;
    // On Big Rig Radio the DJ talks between songs now and then.
    if (this.source !== 'myMusic' && Math.random() < 0.5 && this.audio) {
      const weatherLine = { clear: 'dj_weather_clear', rain: 'dj_weather_rain', storm: 'dj_weather_storm', snow: 'dj_weather_snow' }[this.weather];
      const line = Math.random() < 0.5 && weatherLine ? weatherLine : DJ[Math.floor(Math.random() * DJ.length)];
      const file = (this.language !== 'en' ? `voice_${this.language}_` : 'voice_') + line;
      if (this.audio.has(file)) {
        const done = this.audio.onRadioVoiceDone;
        this.audio.onRadioVoiceDone = () => {
          this.audio.onRadioVoiceDone = done;
          done?.();
          if (this.mode === 'radio' && gen === this.generation) this.nextSong();
        };
        this.audio.playRadioVoice(file);
        return;
      }
    }
    this.nextSong();
  }

  /** What SimCore asks for: {action: menu | radio | next | previous | stop | duck | unduck | pause | resume}. */
  command(action) {
    switch (action) {
      case 'menu': this.playMenu(); break;
      case 'radio': this.startRadio(); break;
      case 'next': this.nextSong(); break;
      case 'previous': this.previousSong(); break;
      case 'stop': this.stop(); break;
      case 'duck': this.setDucked(true); break;
      case 'unduck': this.setDucked(false); break;
      case 'pause': this.setPaused(true); break;
      case 'resume': this.setPaused(false); break;
      default: break;
    }
  }
}
