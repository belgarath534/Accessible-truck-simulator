import SimCore
import SwiftUI

/// The first time the game opens: pick the settings that suit you. Everything can be changed later in Settings,
/// and this screen can be run again from there.
struct SetupView: View {
    @EnvironmentObject private var settings: AppSettings
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SVText("Welcome to Accessible Truck Simulator! Let's set the game up the way that works best for you. You can change any of this later in Settings.")
                        .accessibilityFocused($titleFocused)
                }

                Section {
                    SVPicker("Speech", selection: $settings.speechOutput,
                             options: [(.gameVoice, "The game's own voice"), (.voiceOver, "Through VoiceOver")])
                    SVToggle("Self-voicing: play with VoiceOver off", isOn: $settings.selfVoicing,
                             hint: "The game reads its own menus when VoiceOver is off: swipe right and left to move, double tap to choose, two-finger swipe left to go back.")
                    SVToggle("Captions: show what the game says as text", isOn: $settings.captions)
                } header: {
                    SVHeader("Hearing and seeing")
                } footer: {
                    SVText("The game's own voice uses your VoiceOver voice and speed and can talk over other sounds. Through VoiceOver sends everything to VoiceOver as announcements. Captions are for deaf and hard-of-hearing players, or anyone who likes to read along.")
                }

                Section {
                    SVPicker("Steering", selection: $settings.steeringMode,
                             options: [(.tilt, "Tilt the phone like a steering wheel"), (.joystick, "One-finger joystick")])
                    SVPicker("Steering help", selection: $settings.assist,
                             options: [(.high, "High: easiest"), (.medium, "Medium"), (.low, "Low"), (.off, "Off: realistic, hardest")])
                    SVToggle("Driving buttons for Voice Control and Switch Control", isOn: $settings.drivingButtons)
                    SVToggle("Lane guidance beeps", isOn: $settings.laneGuidanceTone)
                    SVToggle("Vibration", isOn: $settings.haptics)
                } header: {
                    SVHeader("Driving")
                } footer: {
                    SVText("With steering help on, the truck eases back to the middle of your lane when you're not steering. Driving buttons put big buttons on screen for every action, for players who can't use multi-finger gestures. Lane guidance beeps play in the ear you're drifting toward.")
                }

                Section {
                    SVToggle("Weather: rain and storms", isOn: $settings.weather)
                    SVToggle("Traffic", isOn: $settings.traffic)
                    SVToggle("Deer on the road", isOn: $settings.wildlife)
                } header: {
                    SVHeader("The road")
                } footer: {
                    SVText("Weather makes some drives rainy: slippery roads, but deliveries pay extra. Traffic adds other vehicles you can hear around you. Deer sometimes step onto country roads, more at night: honk or slow down.")
                }

                Section {
                    SVPicker("Menus", selection: $settings.menuOrientation, options: MenuOrientation.allCases.map { ($0, $0.label) })
                    SVPicker("Units", selection: $settings.units, options: [(.imperial, "Miles"), (.metric, "Kilometers")])
                } header: {
                    SVHeader("Screen and units")
                } footer: {
                    SVText("Driving is always sideways. Menus can be upright, sideways, or follow how you hold the phone.")
                }

                Section {
                    SVButton("Done: Start Playing", hint: "Saves these settings. The main menu starts with the tutorial.", font: .title3.bold()) {
                        settings.setupDone = true
                    }
                }
            }
            .navigationTitle("Welcome")
            .svScreen("Welcome")
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true }
        }
    }
}
