// Self-voicing, like the iPhone's: with no screen reader running, the game reads its own menus. Tab, Shift+Tab
// and the Up and Down arrows move; whatever gets the focus is spoken, with what it is and how to use it.

export class SelfVoice {
  constructor(speech, settings) {
    this.speech = speech;
    this.settings = settings;
    document.addEventListener('focusin', (e) => this.focused(e.target));
    document.addEventListener('change', (e) => this.changed(e.target));
    document.addEventListener('input', (e) => { if (e.target.type === 'range') this.changed(e.target); });
    // Messages that appear by themselves (sending feedback, a status line).
    new MutationObserver((records) => {
      for (const r of records) {
        const el = r.target.nodeType === 1 ? r.target : r.target.parentElement;
        if (el?.closest('[role="status"]') && el.textContent.trim()) this.say(el.closest('[role="status"]').textContent);
      }
    }).observe(document.body, { subtree: true, childList: true, characterData: true });
  }

  get active() {
    return this.settings.selfVoicing !== false && !this.speech.screenReaderRunning && !this.speech.usesScreenReader;
  }

  say(text) {
    if (this.active && text?.trim()) this.speech.speak(text.trim(), 'high');
  }

  label(el) {
    return (el.getAttribute('aria-label') || el.labels?.[0]?.textContent || el.textContent || '').trim();
  }

  describe(el) {
    if (!el || el === document.body || el.id === 'drive-surface') return '';
    const hint = el.getAttribute('aria-description');
    const tag = el.tagName;
    let text = '';
    if (tag === 'H1' || tag === 'H2') {
      text = `${el.textContent.trim()}, heading`;
      // A screen's title: also read what's under it on the main menu (bank, town, truck).
      if (el.closest('#menu')) text += '. ' + [...document.querySelectorAll('#menu-status p')].map((x) => x.textContent).join(' ');
      if (el.closest('#loading')) text += '. Loading.';
    } else if (tag === 'BUTTON') {
      const pressed = el.getAttribute('aria-pressed');
      text = `${this.label(el)}, button${pressed === 'true' ? ', on' : pressed === 'false' ? ', off' : ''}`;
    } else if (tag === 'SELECT') {
      text = `${this.label(el)}: ${el.selectedOptions[0]?.textContent ?? ''}. Combo box: Up and Down arrows change it`;
    } else if (tag === 'INPUT' && el.type === 'range') {
      text = `${this.label(el)}: ${el.getAttribute('aria-valuetext') ?? el.value}. Slider: Left and Right arrows change it`;
    } else if (tag === 'INPUT' && el.type === 'checkbox') {
      text = `${this.label(el)}, check box, ${el.checked ? 'checked' : 'not checked'}. Space changes it`;
    } else if (tag === 'INPUT' || tag === 'TEXTAREA') {
      text = `${this.label(el)}, edit text, ${el.value ? el.value : 'blank'}. Type, then Enter`;
    } else {
      text = el.textContent.trim();
    }
    return hint ? `${text}. ${hint}` : text;
  }

  focused(el) {
    if (!this.active) return;
    // The driving screen talks for itself.
    if (el.closest?.('#drive')) return;
    this.say(this.describe(el));
  }

  changed(el) {
    if (!this.active || el.closest?.('#drive')) return;
    if (el.tagName === 'SELECT') this.say(el.selectedOptions[0]?.textContent);
    else if (el.type === 'range') this.say(el.getAttribute('aria-valuetext') ?? el.value);
    else if (el.type === 'checkbox') this.say(el.checked ? 'checked' : 'not checked');
  }
}
