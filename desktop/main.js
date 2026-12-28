// Electron main process: one window that runs the game from the src folder.
import { app, BrowserWindow, ipcMain, net, protocol, Menu, shell, dialog } from 'electron';
import fs from 'node:fs';
import { Worker } from 'node:worker_threads';
import { execFile } from 'node:child_process';
import updaterPkg from 'electron-updater';

const { autoUpdater } = updaterPkg;
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.join(here, 'src');
// The folder of the player's own songs, if they chose one.
let musicFolder = null;
const AUDIO = /\.(mp3|m4a|aac|wav|ogg|oga|opus|flac|webm)$/i;

// Sound starts without a click first (it's a game).
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

// The game is served from app://game/, a secure origin, so the audio worklet and modules load normally.
protocol.registerSchemesAsPrivileged([
  { scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } },
]);

// MARK: Updates (GitHub Releases of this repository)

function setUpUpdates() {
  autoUpdater.autoDownload = false;
  autoUpdater.autoInstallOnAppQuit = true;
  const send = (channel, value) => BrowserWindow.getAllWindows().forEach((w) => w.webContents.send(channel, value));
  autoUpdater.on('download-progress', (p) => send('update-progress', p.percent / 100));
  autoUpdater.on('update-downloaded', () => send('update-ready', true));
  autoUpdater.on('error', (err) => send('update-error', String(err?.message ?? err)));
  ipcMain.handle('update-check', async () => {
    const current = app.getVersion();
    // Only the installed game can update itself (not the zip, and not while developing).
    if (!app.isPackaged) return { current, available: false, notInstalled: true };
    try {
      const r = await autoUpdater.checkForUpdates();
      const version = r?.updateInfo?.version;
      return { current, version, available: !!version && r.isUpdateAvailable !== false && version !== current };
    } catch (err) {
      return { current, error: String(err?.message ?? err) };
    }
  });
  ipcMain.handle('update-download', async () => {
    try { await autoUpdater.downloadUpdate(); return { ok: true }; } catch (err) { return { error: String(err?.message ?? err) }; }
  });
  ipcMain.handle('update-install', () => { autoUpdater.quitAndInstall(false, true); });
}

// MARK: Screen readers

// Windows doesn't always tell Electron that a screen reader is on, so also look for NVDA, JAWS and Narrator
// every few seconds.
let screenReaderProcess = false;
const READERS = /^(nvda|jfw|narrator|zt|dolphin)\.exe/im;
function watchScreenReaders() {
  if (process.platform !== 'win32') return;
  const check = () => execFile('tasklist', ['/fo', 'csv', '/nh'], { windowsHide: true }, (err, out) => {
    if (!err) screenReaderProcess = String(out).split(/\r?\n/).some((line) => READERS.test(line.replace(/^"/, '')));
  });
  check();
  setInterval(check, 5000);
}

// MARK: Voice Pack

let voiceWorker = null;
let voiceNext = 1;
const voiceWaiting = new Map();
let voiceProgress = null;

function voicePack(message, onProgress) {
  if (!voiceWorker) {
    // Packaged, the worker and its modules sit outside the app archive (asarUnpack in package.json).
    const file = path.join(here, 'voicepack-worker.mjs').replace(`app.asar${path.sep}`, `app.asar.unpacked${path.sep}`);
    voiceWorker = new Worker(file, { workerData: { cacheDir: path.join(app.getPath('userData'), 'voicepack') } });
    voiceWorker.on('message', (m) => {
      if (m.type === 'progress') { voiceProgress?.(m.fraction); return; }
      const done = voiceWaiting.get(m.id);
      voiceWaiting.delete(m.id);
      done?.(m);
    });
    voiceWorker.on('error', (err) => {
      for (const done of voiceWaiting.values()) done({ error: String(err) });
      voiceWaiting.clear();
      voiceWorker = null;
    });
  }
  if (message.type === 'download') voiceProgress = onProgress;
  const id = voiceNext++;
  return new Promise((resolve) => {
    voiceWaiting.set(id, resolve);
    voiceWorker.postMessage({ ...message, id });
  });
}

function createWindow() {
  const win = new BrowserWindow({
    width: 1280,
    height: 800,
    minWidth: 800,
    minHeight: 600,
    title: 'Accessible Truck Simulator',
    backgroundColor: '#12161c',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(here, 'preload.cjs'),
      contextIsolation: true,
      sandbox: true,
    },
  });
  win.loadURL('app://game/index.html');
}

app.whenReady().then(() => {
  Menu.setApplicationMenu(null);
  protocol.handle('app', (request) => {
    const { pathname } = new URL(request.url);
    // The player's own songs (Settings, Truck radio): only audio files directly in the folder they chose.
    if (pathname.startsWith('/__mymusic/')) {
      const name = decodeURIComponent(pathname.slice('/__mymusic/'.length));
      if (!musicFolder || name.includes('/') || name.includes('\\') || !AUDIO.test(name)) return new Response('Not found', { status: 404 });
      return net.fetch(pathToFileURL(path.join(musicFolder, name)).toString());
    }
    const file = path.normalize(path.join(root, decodeURIComponent(pathname)));
    if (!file.startsWith(root)) return new Response('Not found', { status: 404 });
    return net.fetch(pathToFileURL(file).toString());
  });
  // True while Windows reports a screen reader (NVDA, JAWS, Narrator) is running.
  ipcMain.on('screen-reader-active', (e) => {
    e.returnValue = app.isAccessibilitySupportEnabled() || screenReaderProcess;
  });
  watchScreenReaders();
  setUpUpdates();
  ipcMain.on('quit', () => app.quit());
  ipcMain.on('open-email', (_e, url) => {
    if (typeof url === 'string' && url.startsWith('mailto:')) shell.openExternal(url);
  });
  ipcMain.on('app-version', (e) => { e.returnValue = app.getVersion(); });
  // The Voice Pack (Kokoro), in a worker thread.
  ipcMain.handle('voicepack', (e, message) => voicePack(message, (progress) => e.sender.send('voicepack-progress', progress)));
  // My music: choose a folder of songs, and list them.
  ipcMain.handle('choose-music-folder', async () => {
    const r = await dialog.showOpenDialog({ title: 'Choose a folder of songs for the truck radio', properties: ['openDirectory'] });
    return r.canceled ? null : r.filePaths[0];
  });
  ipcMain.handle('use-music-folder', (_e, folder) => {
    musicFolder = null;
    if (typeof folder !== 'string' || !folder) return [];
    try {
      const names = fs.readdirSync(folder).filter((n) => AUDIO.test(n)).sort((a, b) => a.localeCompare(b));
      musicFolder = folder;
      return names;
    } catch {
      return [];
    }
  });
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
