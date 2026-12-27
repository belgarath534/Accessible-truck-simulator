// Electron main process: one window that runs the game from the src folder.
import { app, BrowserWindow, ipcMain, net, protocol, Menu, shell, dialog } from 'electron';
import fs from 'node:fs';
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
    e.returnValue = app.isAccessibilitySupportEnabled();
  });
  ipcMain.on('quit', () => app.quit());
  ipcMain.on('open-email', (_e, url) => {
    if (typeof url === 'string' && url.startsWith('mailto:')) shell.openExternal(url);
  });
  ipcMain.on('app-version', (e) => { e.returnValue = app.getVersion(); });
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
