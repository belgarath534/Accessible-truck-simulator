// The game window: menus, settings and drives. The game itself (career, jobs, drives, everything it says) is the
// iPhone version's SimCore, running as WebAssembly (simcore.js).

import { GameAudio } from './audio.js';
import { MusicPlayer } from './music.js';
import { Speech } from './speech.js';
import { Input } from './input.js';
import { DriveView } from './view.js';
import { Drive } from './drive.js';
import { SimCore } from './simcore.js';
import { loadSettings, simSettings } from './settings.js';
import { SelfVoice } from './selfvoice.js';
import { VoicePack, VOICES, SPEEDS } from './voicepack.js';

const $ = (id) => document.getElementById(id);
const settings = loadSettings();
const audio = new GameAudio();
const music = new MusicPlayer();
const speech = new Speech();
const input = new Input();
const view = new DriveView($('drive-canvas'));
const selfVoice = new SelfVoice(speech, settings);
const voicePack = new VoicePack(audio, settings);
speech.voicePack = voicePack;
let sim = null;
let drive = null;
let lastStart = null;

function applySpeechSettings() {
  speech.mode = settings.speechMode;
  speech.rate = settings.voiceRate;
  speech.useVoicePack = !!settings.voicePackOn;
}
applySpeechSettings();

/** Hands a reply's career save (if any) to this computer's storage. */
function keep(reply) {
  if (reply?.careerSave) settings.saveCareer(reply.careerSave);
  return reply;
}

function call(op, fields) {
  return keep(sim.call(op, fields));
}

// MARK: Screens

function show(id) {
  for (const el of document.querySelectorAll('.screen')) el.hidden = el.id !== id;
  const target = id === 'drive' ? $('drive-surface') : document.querySelector(`#${id} h1`);
  requestAnimationFrame(() => target?.focus());
}

function menuMusic() {
  music.volume = settings.musicVolume;
  if (settings.menuMusic) music.playMenu(); else music.stop();
}

function showMenu() {
  const m = call('menu').menu;
  const done = settings.tutorialDone;
  const status = $('menu-status');
  status.replaceChildren(...(m.status ?? []).map((line) => Object.assign(document.createElement('p'), { textContent: line })));
  $('btn-tutorial-first').hidden = done;
  $('btn-tutorial').hidden = !done;
  $('btn-advanced').hidden = !done;
  $('btn-continue').hidden = !m.hasSavedDrive;
  $('btn-free').setAttribute('aria-description', m.freeDriveHint ?? '');
  $('btn-turbo').textContent = call('translate', { texts: [`Turbo Mode: ${settings.turbo ? 'on' : 'off'}`] }).texts[0];
  for (const id of ['pause', 'results', 'store']) $(id).hidden = true;
  show('menu');
  menuMusic();
  requestAnimationFrame(() => (done ? (m.hasSavedDrive ? $('btn-continue') : $('btn-jobs')) : $('btn-tutorial-first')).focus());
  // Like the iPhone: what your drivers did while you were away, and achievements just earned.
  const notes = [];
  const report = call('driverReport').text;
  if (report) notes.push(report);
  for (const a of call('achievementsUnlocked').items ?? []) notes.push(`Achievement earned! ${a}`);
  if (updates.pending) { notes.push(updates.pending); updates.pending = null; audio.play('fx_update_available', 0.9); }
  if (notes.length) notice(notes.join(' '));
}

/** A message with an OK button, like the iPhone's alerts. */
function notice(text, then) {
  $('notice-text').textContent = text;
  $('notice').hidden = false;
  // A screen reader reads the message itself (it's an alert); otherwise the game says it.
  if (!speech.screenReaderRunning) speech.speak(text, 'high');
  const back = document.activeElement;
  requestAnimationFrame(() => $('btn-notice-ok').focus());
  $('btn-notice-ok').onclick = () => {
    $('notice').hidden = true;
    speech.stop();
    if (then) then(); else back?.focus?.();
  };
}

/** A list of choices: each item {label, hint?, onChoose}. */
function showList(title, note, items, onBack = showMenu) {
  $('list-title').textContent = title;
  $('list-note').textContent = note ?? '';
  const box = $('list-items');
  box.replaceChildren();
  for (const item of items) {
    const b = document.createElement('button');
    b.textContent = item.label;
    if (item.hint) b.setAttribute('aria-description', item.hint);
    b.onclick = item.onChoose;
    box.append(b);
  }
  $('list-back').onclick = onBack;
  show('list');
}

// MARK: Game menus (Garage, Company and the rest come from SimCore, like the iPhone's)

function openScreen(name) {
  renderScreen(call('screen', { name }), true);
}

function renderScreen(r, fresh) {
  if (r.closed) { showMenu(); return; }
  for (const c of r.commands ?? []) menuCommand(c);
  if (r.startDrive) { startDrive(r.startDrive); return; }
  const focusIndex = fresh || r.newScreen ? null : Number(document.activeElement?.dataset?.index ?? NaN);
  $('list-title').textContent = r.title;
  $('list-note').textContent = '';
  const box = $('list-items');
  box.replaceChildren();
  for (const item of r.items) {
    let el;
    if (item.kind === 'header') {
      el = Object.assign(document.createElement('h2'), { textContent: item.label });
    } else if (item.kind === 'text') {
      el = Object.assign(document.createElement('p'), { textContent: item.label });
      el.tabIndex = -1;
    } else if (item.kind === 'choice') {
      el = document.createElement('div');
      el.className = 'field';
      const id = `field-${item.id}`;
      const label = Object.assign(document.createElement('label'), { textContent: item.label, htmlFor: id });
      const select = Object.assign(document.createElement('select'), { id });
      for (const o of item.options) select.append(new Option(o.text, o.value));
      select.value = item.value;
      select.dataset.index = item.id;
      select.onchange = () => renderScreen(call('field', { index: item.id, value: select.value }));
      el.append(label, select);
    } else if (item.kind === 'field') {
      el = document.createElement('div');
      el.className = 'field';
      const id = `field-${item.id}`;
      const label = Object.assign(document.createElement('label'), { textContent: item.label, htmlFor: id });
      const input = Object.assign(document.createElement('input'), { id, type: 'text', value: item.value ?? '', maxLength: 40 });
      if (item.hint) input.setAttribute('aria-description', item.hint);
      input.dataset.index = item.id;
      const save = () => { if (input.value !== (item.value ?? '')) renderScreen(call('field', { index: item.id, value: input.value })); };
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); save(); speech.speak('Saved.', 'high'); } });
      input.addEventListener('change', save);
      el.append(label, input);
    } else {
      el = Object.assign(document.createElement('button'), { textContent: item.label });
      if (item.hint) el.setAttribute('aria-description', item.hint);
      el.dataset.index = item.id;
      el.onclick = () => renderScreen(call('choose', { index: item.id }));
    }
    box.append(el);
  }
  $('list-back').onclick = () => renderScreen(call('back'), true);
  const first = () => box.querySelector('button, input, select');
  if (fresh || r.newScreen || Number.isNaN(focusIndex)) {
    show('list');
  } else {
    // Same screen after a choice: keep the focus where it was.
    requestAnimationFrame(() => (box.querySelector(`[data-index="${focusIndex}"]`) ?? first())?.focus());
  }
  if (r.message) notice(r.message);
}

/** Sounds a menu asks for: trying a horn or hearing an engine. */
async function menuCommand(c) {
  await audio.init().catch(() => {});
  if (c.cmd === 'effect') audio.playBuffer?.(await audio.load(c.name), c.volume ?? 1, 0);
  if (c.cmd === 'preview') audio.preview(c);
}

// Up and Down arrows move through a screen's items, like a game menu: buttons, and in the game's lists the text
// and headings too, so self-voicing can read everything. (Combo boxes and sliders keep their own arrows.)
document.addEventListener('keydown', (e) => {
  if (!['ArrowUp', 'ArrowDown'].includes(e.key) || e.altKey || e.ctrlKey) return;
  const active = document.activeElement;
  if (!active || ['SELECT', 'TEXTAREA'].includes(active.tagName) || (active.tagName === 'INPUT' && active.type !== 'checkbox')) return;
  const screen = active.closest('#list, #settings, #help, #feedback, #menu, .dialog');
  if (!screen) return;
  const items = [...screen.querySelectorAll('h1, h2, p, li, button, input, select, textarea')]
    .filter((el) => !el.hidden && !el.closest('[hidden]') && el.offsetParent !== null && (el.textContent.trim() || el.matches('input, select, textarea')));
  const i = items.indexOf(active);
  if (i < 0) return;
  e.preventDefault();
  const next = items[(i + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length];
  if (!next.matches('button, input, select, textarea, a')) next.tabIndex = -1;
  next.focus();
});

// MARK: Drives

async function startDrive(fields) {
  lastStart = fields;
  await audio.init().catch((err) => console.error('Audio failed to start', err));
  music.audio = audio;
  music.volume = settings.musicVolume;
  music.stop();
  // With a screen reader running, it reads the results screen itself; the game just says "Delivered!".
  call('screenReader', { on: speech.usesScreenReader || speech.screenReaderRunning });
  call('settings', { settings: simSettings(settings) });
  const reply = call('startDrive', fields);
  if (reply.error) {
    speech.speak("That drive isn't available anymore.", 'high');
    showMenu();
    return;
  }
  show('drive');
  drive = new Drive({
    sim, start: reply, settings, audio, music, speech, input, view,
    onPause: (status, r) => {
      $('pause-status').textContent = status;
      $('btn-store').hidden = !r.storeOpen && !drive?.storeWasOpen;
      $('btn-end-free').hidden = fields.mode !== 'freeDrive';
      $('btn-save-later').hidden = ['tutorial', 'advancedTutorial'].includes(fields.mode);
      $('pause').hidden = false;
      requestAnimationFrame(() => $('btn-resume').focus());
    },
    onStore: () => openStore(),
    onFinish: (results) => showResults(results),
  });
  drive.start();
}

function showResults(r) {
  const tutorial = ['tutorial', 'advancedTutorial'].includes(lastStart?.mode);
  $('results-title').textContent = tutorial ? 'Tutorial Complete!' : lastStart?.mode === 'freeDrive' ? 'Drive Ended' : 'Finished!';
  $('results-text').textContent = r.text ?? '';
  const pay = $('results-pay');
  pay.replaceChildren();
  for (const line of r.payout ?? []) {
    const li = document.createElement('li');
    li.textContent = `${line.label}: ${line.amount < 0 ? '-' : ''}$${Math.abs(line.amount).toLocaleString('en-US')}`;
    pay.append(li);
  }
  if (r.total != null) {
    const li = document.createElement('li');
    li.textContent = `Total: ${r.total < 0 ? '-' : ''}$${Math.abs(r.total).toLocaleString('en-US')}`;
    pay.append(li);
  }
  for (const n of r.news ?? []) {
    const li = document.createElement('li');
    li.textContent = n;
    pay.append(li);
  }
  $('btn-again').hidden = tutorial || ['job', 'continue', 'duel', 'race'].includes(lastStart?.mode);
  $('btn-results-menu').textContent = call('translate', { texts: [lastStart?.mode === 'duel' ? 'Continue the Duel' : lastStart?.mode === 'race' ? 'See the Results' : 'Main Menu'] }).texts[0];
  $('results').hidden = false;
  requestAnimationFrame(() => ($('btn-again').hidden ? $('btn-results-menu') : $('btn-again')).focus());
}

function endDrive(op = 'quit') {
  if (drive && !drive.finished) call(op);
  else if (drive) call('quit');
  drive?.stop();
  drive = null;
  for (const id of ['pause', 'results', 'store']) $(id).hidden = true;
  // A duel turn goes back to the duel: the next player, or the results.
  if (lastStart?.mode === 'duel') { renderScreen(call('duelTurnDone'), true); menuMusic(); return; }
  if (lastStart?.mode === 'race') { renderScreen(call('raceDone'), true); menuMusic(); return; }
  showMenu();
}

function resume() {
  $('pause').hidden = true;
  $('store').hidden = true;
  drive?.op('resume');
  $('drive-surface').focus();
}

function openStore() {
  const reply = call('store');
  const box = $('store-items');
  box.replaceChildren();
  for (const item of reply.items ?? []) {
    const b = document.createElement('button');
    b.textContent = item.text;
    b.onclick = () => drive?.op('buy', { id: item.id });
    box.append(b);
  }
  $('pause').hidden = true;
  $('store').hidden = false;
  requestAnimationFrame(() => box.querySelector('button')?.focus());
}

function showJobs() {
  const reply = call('jobs');
  showList('Jobs', 'Choose a delivery. Each one says where it goes, what it pays and the time limit.',
    (reply.jobs ?? []).map((job) => ({ label: job.text, onChoose: () => startDrive({ mode: 'job', id: job.id }) })));
}

$('btn-tutorial-first').onclick = () => startDrive({ mode: 'tutorial' });
$('btn-tutorial').onclick = () => startDrive({ mode: 'tutorial' });
$('btn-advanced').onclick = () => startDrive({ mode: 'advancedTutorial' });
$('btn-continue').onclick = () => startDrive({ mode: 'continue' });
$('btn-jobs').onclick = showJobs;
$('btn-free').onclick = () => startDrive({ mode: 'freeDrive' });
$('btn-practice').onclick = () => startDrive({ mode: 'practice' });
$('btn-help').onclick = () => show('help');
$('btn-turbo').onclick = () => {
  settings.turbo = !settings.turbo;
  call('settings', { settings: simSettings(settings) });
  $('btn-turbo').textContent = call('translate', { texts: [`Turbo Mode: ${settings.turbo ? 'on' : 'off'}`] }).texts[0];
  speech.speak(settings.turbo ? 'Turbo Mode on: no speed limit, no police, and a bonus for your top speed on jobs and Free Drive. Burns fuel fast.' : 'Turbo Mode off.', 'high');
};
$('btn-company').onclick = () => openScreen('company');
$('btn-garage').onclick = () => openScreen('garage');
$('btn-trails').onclick = () => openScreen('trails');
$('btn-duel').onclick = () => openScreen('duel');
$('btn-race').onclick = () => openScreen('race');
$('btn-whatsnew').onclick = () => openScreen('whatsNew');
$('btn-achievements').onclick = () => openScreen('achievements');
$('btn-stats').onclick = () => openScreen('stats');
$('btn-credits').onclick = () => openScreen('credits');
$('btn-feedback').onclick = () => { feedbackNote(); show('feedback'); };

// MARK: Updates: the game finds new versions on GitHub and installs them itself.

const updates = { state: 'idle', version: null };

function updateStatus(text) {
  $('updates-status').textContent = text;
}

function updateButtons() {
  $('btn-update-check').hidden = ['downloading', 'ready'].includes(updates.state);
  $('btn-update-download').hidden = updates.state !== 'available';
  $('btn-update-install').hidden = updates.state !== 'ready';
  if (updates.version) $('btn-update-download').textContent = `Download Version ${updates.version}`;
}

/** Checks GitHub for a newer version. Quiet: only says something when there is one (the check at start). */
async function checkForUpdate(quiet = false) {
  const api = window.truckSim;
  if (!api?.checkForUpdate || updates.state === 'checking' || updates.state === 'downloading') return;
  updates.state = 'checking';
  updateButtons();
  if (!quiet) updateStatus('Checking for updates…');
  const r = await api.checkForUpdate();
  $('updates-version').textContent = `You have version ${r.current}.`;
  if (r.available) {
    updates.state = 'available';
    updates.version = r.version;
    await audio.init().catch(() => {});
    audio.play('fx_update_available', 0.9);
    const text = `Update available! Version ${r.version} is out. You have ${r.current}.`;
    updateStatus(text);
    // Not in the middle of a drive: it waits for the main menu.
    if (quiet && drive) updates.pending = `${text} Open Check for Updates on the main menu to download it.`;
    else if (quiet) notice(`${text} Open Check for Updates on the main menu to download it.`);
    else $('btn-update-download').focus();
  } else {
    updates.state = 'idle';
    if (!quiet) {
      updateStatus(r.notInstalled ? 'Updates only work in the installed game, not the zip version.'
        : r.error ? "Couldn't check for updates. Check your internet connection and try again."
          : `You're up to date. Version ${r.current} is the newest.`);
    }
  }
  updateButtons();
}

$('btn-updates').onclick = () => {
  updateButtons();
  show('updates');
  if (updates.state === 'idle') checkForUpdate();
};
$('btn-update-check').onclick = () => checkForUpdate();
$('btn-update-download').onclick = async () => {
  updates.state = 'downloading';
  updateButtons();
  updateStatus(`Downloading version ${updates.version}: 0 percent.`);
  let lastTen = 0;
  window.truckSim.onUpdateProgress((f) => {
    const pct = Math.floor(f * 100);
    $('updates-status').dataset.percent = pct;
    // Said every 25 percent; shown every 10.
    const ten = Math.floor(pct / 10) * 10;
    if (ten !== lastTen) {
      lastTen = ten;
      if (ten % 25 === 0 || ten === 50) updateStatus(`Downloading: ${ten} percent.`);
    }
  });
  const r = await window.truckSim.downloadUpdate();
  if (r?.error) {
    updates.state = 'available';
    updateStatus("The download didn't work. Check your internet connection and try again.");
    updateButtons();
  }
};
window.truckSim?.onUpdateReady?.(async () => {
  updates.state = 'ready';
  await audio.init().catch(() => {});
  audio.play('fx_update_ready', 0.9);
  updateStatus(`Version ${updates.version} is ready! Choose Restart and Install. Your career is kept.`);
  updateButtons();
  $('btn-update-install').focus();
});
$('btn-update-install').onclick = () => {
  updateStatus('Restarting to install the update…');
  window.truckSim.installUpdate();
};

// MARK: Send Feedback (the same form as the iPhone version)

const FEEDBACK_URL = 'https://formspree.io/f/mkjnkenn';
const IDEAS_EMAIL = 'support@dungen-descent.org';

function feedbackDetails() {
  const version = window.truckSim?.version?.() ?? '?';
  return `Game ${version}, Windows`;
}

function feedbackNote() {
  const idea = $('fb-kind').value === 'idea';
  $('fb-note').textContent = idea
    ? 'Ideas open your email app with your message ready to send. This is a trucking game: ideas about trucks, roads, jobs, towns and accessibility can make it in. Planes, trains, boats and other kinds of games won\'t be added.'
    : 'Send goes straight to the developer, with your game version filled in. No account needed. Add your email if you\'d like an answer.';
  $('fb-send').textContent = idea ? 'Send by Email' : 'Send';
}
$('fb-kind').onchange = feedbackNote;
$('fb-send').onclick = async () => {
  const text = $('fb-message').value.trim();
  if (!text) { speech.speak('Type a message first.', 'high'); $('fb-message').focus(); return; }
  const kind = $('fb-kind').value;
  if (kind === 'idea' && window.truckSim?.openEmail) {
    const url = `mailto:${IDEAS_EMAIL}?subject=${encodeURIComponent('Accessible Truck Simulator idea')}&body=${encodeURIComponent(`${text}\n\n---\n${feedbackDetails()}`)}`;
    window.truckSim.openEmail(url);
    $('fb-status').textContent = 'Your email app is open with your idea. Send it from there. Thank you!';
    return;
  }
  const email = $('fb-email').value.trim();
  const body = { game: 'Accessible Truck Simulator', type: kind, message: text, platform: 'windows', details: feedbackDetails(),
    _subject: `Accessible Truck Simulator ${kind}` };
  if (email.includes('@') && email.includes('.')) { body.email = email; body._replyto = email; }
  $('fb-send').disabled = true;
  $('fb-status').textContent = 'Sending...';
  let ok = false;
  try {
    const r = await fetch(FEEDBACK_URL, { method: 'POST', headers: { Accept: 'application/json', 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    ok = r.ok;
  } catch { ok = false; }
  $('fb-send').disabled = false;
  if (ok) $('fb-message').value = '';
  $('fb-status').textContent = ok ? 'Sent. Thank you!' : "Couldn't send. Check your connection and try again.";
};
$('btn-settings').onclick = () => { buildSettings(); show('settings'); };
$('btn-quit').onclick = () => (window.truckSim?.quit ? window.truckSim.quit() : window.close());
for (const b of document.querySelectorAll('.back')) b.onclick = showMenu;
$('notice').addEventListener('keydown', (e) => { if (e.key === 'Escape' || e.key === 'Tab') { e.preventDefault(); if (e.key === 'Escape') $('btn-notice-ok').click(); } });

$('btn-resume').onclick = resume;
$('btn-store').onclick = () => drive?.op('frame', { dt: 0, actions: ['openStore'] });
$('btn-store-leave').onclick = resume;
$('btn-end-free').onclick = () => { $('pause').hidden = true; drive?.op('endFreeDrive'); };
$('btn-save-later').onclick = () => {
  call('saveForLater');
  drive?.stop();
  drive = null;
  speech.speak('Drive saved. Choose Continue Saved Drive to pick it up.', 'high');
  showMenu();
};
$('btn-restart').onclick = () => {
  $('pause').hidden = true;
  drive?.op('restart');
  $('drive-surface').focus();
};
$('btn-quit-drive').onclick = () => endDrive('quit');
$('btn-again').onclick = () => {
  $('results').hidden = true;
  const again = lastStart;
  drive?.stop();
  drive = null;
  call('quit');
  startDrive(again);
};
$('btn-results-menu').onclick = () => endDrive('quit');

for (const dialog of [$('pause'), $('store')]) {
  dialog.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      resume();
    }
  });
}
// Keep focus inside an open dialog.
for (const dialog of [$('pause'), $('results'), $('store')]) {
  dialog.addEventListener('keydown', (e) => {
    if (e.key !== 'Tab') return;
    const buttons = [...dialog.querySelectorAll('button')].filter((b) => !b.hidden);
    const i = buttons.indexOf(document.activeElement);
    e.preventDefault();
    buttons[(i + (e.shiftKey ? buttons.length - 1 : 1)) % buttons.length].focus();
  });
}

// MARK: Settings

const SETTINGS = [
  { key: 'language', label: 'Language', choices: [['auto', 'Follow Windows'], ['en', 'English'], ['tr', 'Türkçe']] },
  { key: 'selfVoicing', label: 'Self-voicing: the game reads its own menus when no screen reader is running' },
  { key: 'speechMode', label: 'Speech while driving', choices: [['gameVoice', "The game's own voice: the Windows voice, or the Voice Pack. Nothing is missed, even with NVDA running"], ['screenReader', 'Through my screen reader (NVDA, JAWS or Narrator). Some messages can be skipped when many come at once']] },
  { key: 'voiceRate', label: 'Windows voice speed', range: [0.7, 2, 0.1] },
  { key: 'units', label: 'Units', choices: [['imperial', 'Miles and miles per hour'], ['metric', 'Kilometers and kilometers per hour']] },
  { key: 'assist', label: 'Steering help', choices: [['high', 'High: easiest'], ['medium', 'Medium'], ['low', 'Low'], ['off', 'Off: realistic, hardest']] },
  { key: 'volume', label: 'Game volume', range: [0, 1, 0.05] },
  { key: 'beepVolume', label: 'Beeps volume: lane guidance, the drop-off beacon and the backup alarm', range: [0, 1, 0.05] },
  { key: 'weatherVolume', label: 'Weather volume: rain, wipers and thunder', range: [0, 1, 0.05] },
  { key: 'ambienceVolume', label: 'Town and background sounds volume', range: [0, 1, 0.05] },
  { key: 'musicVolume', label: 'Music and radio volume', range: [0, 1, 0.05] },
  { key: 'radioSource', label: 'Truck radio', choices: [['gameRadio', "Big Rig Radio (the game's songs)"], ['myMusic', 'My music: songs from a folder on this computer']] },
  { key: 'musicFolder', label: 'Choose Music Folder', folder: true },
  { key: 'radioVoiceVolume', label: 'Dispatcher and CB voices volume', range: [0, 1, 0.05] },
  { key: 'laneGuidanceTone', label: 'Lane guidance beeps' },
  { key: 'announceSpeed', label: 'Call out speed every 10' },
  { key: 'announceGears', label: 'Announce gear changes' },
  { key: 'manualGearbox', label: 'Manual gearbox: X and Z shift up and down' },
  { key: 'traffic', label: 'Traffic: other vehicles on the map' },
  { key: 'wildlife', label: 'Deer on the road' },
  { key: 'tiredness', label: 'Tiredness and naps' },
  { key: 'weather', label: 'Weather: rain, storms and snow' },
  { key: 'docking', label: 'Back into the loading dock after a delivery' },
  { key: 'radioVoices', label: 'Radio voices: dispatcher and CB' },
  { key: 'radioOnStart', label: 'Truck radio on when a drive starts' },
  { key: 'menuMusic', label: 'Music in the menus' },
  { key: 'freeDriveDispatch', label: 'Dispatch offers in Free Drive' },
  { key: 'placesAlongRoad', label: 'Places along the road' },
  { key: 'turbo', label: 'Turbo Mode: no speed limit, no police' },
  { key: 'haptics', label: 'Controller vibration' },
  { key: 'captions', label: 'Captions: show what the game says on the driving screen' },
];

const WELCOME_KEYS = ['selfVoicing', 'speechMode', 'captions', 'assist', 'laneGuidanceTone', 'haptics', 'weather', 'traffic', 'wildlife', 'units'];

function buildSettings(only = null) {
  const box = $('settings-fields');
  box.replaceChildren();
  const welcome = !!only;
  $('settings-title').textContent = welcome ? 'Welcome' : 'Settings';
  if (welcome) {
    box.append(Object.assign(document.createElement('p'), {
      textContent: "Welcome to Accessible Truck Simulator! Let's set the game up the way that works best for you. You can change any of this later in Settings.",
    }));
  }
  document.querySelector('#settings .back').textContent = welcome ? 'Done: Start Playing' : 'Back to Main Menu';
  document.querySelector('#settings .back').onclick = () => { if (welcome) settings.setupDone = true; showMenu(); };
  SETTINGS.filter((s) => !only || only.includes(s.key)).forEach((s, n) => {
    const id = `set-${n}`;
    const field = document.createElement('div');
    field.className = s.choices || s.range ? 'field' : 'field check';
    const label = document.createElement('label');
    label.htmlFor = id;
    label.textContent = s.label;
    let control;
    if (s.folder) {
      // My music: pick a folder of songs (MP3, M4A, WAV, OGG or FLAC).
      control = document.createElement('button');
      const describe = () => {
        control.textContent = settings.musicFolder ? `Music folder: ${settings.musicFolder}. Choose another` : 'Choose Music Folder';
      };
      describe();
      control.setAttribute('aria-description', 'Pick a folder with your songs: MP3, M4A, WAV, OGG or FLAC. The truck radio plays them in order when Truck radio is My music.');
      control.onclick = async () => {
        const folder = await window.truckSim?.chooseMusicFolder?.();
        if (!folder) return;
        settings.musicFolder = folder;
        settings.radioSource = 'myMusic';
        const count = await loadMyMusic();
        describe();
        buildSettings();
        notice(count ? `${count} song${count === 1 ? '' : 's'} found. The truck radio plays them now.` : 'No songs found in that folder. Choose a folder with MP3, M4A, WAV, OGG or FLAC files.');
      };
      field.append(control);
      control.id = id;
      box.append(field);
      return;
    }
    if (s.choices) {
      control = document.createElement('select');
      for (const [value, text] of s.choices) control.append(new Option(text, value));
      control.value = settings[s.key];
      control.onchange = () => { settings[s.key] = control.value; changed(s.key); };
      field.append(label, control);
    } else if (s.range) {
      control = document.createElement('input');
      control.type = 'range';
      [control.min, control.max, control.step] = s.range;
      control.value = settings[s.key];
      const text = () => control.setAttribute('aria-valuetext', `${Math.round(Number(control.value) * 100)} percent`);
      text();
      control.oninput = () => { settings[s.key] = Number(control.value); text(); changed(s.key); };
      field.append(label, control);
    } else {
      control = document.createElement('input');
      control.type = 'checkbox';
      control.checked = !!settings[s.key];
      control.onchange = () => { settings[s.key] = control.checked; changed(s.key); };
      field.append(control, label);
    }
    control.id = id;
    box.append(field);
  });
  if (!welcome) voicePackSection(box);
}

/** My music: the songs in the chosen folder, for the truck radio. Returns how many. */
async function loadMyMusic() {
  music.source = settings.radioSource;
  if (settings.radioSource !== 'myMusic' || !settings.musicFolder || !window.truckSim?.useMusicFolder) {
    music.myFiles = [];
    return 0;
  }
  const names = await window.truckSim.useMusicFolder(settings.musicFolder);
  music.myFiles = names.map((n) => ({ name: n, url: `app://game/__mymusic/${encodeURIComponent(n)}` }));
  music.index = 0;
  return names.length;
}

/** Settings, Voice Pack: download, voice, speed, volume, hear it, delete. Like the iPhone's Voice Pack screen. */
function voicePackSection(box) {
  if (!voicePack.available) return;
  const h = Object.assign(document.createElement('h2'), { textContent: 'Voice Pack' });
  const about = Object.assign(document.createElement('p'), {
    textContent: 'A natural voice for everything the game says, made right on this computer by Kokoro, the same voices as the iPhone version, including Lewis from Dungeon Descent. Download it once (89 megabytes); it works without internet after that. It is used instead of the Windows voice, also while NVDA reads the menus.',
  });
  box.append(h, about);
  const status = Object.assign(document.createElement('p'), { role: 'status' });
  status.setAttribute('role', 'status');
  box.append(status);
  const button = (text, onclick, hint) => {
    const b = Object.assign(document.createElement('button'), { textContent: text });
    if (hint) b.setAttribute('aria-description', hint);
    b.onclick = onclick;
    box.append(b);
    return b;
  };
  if (!voicePack.installed) {
    button('Download the Voice Pack: 89 megabytes', async (e) => {
      e.target.disabled = true;
      status.textContent = 'Downloading the Voice Pack…';
      let last = -1;
      try {
        await voicePack.download((f) => {
          const pct = Math.floor(f * 10) * 10;
          if (pct !== last) { last = pct; status.textContent = `Downloading: ${pct} percent.`; }
        });
        settings.voicePackOn = true;
        applySpeechSettings();
        status.textContent = 'The Voice Pack is ready and turned on.';
        buildSettings();
      } catch (err) {
        status.textContent = "The download didn't work. Check your internet connection and try again.";
        e.target.disabled = false;
      }
    });
    return;
  }
  const field = (labelText, control) => {
    const f = document.createElement('div');
    f.className = control.type === 'checkbox' ? 'field check' : 'field';
    control.id = `vp-${box.childElementCount}`;
    const l = Object.assign(document.createElement('label'), { textContent: labelText, htmlFor: control.id });
    if (control.type === 'checkbox') f.append(control, l); else f.append(l, control);
    box.append(f);
  };
  const on = Object.assign(document.createElement('input'), { type: 'checkbox', checked: !!settings.voicePackOn });
  on.onchange = () => { settings.voicePackOn = on.checked; applySpeechSettings(); };
  field('Use the Voice Pack', on);
  const voice = document.createElement('select');
  for (const [id, name, aboutVoice] of VOICES) voice.append(new Option(`${name}: ${aboutVoice}`, id));
  voice.value = settings.voicePackVoice || 'bm_lewis';
  voice.onchange = () => { settings.voicePackVoice = voice.value; voicePack.speak(`Hi, I'm ${VOICES.find((v) => v[0] === voice.value)[1]}. Ready to roll.`, 'high'); };
  field('Voice', voice);
  const speed = document.createElement('select');
  for (const [v, name] of SPEEDS) speed.append(new Option(name, String(v)));
  speed.value = String(settings.voicePackSpeed || 1.0);
  speed.onchange = () => { settings.voicePackSpeed = Number(speed.value); };
  field('Voice speed', speed);
  const vol = Object.assign(document.createElement('input'), { type: 'range', min: 0, max: 1, step: 0.05, value: settings.voicePackVolume ?? 0.8 });
  const valueText = () => vol.setAttribute('aria-valuetext', `${Math.round(vol.value * 100)} percent`);
  valueText();
  vol.oninput = () => { settings.voicePackVolume = Number(vol.value); valueText(); };
  field('Voice volume: above half is boosted, so it can be heard over the engine', vol);
  button('Hear This Voice', () => voicePack.speak('Entering Millbrook. Speed limit 30. Moderate right curve ahead, slow to 45.', 'high'));
  button('Delete the Voice Pack', async () => {
    await voicePack.remove();
    settings.voicePackOn = false;
    applySpeechSettings();
    buildSettings();
    notice('The Voice Pack is deleted. You can download it again any time.');
  }, 'Frees 89 megabytes. The game goes back to the Windows voice.');
}

function changed(key) {
  if (key === 'radioSource') {
    loadMyMusic().then((count) => {
      if (settings.radioSource === 'myMusic' && !count) speech.speak(settings.musicFolder ? 'No songs in your music folder.' : 'Now choose your music folder.', 'high');
    });
  }
  if (key === 'language') { location.reload(); return; }
  if (key === 'speechMode' || key === 'voiceRate') applySpeechSettings();
  if (key === 'speechMode') speech.speak('Speech changed.', 'high');
  if (key === 'musicVolume') { music.volume = settings.musicVolume; music.applyVolume(); }
  if (key === 'menuMusic') menuMusic();
  call('settings', { settings: simSettings(settings) });
}

// MARK: Start

async function boot() {
  try {
    sim = await SimCore.load();
  } catch (err) {
    console.error(err);
    $('loading').querySelector('p').textContent = "The game couldn't start. Please reinstall it, or tell the developer.";
    return;
  }
  await audio.init().catch((err) => console.error('Audio failed to start', err));
  music.audio = audio;
  let table = null;
  const language = settings.language === 'auto' ? (navigator.language || 'en').slice(0, 2) : settings.language;
  if (language === 'tr') {
    try { table = await (await fetch(new URL('../sim/tr.json', import.meta.url))).json(); } catch { table = null; }
  }
  music.language = table ? language : 'en';
  await loadMyMusic();
  await voicePack.refresh().catch(() => false);
  applySpeechSettings();
  speech.lang = table ? 'tr-TR' : null;
  document.documentElement.lang = table ? language : 'en';
  const initReply = call('init', {
    career: settings.loadCareer() ?? undefined, settings: simSettings(settings), sounds: audio.soundNames,
    hour: new Date().getHours(), ...(table ? { language, table } : {}),
  });
  if (table) translatePage();
  // The first time: a welcome with the settings that matter most, like the iPhone's setup.
  if (!settings.setupDone && !settings.tutorialDone) { buildSettings(WELCOME_KEYS); show('settings'); menuMusic(); return; }
  showMenu();
  // A few seconds after starting: is there a new version?
  setTimeout(() => checkForUpdate(true), 4000);
}

/** In Turkish: the page's own buttons, labels and help, through the game's translation table. */
function translatePage() {
  const nodes = [];
  const walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  for (let n = walk.nextNode(); n; n = walk.nextNode()) {
    if (n.textContent.trim() && !n.parentElement.closest('.sr-only, #menu-status, #list-items')) nodes.push(n);
  }
  const attrs = [...document.querySelectorAll('[aria-label], [aria-description]')];
  const texts = [...nodes.map((n) => n.textContent.trim()), ...attrs.flatMap((el) => [el.getAttribute('aria-label') ?? '', el.getAttribute('aria-description') ?? ''])];
  const out = call('translate', { texts }).texts ?? texts;
  nodes.forEach((n, i) => { n.textContent = out[i]; });
  attrs.forEach((el, i) => {
    const [label, desc] = [out[nodes.length + i * 2], out[nodes.length + i * 2 + 1]];
    if (label) el.setAttribute('aria-label', label);
    if (desc) el.setAttribute('aria-description', desc);
  });
}

boot();
