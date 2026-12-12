import SimCore
import SwiftUI

/// 1.5: off-road trails for the four-wheeler.
struct TrailsView: View {
    @EnvironmentObject private var career: CareerStore
    let start: (Trail) -> Void

    private var onFourWheeler: Bool { TruckSpec.withID(career.state.selectedTruck).kind == .fourWheeler }

    var body: some View {
        List {
            if !onFourWheeler {
                Section {
                    SVText(career.state.owns(.fourWheeler)
                         ? "Trails are for the four-wheeler. Choose it in the Garage's Cars and Bikes tab, then come back."
                         : "Trails are for the four-wheeler. Buy one in the Garage's Cars and Bikes tab for \(Phrases.money(TruckSpec.fourWheeler.price)).")
                }
            }
            ForEach(Trail.all) { trail in
                Section {
                    SVText(trail.summary)
                    SVText("Target time \(Duel.clock(trail.targetTime)). Prize \(Phrases.money(trail.prize)), or half over the target time.")
                    if let best = career.state.trailBest[trail.id] {
                        SVText("Your best time: \(Duel.clock(best)).")
                    }
                    SVButton("Ride \(trail.name)") { start(trail) }
                        .font(.title2.bold())
                        .disabled(!onFourWheeler)
                } header: {
                    SVHeader(trail.name)
                }
            }
        }
        .navigationTitle("Trail Rides")
        .svScreen("Trail Rides")
    }
}
