// The menu music and Big Rig Radio, like the iPhone's MusicPlayer: the game's songs in order, with the DJ
// between songs now and then (a word for the truckers or the weather report).

const SONGS = ['radio_1_country_rock', 'radio_2_classic_rock', 'radio_3_southern_groove'];
const DJ = ['dj_1', 'dj_2', 'dj_3', 'dj_4'];

export class MusicPlayer {
  constructor() {
    this.el = new Audio();
    this.el.preload = 'auto';
    this.el.onended = () => this.ended();
    this.mode = 'off';
    this.index = 0;
    this.volume = 0.45;
    this.ducked = false;
    this.paused = false;
    this.weather = 'clear';
    this.language = 'en';
    this.audio = null; // GameAudio, for the DJ's radio voice
    this.onSong = null;
  }

  get songName() {
    if (this.mode !== 'radio') return null;
    return SONGS[this.index].replace(/^radio_\d+_/, '').split('_').map((w) => w[0].toUpperCase() + w.slice(1)).join(' ');
  }

  applyVolume() {
    this.el.volume = Math.max(0, Math.min(1, this.volume * (this.ducked ? 0.35 : 1)));
  }

  playFile(name) {
    this.el.src = new URL(`../music/${name}.m4a`, import.meta.url).href;
    this.applyVolume();
    if (!this.paused) this.el.play().catch(() => {});
  }

  playMenu() {
    if (this.mode === 'menu') return;
    this.mode = 'menu';
    this.el.loop = true;
    this.paused = false;
    this.playFile('menu_theme');
  }

  startRadio() {
    this.mode = 'radio';
    this.el.loop = false;
    this.paused = false;
    this.playFile(SONGS[this.index]);
    this.onSong?.(this.songName);
  }

  nextSong() { this.index = (this.index + 1) % SONGS.length; this.startRadio(); }
  previousSong() { this.index = (this.index + SONGS.length - 1) % SONGS.length; this.startRadio(); }

  stop() {
    this.mode = 'off';
    this.el.pause();
  }

  setPaused(p) {
    this.paused = p;
    if (p) this.el.pause();
    else if (this.mode !== 'off') this.el.play().catch(() => {});
  }

  setDucked(d) {
    this.ducked = d;
    this.applyVolume();
  }

  ended() {
    if (this.mode !== 'radio') return;
    // Now and then the DJ talks between songs.
    if (Math.random() < 0.5 && this.audio) {
      const weatherLine = { clear: 'dj_weather_clear', rain: 'dj_weather_rain', storm: 'dj_weather_storm', snow: 'dj_weather_snow' }[this.weather];
      const line = Math.random() < 0.5 && weatherLine ? weatherLine : DJ[Math.floor(Math.random() * DJ.length)];
      const file = (this.language !== 'en' ? `voice_${this.language}_` : 'voice_') + line;
      if (this.audio.has(file)) {
        this.audio.playRadioVoice(file);
        const done = this.audio.onRadioVoiceDone;
        this.audio.onRadioVoiceDone = () => {
          this.audio.onRadioVoiceDone = done;
          done?.();
          if (this.mode === 'radio') this.nextSong();
        };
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
