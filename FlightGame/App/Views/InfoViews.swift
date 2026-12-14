import FlightCore
import SwiftUI

struct HowToFlyView: View {
    @EnvironmentObject private var settings: FlightSettings

    var body: some View {
        List {
            Section("Holding the phone") {
                Text("Hold the phone sideways, screen facing you, however is comfortable: in both hands, or flat on a table.")
                Text("Touch stick (the standard way): one finger on the left half of the screen flies the plane. Put it down anywhere there and slide. Slide up to raise the nose and climb, down to lower it and descend, left or right to bank and turn. On the runway, sliding left or right steers the nose wheel. Lift your finger and the controls go back to the middle. All the taps and swipes go on the right half.")
                Text("Tilt the phone (in Settings, Controls): hold the phone sideways in both hands, like a steering wheel. The way you hold it when a flight starts counts as level. Tip the top edge back toward you to climb, forward, away from you, to descend. Turn the phone like a steering wheel to bank: lower the right end to bank right. Two-finger tap makes the way you hold it now level.")
                Text("Want it like a real plane, where pushing forward points the nose down? Turn on Invert nose up and down in Settings.")
            }
            Section("Gestures") {
                ForEach(GestureMap.help, id: \.self) { h in
                    Text("\(h.gesture): \(h.action).")
                }
            }
            Section("Flying by ear") {
                Text("Engine: the propeller gets louder and higher with throttle. Wind: louder the faster you fly.")
                Text("Runway centerline: on the runway, a pulsing beep comes from the side you're drifting toward. Steer away from it. Silence means you're centered.")
                Text("Climb tone: rising beeps when you climb, faster the steeper. A low hum when you descend. Silence means level flight.")
                Text("Bank tone: a soft tone from the low wing. Level the wings and it goes quiet.")
                Text("Beacon: a short beep every second or two from the direction of the airport. High when it's ahead, low when it's behind. Turn until it's in the middle.")
                Text("Landing tones: once you're lined up with the runway, the beacon turns into faster beeps. They come from the side to steer toward. A higher pitch means you're too low, so climb a little. A lower pitch means you're too high, so descend.")
                Text("Height callouts near the airport: 1,000, 500, 200, 100, 50, 40, 30, 20, 10 feet. At about 20 feet, raise the nose a little and cut the throttle to land softly.")
                Text("Stall horn: a harsh beeping means you're too slow. Lower the nose and add power.")
            }
            Section("Landing") {
                Text("Slow down before the airport: throttle about 30 percent, flaps 1 below 85 knots, and about 65 knots on the approach. Easy assist holds landing speed for you.")
                Text("After touchdown: throttle idle, and hold one finger still on the screen to brake. Stop on the runway to finish.")
            }
            Section("Pilot career") {
                Text("Pilot Jobs are paid flights from the airport your plane is at. You're paid for landing at the destination, with a bonus for a soft landing.")
                Text("With passengers aboard, fly smoothly: steep turns, fast climbs and drops, stalls and hard landings make the ride rough. A comfortable flight earns tips, and a rough one costs you a refund.")
                Text("Paid flights raise your rank: Student Pilot, Private Pilot, Commercial Pilot, then Captain. Each rank unlocks better-paid flights.")
                Text("Every flight wears your plane, and hard landings and crashes wear it a lot. A worn engine makes less power. The Mechanic on the main menu repairs it.")
            }
            Section("Assists") {
                Text("Easy: the wings level themselves, the nose eases back to level when you let go, the plane won't pull into a stall, and the throttle holds landing speed on approach. Standard: the wings level themselves. Off: you fly it all.")
                Text("Autopilot: three-finger swipe up holds your height and heading. Move the controls firmly to take over.")
            }
        }
        .navigationTitle("How to Fly")
        .onAppear { settings.seenHowToFly = true }
    }
}

struct LogbookView: View {
    @EnvironmentObject private var settings: FlightSettings

    var body: some View {
        List {
            Section("Career") {
                Text("Rank: \(settings.career.rank.title).")
                Text("Paid flights: \(settings.career.flightsDone). Earned: \(Phrases.money(settings.career.totalEarned)).")
                Text("Money: \(Phrases.money(settings.career.money)).")
                if settings.career.bestComfort > 0 { Text("Best passenger comfort: \(settings.career.bestComfort) out of 100.") }
            }
            Section("Flying") {
                ForEach(settings.logbook.lines, id: \.self) { Text($0) }
            }
        }
        .navigationTitle("Logbook")
    }
}

struct SettingsView: View {
    @EnvironmentObject private var settings: FlightSettings

    var body: some View {
        Form {
            Section {
                Picker("Controls", selection: $settings.controlMode) {
                    ForEach(ControlMode.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Assist", selection: $settings.assist) {
                    ForEach(FlightAssist.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Invert nose up and down", isOn: $settings.invertPitch)
                Picker("Tilt sensitivity", selection: $settings.tiltRange) {
                    Text("High").tag(15.0)
                    Text("Medium").tag(22.0)
                    Text("Low").tag(32.0)
                }
            } header: {
                Text("Controls")
            } footer: {
                Text("Assist changes take effect on your next flight.")
            }
            Section("Sounds") {
                Toggle("Menu music", isOn: $settings.menuMusic)
                Toggle("Climb and descent tone", isOn: $settings.varioTone)
                Toggle("Bank tone", isOn: $settings.bankTone)
                Toggle("Recorded voices", isOn: $settings.recordedVoices)
                Toggle("With recorded voices off, speak through VoiceOver", isOn: $settings.useVoiceOver)
            }
        }
        .navigationTitle("Settings")
    }
}

struct CreditsView: View {
    var body: some View {
        List {
            Section("Sounds") {
                Text("Propeller engine: \"Airplane Prop Loop\" by AntumDeluge, made from airplane prop noise by jakobthiesen. Licensed under Creative Commons Attribution 3.0. From OpenGameArt.org.")
                Text("Runway rumble: \"Background Rumble Noise\" by gryc. Licensed under Creative Commons Attribution 3.0. From OpenGameArt.org.")
                Text("Wind: \"Short wind sound\" by remaxim, public domain (CC0). From OpenGameArt.org.")
                Text("Every other sound, the beeps, tones and warnings, is made live by the game.")
            }
            Section("Voices") {
                Text("The flight instructor, the cockpit callouts and the control tower speak with Piper, an open-source voice maker, using the voice Joe (CC0).")
            }
            Section("Music") {
                Text("\"Blue Sky\" by Pro Sensory, public domain (CC0). From OpenGameArt.org.")
                Text("\"Determined to Fly\" by OwlishMedia, from the animated short Cat's Sky, public domain (CC0). From OpenGameArt.org.")
            }
        }
        .navigationTitle("Credits")
    }
}

/// Ground School: what each part of the plane does, in plain words.
struct GroundSchoolView: View {
    @EnvironmentObject private var settings: FlightSettings

    var body: some View {
        List {
            Section("Parts of the plane") {
                ForEach(GroundSchool.parts(settings.controlMode.style), id: \.self) { topic in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(topic.title).font(.headline)
                        Text(topic.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section("Words pilots use") {
                ForEach(GroundSchool.ideas, id: \.self) { topic in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(topic.title).font(.headline)
                        Text(topic.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("Ground School")
    }
}
