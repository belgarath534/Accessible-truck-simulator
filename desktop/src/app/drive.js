// One drive: the game loop. SimCore (the iPhone game's code) runs the drive and says what to speak and play;
// this sends it the keys each frame and does what it asks.

export class Drive {
  constructor({ sim, start, settings, audio, music, speech, input, view, onPause, onStore, onFinish }) {
    Object.assign(this, { sim, settings, audio, music, speech, input, view, onPause, onStore, onFinish });
    this.startReply = start;
    this.paused = false;
    this.finished = false;
    this.raf = null;
    this.actions = [];
    this.lastTime = 0;
    this.radioVoiceDone = false;
    this.lastRumble = 0;
  }

  start() {
    this.audio.onRadioVoiceDone = () => { this.radioVoiceDone = true; };
    this.speech.onSpeakingChanged = (speaking) => { this.speaking = speaking; };
    this.input.onAction = (a) => this.actions.push(a);
    this.input.reset();
    this.input.enabled = true;
    this.apply(this.startReply);
    this.raf = requestAnimationFrame((t) => this.tick(t));
  }

  stop() {
    cancelAnimationFrame(this.raf);
    this.raf = null;
    this.input.enabled = false;
    this.input.onAction = null;
    this.audio.stop();
    this.speech.stop();
    const el = document.getElementById('caption');
    if (el) el.hidden = true;
  }

  /** Speech, sounds, music and screens from a SimCore reply. */
  apply(reply) {
    if (!reply) return;
    if (reply.careerSave) this.settings.saveCareer(reply.careerSave);
    for (const c of reply.commands ?? []) {
      if (c.cmd === 'music') {
        this.music.command(c.action);
        if (['radio', 'next', 'previous'].includes(c.action) && this.userRadio) {
          this.speech.speak(`Radio: ${this.music.songName ?? 'on'}.`, 'high');
        }
      } else if (c.cmd === 'stopSpeech') {
        this.speech.stop();
      } else if (c.cmd === 'tap') {
        if (this.settings.haptics) this.input.vibrate(c.intensity, c.sharpness, 120);
      } else if (c.cmd === 'tutorialDone') {
        this.settings.tutorialDone = true;
      }
    }
    this.userRadio = false;
    for (const s of reply.say ?? []) {
      this.speech.speak(s.text, s.priority);
      this.caption(s.text);
    }
    this.audio.frame(reply);
    if (reply.view) this.view.draw(reply.view);
    if (this.settings.haptics && Math.abs((reply.rumble ?? 0) - this.lastRumble) > 0.05) {
      this.lastRumble = reply.rumble ?? 0;
      this.input.vibrate(this.lastRumble, this.lastRumble * 0.5, 1000);
    }
    if (reply.paused && !this.paused) {
      this.paused = true;
      this.input.enabled = false;
      this.input.reset();
      if (reply.inStore) this.onStore(); else this.onPause(reply.tripStatus ?? '', reply);
    } else if (!reply.paused && this.paused) {
      this.paused = false;
      this.input.enabled = true;
    }
    if (reply.finished && !this.finished) {
      this.finished = true;
      this.input.enabled = false;
      this.onFinish(reply.finished);
    }
  }

  /** Shows what was said on screen, long enough to read (about a third of a second a word, at least 4 seconds). */
  caption(text) {
    const el = document.getElementById('caption');
    if (!el || !this.settings.captions) return;
    el.textContent = text;
    el.hidden = false;
    clearTimeout(this.captionTimer);
    this.captionTimer = setTimeout(() => { el.hidden = true; }, Math.max(4000, text.split(' ').length * 330));
  }

  tick(time) {
    this.raf = requestAnimationFrame((t) => this.tick(t));
    const dt = this.lastTime ? Math.min(0.1, (time - this.lastTime) / 1000) : 1 / 60;
    this.lastTime = time;
    if (this.finished) return;
    const pedals = this.input.poll();
    if (this.paused && !this.actions.length) return;
    const actions = this.actions;
    this.actions = [];
    if (actions.some((a) => ['radio', 'nextSong', 'previousSong'].includes(a))) this.userRadio = true;
    const reply = this.sim.call('frame', {
      dt, ...pedals, actions,
      speaking: !!this.speaking, radioVoiceDone: this.radioVoiceDone, song: this.music.songName ?? undefined,
    });
    this.radioVoiceDone = false;
    this.apply(reply);
  }

  /** Pause menu and store choices. */
  op(name, fields) {
    const reply = this.sim.call(name, fields);
    this.lastTime = 0;
    this.apply(reply);
    return reply;
  }
}
