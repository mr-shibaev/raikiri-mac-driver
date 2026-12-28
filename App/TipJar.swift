// Tips in the Mac App Store build, where a link to a page that takes money is not allowed:
// in-app purchases, sold by the App Store. The other build has the Buy Me a Coffee link instead.

#if APPSTORE
    import StoreKit
    import SwiftUI

    struct TipJar: View {
        /// What the App Store has under this app's tip identifiers, the cheapest first. Empty
        /// until it answers, and for good if it has none: the block then does not show.
        @State private var tips: [Product] = []
        @State private var thanked = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if !tips.isEmpty {
                    Text(thanked ? "Thank you!" : "The driver is free. If it is useful to you, tip the author:")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    ForEach(tips) { tip in
                        Button {
                            Task {
                                // A purchase that fails or is called off changes nothing here:
                                // the App Store says so in its own window.
                                if case .success(.verified(let paid))? = try? await tip.purchase() {
                                    await paid.finish()
                                    thanked = true
                                }
                            }
                        } label: {
                            HStack {
                                Text(tip.displayName).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(tip.displayPrice).monospacedDigit()
                            }
                        }
                        .buttonStyle(PanelButton())
                    }
                }
            }
            .task {
                // The identifiers are <the app's bundle ID>.tip.small, .medium and .large: the
                // products are made under these in App Store Connect, where their names and
                // prices are set.
                let app = Bundle.main.bundleIdentifier ?? ""
                let asked = ["small", "medium", "large"].map { "\(app).tip.\($0)" }
                tips = ((try? await Product.products(for: asked)) ?? []).sorted { $0.price < $1.price }
                // A purchase that went through outside the button above, such as one that waited
                // for an approval, has to be finished too, or the App Store keeps offering it.
                for await update in Transaction.updates {
                    if case .verified(let paid) = update {
                        await paid.finish()
                    }
                }
            }
        }
    }
#endif
