// Keyboard and game controller input, the same keys as the iPhone version with a keyboard (HardwareInput.swift).
// Press slash or F1 while driving to hear them all.

const KEY_ACTIONS = {
  BracketLeft: 'signalLeft',
  BracketRight: 'signalRight',
  Backspace: 'cancelSignal',
  KeyI: 'dashboard',
  KeyG: 'roadAhead',
  KeyE: 'aroundMe',
  KeyX: 'shiftUp',
  KeyZ: 'shiftDown',
  KeyN: 'toggleEngine',
  KeyH: 'horn',
  KeyC: 'cruise',
  Space: 'cruise',
  Digit4: 'fourWheelDrive',
  KeyL: 'siren',
  KeyK: 'skipDocking',
  KeyR: 'radio',
  Comma: 'previousSong',
  Period: 'nextSong',
  Equal: 'faster',
  NumpadAdd: 'faster',
  Minus: 'slower',
  NumpadSubtract: 'slower',
  Enter: 'openStore',
  Escape: 'pause',
  Slash: 'help',
  F1: 'help',
};

// Xbox layout: right trigger accelerate, left trigger brake, left stick steer.
const PAD_ACTIONS = {
  0: 'dashboard', // A
  1: 'horn', // B
  2: 'roadAhead', // X
  3: 'toggleEngine', // Y
  4: 'signalLeft', // LB
  5: 'signalRight', // RB
  8: 'cancelSignal', // View
  9: 'pause', // Menu
  10: 'cruise', // left stick click
  11: 'shiftUp', // right stick click
  12: 'radio', // D-pad up
  13: 'aroundMe', // D-pad down
  14: 'previousSong', // D-pad left
  15: 'nextSong', // D-pad right
};

const DRIVE_KEYS = new Set(['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'KeyW', 'KeyA', 'KeyS', 'KeyD']);

export class Input {
  constructor() {
    this.down = new Set();
    this.padPressed = new Map();
    this.onAction = null;
    this.enabled = false;
    this.keydown = (e) => {
      if (!this.enabled || e.ctrlKey || e.altKey || e.metaKey) return;
      if (DRIVE_KEYS.has(e.code)) {
        this.down.add(e.code);
        e.preventDefault();
        return;
      }
      const action = KEY_ACTIONS[e.code];
      if (action) {
        e.preventDefault();
        e.stopPropagation();
        if (!e.repeat) this.onAction?.(action);
      }
    };
    this.keyup = (e) => this.down.delete(e.code);
    this.blur = () => this.down.clear();
    window.addEventListener('keydown', this.keydown, true);
    window.addEventListener('keyup', this.keyup, true);
    window.addEventListener('blur', this.blur);
  }

  reset() {
    this.down.clear();
  }

  /** Continuous controls, polled every frame; also fires controller button actions. */
  poll() {
    const k = (...codes) => codes.some((c) => this.down.has(c));
    let throttle = k('ArrowUp', 'KeyW') ? 1 : 0;
    let brake = k('ArrowDown', 'KeyS') ? 1 : 0;
    let steer = (k('ArrowRight', 'KeyD') ? 1 : 0) - (k('ArrowLeft', 'KeyA') ? 1 : 0);
    for (const pad of navigator.getGamepads?.() ?? []) {
      if (!pad) continue;
      throttle = Math.max(throttle, pad.buttons[7]?.value ?? 0);
      brake = Math.max(brake, pad.buttons[6]?.value ?? 0);
      const x = pad.axes[0] ?? 0;
      if (Math.abs(x) > 0.08) steer += x;
      for (const [index, action] of Object.entries(PAD_ACTIONS)) {
        const pressed = !!pad.buttons[index]?.pressed;
        const key = `${pad.index}:${index}`;
        if (pressed && !this.padPressed.get(key) && this.enabled) this.onAction?.(action);
        this.padPressed.set(key, pressed);
      }
    }
    return { throttle, brake, steer: Math.max(-1, Math.min(1, steer)) };
  }

  /** Controller vibration: a short tap, or the engine's steady rumble (0 to 1). */
  vibrate(strong, weak, ms) {
    for (const pad of navigator.getGamepads?.() ?? []) {
      pad?.vibrationActuator?.playEffect?.('dual-rumble', { duration: ms, strongMagnitude: strong, weakMagnitude: weak }).catch(() => {});
    }
  }
}
