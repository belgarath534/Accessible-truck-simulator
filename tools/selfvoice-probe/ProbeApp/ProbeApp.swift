import SwiftUI

@main
struct ProbeApp: App {
    var body: some Scene { WindowGroup { Text("Probe") } }
}

enum ProbePage: Hashable { case settings }

/// A menu like the game's, self-voiced the way the game is: a button, a switch, a picker, a link and an alert.
struct ProbeMenu: View {
    @ObservedObject var model: ProbeModel

    var body: some View {
        NavigationStack(path: $model.path) {
            List {
                Section {
                    Text("Bank: $1,250").svText("Bank balance: $1,250")
                    Button("Job Board") { model.pressed.append("Job Board") }
                        .svButton("Job Board", hint: "Pick a delivery.") { model.pressed.append("Job Board") }
                    Toggle("Turbo Mode", isOn: $model.turbo)
                        .svToggle("Turbo Mode", isOn: $model.turbo)
                    Picker("Speed units", selection: $model.units) {
                        Text("Miles per hour").tag(0)
                        Text("Kilometers per hour").tag(1)
                    }
                    .svPicker("Speed units", selection: $model.units, options: [(0, "Miles per hour"), (1, "Kilometers per hour")])
                    NavigationLink("Settings", value: ProbePage.settings)
                        .svLink("Settings") { model.path.append(.settings) }
                    Button("Ask") { model.asking = true }
                        .svButton("Ask") { model.asking = true }
                }
                Section {
                    ForEach(0..<40) { i in
                        Button("Item \(i)") { model.pressed.append("Item \(i)") }
                            .svButton("Item \(i)") { model.pressed.append("Item \(i)") }
                    }
                }
            }
            .navigationTitle("Main Menu")
            .svScreen("Main menu")
            .navigationDestination(for: ProbePage.self) { _ in
                List { Text("Settings screen").svText("Settings screen") }.svScreen("Settings")
            }
            .alert("Start a new drive?", isPresented: $model.asking) {
                Button("Start New Drive", role: .destructive) { model.pressed.append("New") }
                Button("Keep", role: .cancel) {}
            } message: { Text("Your saved drive will be lost.") }
        }
    }
}

final class ProbeModel: ObservableObject {
    @Published var turbo = false
    @Published var units = 0
    @Published var path: [ProbePage] = []
    @Published var asking = false
    @Published var pressed: [String] = []
}
