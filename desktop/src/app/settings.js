// Player settings and the career save, kept on this computer. Setting names match the iPhone version.

const DEFAULTS = {
  units: 'imperial',
  assist: 'medium',
  speechMode: 'gameVoice',
  voiceRate: 1.1,
  volume: 0.8,
  beepVolume: 0.8,
  weatherVolume: 0.5,
  ambienceVolume: 0.8,
  musicVolume: 0.45,
  radioVoiceVolume: 0.9,
  laneGuidanceTone: true,
  announceSpeed: true,
  announceGears: false,
  manualGearbox: false,
  haptics: true,
  radioOnStart: true,
  menuMusic: true,
  traffic: false,
  wildlife: true,
  tiredness: true,
  turbo: false,
  docking: true,
  radioVoices: true,
  freeDriveDispatch: true,
  placesAlongRoad: true,
  weather: true,
  tutorialDone: false,
  language: 'auto',
  captions: true,
  setupDone: false,
  selfVoicing: true,
  voicePackOn: false,
  voicePackVoice: 'bm_lewis',
  voicePackSpeed: 1.0,
  voicePackVolume: 0.8,
  radioSource: 'gameRadio',
  musicFolder: '',
};

const KEY = 'truckSim.settings';
const CAREER = 'truckSim.career';

export function loadSettings() {
  let saved = {};
  try {
    saved = JSON.parse(localStorage.getItem(KEY) ?? '{}');
  } catch {
    saved = {};
  }
  // The first Windows version's names.
  if ('laneTone' in saved && !('laneGuidanceTone' in saved)) saved.laneGuidanceTone = saved.laneTone;
  // 1.6: driving speech uses the game's own voice unless the player picks the screen reader.
  if (saved.speechMode === 'auto' || saved.speechMode === 'voice') saved.speechMode = 'gameVoice';
  const settings = { ...DEFAULTS, ...saved };
  const store = () => {
    try { localStorage.setItem(KEY, JSON.stringify(settings)); } catch { /* not saved this time */ }
  };
  Object.defineProperty(settings, 'loadCareer', {
    value: () => { try { return localStorage.getItem(CAREER); } catch { return null; } },
  });
  Object.defineProperty(settings, 'saveCareer', {
    value: (json) => { try { localStorage.setItem(CAREER, json); } catch { /* not saved this time */ } },
  });
  return new Proxy(settings, {
    set(target, prop, value) {
      target[prop] = value;
      store();
      return true;
    },
  });
}

/** The settings SimCore uses, as plain values. */
export function simSettings(settings) {
  const out = {};
  for (const k of Object.keys(DEFAULTS)) out[k] = settings[k];
  return out;
}
