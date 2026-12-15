import UIKit
import SimCore

/// The language the game is played in: the one iOS picked for the app from the player's preferred languages, or
/// the one chosen for Truck Sim in the iPhone's Settings app (Settings, Apps, Truck Sim, Language).
enum GameLanguage {
    static var current: String {
        let picked = Bundle.main.preferredLocalizations.first ?? "en"
        let code = String(picked.prefix(2))
        return Translator.languages.contains(code) ? code : "en"
    }

    /// The name of the current language, in that language.
    static var name: String { current == "tr" ? "Türkçe" : "English" }

    /// Opens the game's page in the Settings app, where its language is chosen. iOS restarts the game in the new
    /// language.
    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
