import SimCore
import SwiftUI

/// 1.5.1: paint a vehicle you own and add a design.
struct PaintShopView: View {
    @EnvironmentObject private var career: CareerStore
    let truck: TruckSpec
    @State private var message: String?

    var body: some View {
        let job = career.state.paint(of: truck)
        List {
            Section {
                SVText("Bank: \(Phrases.money(career.money))")
                SVText("Your \(truck.name) is \(job.description).")
            } footer: {
                SVText("Paint is just for looks: it shows on the driving screen, and the garage tells you how your \(truck.kind.noun) looks. Going back to the factory paint, or taking a design off, is free.")
            }
            Section {
                ForEach(PaintColor.allCases, id: \.self) { color in
                    if job.color == color {
                        SVText("\(color.title): on your \(truck.kind.noun) now.").font(.headline)
                    } else {
                        SVButton(color.price == 0 ? color.title : "\(color.title), \(Phrases.money(color.price))",
                                 hint: career.money >= color.price ? "" : "You need \(Phrases.money(color.price - career.money)) more.") {
                            result(career.paint(truck, color: color), done: "Painted \(color.spoken ?? "in the factory paint").")
                        }
                    }
                }
            } header: {
                SVHeader("Colors")
            }
            Section {
                ForEach(PaintDesign.allCases, id: \.self) { design in
                    if job.design == design {
                        SVText("\(design.title): on your \(truck.kind.noun) now.").font(.headline)
                    } else {
                        SVButton(design.price == 0 ? design.title : "\(design.title), \(Phrases.money(design.price))",
                                 hint: design.detail + (career.money >= design.price ? "" : " You need \(Phrases.money(design.price - career.money)) more.")) {
                            result(career.paint(truck, design: design), done: design == .none ? "Design taken off." : "\(design.title) added.")
                        }
                    }
                }
            } header: {
                SVHeader("Designs")
            }
        }
        .navigationTitle("Paint Shop")
        .svScreen("Paint Shop")
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func result(_ r: CareerState.PurchaseResult, done: String) {
        switch r {
        case .bought:
            message = "\(done) Your \(truck.name) is now \(career.state.paint(of: truck).description). \(Phrases.money(career.money)) left in the bank."
        case .alreadyOwned:
            break
        case let .notEnoughMoney(short):
            message = "Not enough money. You need \(Phrases.money(short)) more."
        }
    }
}
