import SwiftUI
import VagKarna

/// Samtalet med vågen, under alla flikar. Modellen som svarar ser mätvärden,
/// betyg och svaren på dokument som inte är känsliga, aldrig något annat.
struct SamtalVy: View {
    @Environment(Arkiv.self) private var arkiv
    @State private var fråga = ""
    @State private var öppen = false
    @FocusState private var fokus: Bool

    private static let förslag = [
        "Vilken modell passar bäst för känsliga dokument?",
        "Vilken är snabbast, och vad förlorar jag på den?",
        "Vad skiljer de bästa svaren från de sämsta?",
        "Räcker underlaget för en slutsats?",
    ]

    var body: some View {
        VStack(spacing: 0) {
            if öppen { samtalet.transition(.move(edge: .bottom).combined(with: .opacity)) }
            Divider()
            inmatning
                .padding(.horizontal, Tema.a4)
                .padding(.vertical, Tema.a2)
        }
        .background(Tema.yta)
        .animation(.easeOut(duration: 0.2), value: öppen)
        .onChange(of: arkiv.valtID) { if arkiv.valt?.samtal.isEmpty ?? true { öppen = false } }
    }

    private var inmatning: some View {
        HStack(spacing: Tema.a3) {
            Button { öppen.toggle() } label: {
                Image(systemName: öppen ? "chevron.down" : "bubble.left.and.text.bubble.right")
                    .frame(width: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tema.textDämpad)
            .help(öppen ? "Fäll ihop samtalet" : "Visa samtalet")

            TextField("Fråga vågen om resultaten …", text: $fråga)
                .textFieldStyle(.plain)
                .focused($fokus)
                .onSubmit(skicka)
                .disabled(arkiv.samtalSvarar)

            Bricka(text: "Ser inga känsliga svar", ikon: "lock.fill", färg: Tema.lyckat, bakgrund: Tema.lyckatDämpad)
                .help("Samtalet får mätvärden, dina betyg och svaren på dokument som inte är märkta känsliga. Känsliga dokument visas bara som siffror, utan namn och text.")

            modellval

            if arkiv.samtalSvarar {
                Button("Stoppa") { arkiv.avbrytSamtal() }.buttonStyle(.sekundär(.liten))
            } else {
                Button(action: skicka) { Image(systemName: "arrow.up") }
                    .buttonStyle(.primär(.liten))
                    .disabled(fråga.trimmingCharacters(in: .whitespaces).isEmpty || arkiv.samtalsmodell == nil)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private var modellval: some View {
        Menu {
            if let p = arkiv.valt {
                ForEach(p.modeller) { m in
                    Button { arkiv.inställningar.samtalsmodell = m } label: {
                        if m == arkiv.samtalsmodell { Label(m.namn, systemImage: "checkmark") } else { Text(m.namn) }
                    }
                }
            }
        } label: {
            Text(arkiv.samtalsmodell.map { "Svarar: \($0.namn)" } ?? "Välj modell")
                .font(Tema.xs)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Modellen som svarar i samtalet. Den kan vara en annan än de du jämför.")
    }

    private var samtalet: some View {
        let rader = arkiv.valt?.samtal ?? []
        return VStack(spacing: 0) {
            Divider()
            HStack {
                Gruppnamn(text: "Samtal om provet")
                Spacer()
                if !rader.isEmpty {
                    Button("Rensa") { arkiv.rensaSamtal() }.buttonStyle(.lätt).disabled(arkiv.samtalSvarar)
                }
            }
            .padding(.horizontal, Tema.a4)
            .padding(.top, Tema.a2)
            ScrollViewReader { läsare in
                ScrollView {
                    VStack(alignment: .leading, spacing: Tema.a3) {
                        if rader.isEmpty && !arkiv.samtalSvarar {
                            Text("Fråga om resultaten, så resonerar vågen utifrån mätvärdena och dina betyg.")
                                .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                            FlödesRad(förslag: Self.förslag) { f in fråga = f; skicka() }
                        }
                        ForEach(rader) { r in Pratbubbla(rad: r) }
                        if arkiv.samtalSvarar {
                            Pratbubbla(rad: Samtalsrad(roll: .vågen, text: arkiv.samtalText.isEmpty ? "…" : arkiv.samtalText,
                                                       modell: arkiv.samtalsmodell))
                        }
                        Color.clear.frame(height: 1).id("slut")
                    }
                    .padding(Tema.a4)
                }
                .onChange(of: rader.count) { läsare.scrollTo("slut", anchor: .bottom) }
                .onChange(of: arkiv.samtalText) { läsare.scrollTo("slut", anchor: .bottom) }
                .onAppear { läsare.scrollTo("slut", anchor: .bottom) }
            }
        }
        .frame(height: 280)
        .background(Tema.bg)
    }

    private func skicka() {
        let text = fråga.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        öppen = true
        fråga = ""
        arkiv.fråga(text)
    }
}

private struct Pratbubbla: View {
    let rad: Samtalsrad

    var body: some View {
        let du = rad.roll == .du
        HStack {
            if du { Spacer(minLength: 120) }
            VStack(alignment: .leading, spacing: 4) {
                if !du, let m = rad.modell {
                    Text(m.namn).font(Tema.xs).foregroundStyle(Tema.textSvag)
                }
                Markdowntext(text: rad.text)
            }
            .padding(.horizontal, Tema.a3)
            .padding(.vertical, Tema.a2)
            .background(du ? Tema.primärDämpad : Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
            .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(du ? .clear : Tema.kant))
            if !du { Spacer(minLength: 120) }
        }
    }
}

/// Förslag på frågor, som knappar som bryts över flera rader.
private struct FlödesRad: View {
    let förslag: [String]
    let välj: (String) -> Void

    var body: some View {
        FlödesLayout(mellanrum: Tema.a2) {
            ForEach(förslag, id: \.self) { f in
                Button(f) { välj(f) }.buttonStyle(.sekundär(.liten))
            }
        }
    }
}

private struct FlödesLayout: Layout {
    var mellanrum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredd = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rad: CGFloat = 0, störst: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > bredd { x = 0; y += rad + mellanrum; rad = 0 }
            x += s.width + mellanrum
            rad = max(rad, s.height)
            störst = max(störst, x - mellanrum)
        }
        return CGSize(width: min(störst, bredd), height: y + rad)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rad: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rad + mellanrum; rad = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += s.width + mellanrum
            rad = max(rad, s.height)
        }
    }
}
