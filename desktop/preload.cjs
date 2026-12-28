// The small bridge between the game page and the app.
const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('truckSim', {
  screenReaderActive: () => ipcRenderer.sendSync('screen-reader-active'),
  quit: () => ipcRenderer.send('quit'),
  // Ideas open the player's email app (mailto links only).
  openEmail: (url) => ipcRenderer.send('open-email', url),
  version: () => ipcRenderer.sendSync('app-version'),
  chooseMusicFolder: () => ipcRenderer.invoke('choose-music-folder'),
  useMusicFolder: (folder) => ipcRenderer.invoke('use-music-folder', folder),
  // The Voice Pack: {type: status | download | speak | delete, ...}.
  voicePack: (message) => ipcRenderer.invoke('voicepack', message),
  onVoicePackProgress: (fn) => ipcRenderer.on('voicepack-progress', (_e, fraction) => fn(fraction)),
  // Updates: check, download (with progress), and restart to install.
  checkForUpdate: () => ipcRenderer.invoke('update-check'),
  downloadUpdate: () => ipcRenderer.invoke('update-download'),
  installUpdate: () => ipcRenderer.invoke('update-install'),
  onUpdateProgress: (fn) => ipcRenderer.on('update-progress', (_e, fraction) => fn(fraction)),
  onUpdateReady: (fn) => ipcRenderer.on('update-ready', () => fn()),
  onUpdateError: (fn) => ipcRenderer.on('update-error', (_e, message) => fn(message)),
});
