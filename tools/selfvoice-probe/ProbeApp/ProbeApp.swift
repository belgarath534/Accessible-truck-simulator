import SwiftUI

@main
struct ProbeApp: App {
    var body: some Scene { WindowGroup { Text("Probe") } }
}

/// A menu like the game's: a title, a section header, buttons, a switch, a stepper and a link.
struct ProbeMenu: View {
    @ObservedObject var model: ProbeModel

    var body: some View {
        NavigationStack {
            List {
                Section("Drive") {
                    Button("Job Board") { model.pressed.append("Job Board") }
                    Toggle("Turbo Mode", isOn: $model.turbo)
                    Stepper("Players: \(model.players)", value: $model.players, in: 2...4)
                    NavigationLink("Settings") { Text("Settings screen") }
                }
                Section("More") {
                    ForEach(0..<40) { i in Button("Item \(i)") { model.pressed.append("Item \(i)") } }
                }
            }
            .navigationTitle("Main Menu")
        }
    }
}

final class ProbeModel: ObservableObject {
    @Published var turbo = false
    @Published var players = 2
    @Published var pressed: [String] = []
}
