# Accessible Truck Simulator for Windows

The Windows version runs **the same game code as the iPhone version**. SimCore (the simulation, career, jobs and
phrases) and the iPhone app's career store and spoken feedback are built as WebAssembly with SwiftWasm, and an
Electron app does the parts that differ: the window, menus, keyboard and controller, speech and sound.

## How it fits together

- `swift/` is the SimBridge package. It depends on `Packages/SimCore` and gets copies of
  `App/CareerStore.swift`, `App/Feedback/FeedbackCoordinator.swift` and the What's New changelog
  (`scripts/sync-from-app.py` copies them with small patches every build). `Shims.swift` stands in for the iPhone
  frameworks: instead of playing sound or speaking, they record commands for the desktop app.
  `DriveBridge.swift` is the iPhone's DrivingController without the touch screen. `Menus.swift` ports the
  Garage, Company, Trails, Duel Mode, races against Robo Rick and the other screens.
- `src/app/simcore.js` loads `src/sim/simcore.wasm` and calls it: one JSON request in, one JSON reply out.
- `src/app/drive.js` runs a drive: each frame it sends the keys and plays what the reply asks for.
- `src/app/audio.js` and `synth.js` play every recording and the synthesizer, like the iPhone's AudioSynth.

When the iPhone game changes, rebuild the WebAssembly and the Windows version has the change too.

## Building

```
# Once: Swift 6.0.3 and its WebAssembly SDK
swift sdk install https://github.com/swiftwasm/swift/releases/download/swift-wasm-6.0.3-RELEASE/swift-wasm-6.0.3-RELEASE-wasm32-unknown-wasi.artifactbundle.zip
cd desktop
scripts/build-wasm.sh      # builds src/sim/simcore.wasm
npm ci
npm start                  # copies the sounds and runs the game
npm test
npm run dist -- --win      # the installer
```

The "Windows version" GitHub workflow does all of this on every push and uploads the installer.

## Not on Windows

Online races (they use Apple's Game Center) and the Voice Pack (Kokoro runs on the iPhone's chip). Races
against Robo Rick, Duel Mode and everything else are here.
