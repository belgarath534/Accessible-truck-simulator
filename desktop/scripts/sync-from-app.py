#!/usr/bin/env python3
"""Copies the iPhone app's game logic that the Windows version shares (career store, spoken feedback) into the
Swift bridge, with the few changes it needs to build without UIKit. Run by build-wasm.sh before every build, so the
Windows version always says and does what the iPhone version does."""
import pathlib, re

repo = pathlib.Path(__file__).resolve().parents[2]
out = repo / "desktop/swift/Sources/SimBridge/FromApp"
out.mkdir(parents=True, exist_ok=True)

def patch(src, dst, replacements):
    text = (repo / src).read_text()
    for old, new in replacements:
        if old not in text:
            raise SystemExit(f"{src}: expected text not found: {old[:70]!r}")
        text = text.replace(old, new)
    (out / dst).write_text("// Copied from " + src + " by desktop/scripts/sync-from-app.py. Don't edit here.\n" + text)

patch("App/CareerStore.swift", "CareerStore.swift", [
    ("""    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("career.json")
    }()""", ""),
    ("try? Data(contentsOf: url)", "Persist.career"),
    ("try? data.write(to: url, options: .atomic)", "Persist.saveCareer(data)"),
])

patch("App/Feedback/FeedbackCoordinator.swift", "FeedbackCoordinator.swift", [
    ("import UIKit\n", ""),
    ('"\\(trip) Engine off. \\(controls) Three-finger double tap starts the engine. Two-finger double tap reads the dashboard. Two-finger swipe down pauses."',
     '"\\(trip) Engine off. " + (controls.isEmpty ? "" : DesktopText.controls)'),
    ('"The engine is off. Three-finger double tap to start it."', '"The engine is off. Press N to start it."'),
])
# What's New: the Changelog data from WhatsNewView.swift (not the SwiftUI view).
whats = (repo / "App/Views/WhatsNewView.swift").read_text()
cut = whats.index("struct WhatsNewView")
changelog = whats[:cut].replace("import SwiftUI\n", "import Foundation\nimport SimCore\n")
changelog = changelog.replace('Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? versions[0].number', 'versions[0].number')
(out / "Changelog.swift").write_text("// Copied from App/Views/WhatsNewView.swift by desktop/scripts/sync-from-app.py. Don't edit here.\n" + changelog)
print("synced", out)
