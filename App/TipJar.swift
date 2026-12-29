// The sidebar's block for tips. In the Mac App Store build, where a link to a page that takes
// money is not allowed, it sells in-app purchases through the App Store. The other build has the
// author's Buy Me a Coffee page instead, twice: its code for a phone, a button for this Mac.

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
#else
    import SwiftUI

    struct TipJar: View {
        /// The code can be closed, and stays closed; a small button over the link brings it back.
        @AppStorage("tipCodeHidden") private var hidden = false

        var body: some View {
            if let page = URL(string: "https://buymeacoffee.com/shibaev") {
                VStack(alignment: .trailing, spacing: 14) {
                    if hidden {
                        Button("Show the QR code", systemImage: "qrcode") { hidden = false }
                            .labelStyle(.iconOnly)
                            .buttonStyle(PanelButton(small: true))
                            .help("Show the QR code of the page for tips")
                    } else {
                        // The page's own code, as Buy Me a Coffee gives it out.
                        Image("BuyMeACoffee").resizable().scaledToFit()
                            .padding(8)
                            .background(.white, in: RoundedRectangle(cornerRadius: 10))
                            .frame(width: 132)
                            .accessibilityLabel("QR code of the author's Buy Me a Coffee page")
                            .overlay(alignment: .topTrailing) {
                                Button("Hide the QR code", systemImage: "xmark") { hidden = true }
                                    .labelStyle(.iconOnly)
                                    .font(.system(size: 9, weight: .bold))
                                    .frame(width: 20, height: 20)
                                    .background(Theme.raised, in: Circle())
                                    .buttonStyle(.plain)
                                    .modifier(Lifted())
                                    .offset(x: 9, y: -9)
                                    .help("Hide the QR code")
                            }
                            .frame(maxWidth: .infinity)
                    }
                    // Their button too, from img.buymeacoffee.com/button-api, in the app's colors
                    // and without its counter of supporters.
                    Link(destination: page) {
                        Image("BuyMeACoffeeButton").resizable().scaledToFit()
                    }
                    .buttonStyle(.plain)
                    .pointerStyle(.link)
                    .accessibilityLabel("Buy me a coffee")
                    .help("The driver is free. Opens the author's page for tips in the browser.")
                    // GitHub's own dark and its mark, in the shape of the button above: 736 by 200
                    // with corners of 40, at the sidebar's width.
                    if let repository = URL(string: "https://github.com/mr-shibaev/raikiri-mac-driver") {
                        Link(destination: repository) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(red: 0.141, green: 0.161, blue: 0.184))
                                .strokeBorder(.white.opacity(0.2))
                                .aspectRatio(736.0 / 200, contentMode: .fit)
                                .overlay {
                                    Label {
                                        Text("Star on GitHub")
                                    } icon: {
                                        Image("GitHubMark").resizable().frame(width: 20, height: 20)
                                    }
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                }
                        }
                        .buttonStyle(.plain)
                        .modifier(Lifted())
                        .padding(.top, -6)
                        .help("Opens the driver's page on GitHub in the browser: the star is at its top.")
                    }
                }
            }
        }
    }
#endif
