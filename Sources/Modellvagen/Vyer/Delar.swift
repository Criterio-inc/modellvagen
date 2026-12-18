import SwiftUI
import VagKarna

/// Fem prickar för ett betyg 1–5. Ett klick på det valda betyget tar bort det.
struct Betygsprickar: View {
    let namn: String
    let värde: Int?
    let sätt: (Int?) -> Void

    var body: some View {
        HStack(spacing: Tema.a2) {
            Text(namn)
                .font(Tema.sm)
                .foregroundStyle(Tema.textDämpad)
                .frame(width: 96, alignment: .leading)
            HStack(spacing: 5) {
                ForEach(1...5, id: \.self) { n in
                    let på = (värde ?? 0) >= n
                    Button { sätt(värde == n ? nil : n) } label: {
                        Circle()
                            .fill(på ? Tema.primär : Tema.ytaUpphöjd)
                            .overlay(Circle().strokeBorder(på ? .clear : Tema.kantStark))
                            .frame(width: 16, height: 16)
                            .contentShape(Circle().inset(by: -3))
                    }
                    .buttonStyle(.plain)
                    .help("\(n) av 5")
                }
            }
            Text(värde.map { "\($0)" } ?? "–")
                .font(Tema.mono(12))
                .foregroundStyle(Tema.textSvag)
                .frame(width: 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(namn)
        .accessibilityValue(värde.map { "\($0) av 5" } ?? "Inget betyg")
        .accessibilityAdjustableAction { riktning in
            switch riktning {
            case .increment: sätt(min(5, (värde ?? 0) + 1))
            case .decrement: sätt((värde ?? 1) > 1 ? (värde ?? 1) - 1 : nil)
            @unknown default: break
            }
        }
    }
}

/// Hela bedömningen av ett svar: tre betyg, påhittat och en anteckning.
struct Bedömningsform: View {
    let körning: Körning
    @Environment(Arkiv.self) private var arkiv
    @State private var anteckning = ""

    var body: some View {
        let b = körning.bedömning
        VStack(alignment: .leading, spacing: Tema.a2) {
            Betygsprickar(namn: "Träffsäkerhet", värde: b.träffsäkerhet) { v in arkiv.bedöm(körning.id) { $0.träffsäkerhet = v } }
            Betygsprickar(namn: "Språk", värde: b.språk) { v in arkiv.bedöm(körning.id) { $0.språk = v } }
            Betygsprickar(namn: "Struktur", värde: b.struktur) { v in arkiv.bedöm(körning.id) { $0.struktur = v } }
            // Valet har fast bredd. I den smala inspektören hamnar etiketten ovanför, annars
            // trycker raden ut hela panelen över rutnätet.
            let påhittat = Segmentval(val: Binding(get: { b.påhittat }, set: { v in arkiv.bedöm(körning.id) { $0.påhittat = v } }),
                                      alternativ: [(Påhittat?.none, "Ej bedömt")] + Påhittat.allCases.map { (Optional($0), $0.namn) })
            let etikett = Text("Påhittat").font(Tema.sm).foregroundStyle(Tema.textDämpad)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tema.a2) {
                    etikett.frame(width: 96, alignment: .leading)
                    påhittat
                }
                VStack(alignment: .leading, spacing: Tema.a1) {
                    etikett
                    påhittat
                }
            }
            TextField("Egen anteckning", text: $anteckning, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .font(Tema.sm)
                .padding(Tema.a2)
                .background(Tema.bg, in: .rect(cornerRadius: Tema.radieMd))
                .overlay(RoundedRectangle(cornerRadius: Tema.radieMd).strokeBorder(Tema.kant))
                .onSubmit { sparaAnteckning() }
                .onChange(of: anteckning) { sparaAnteckning() }
        }
        .onAppear { anteckning = b.anteckning }
        .onChange(of: körning.id) { anteckning = körning.bedömning.anteckning }
    }

    private func sparaAnteckning() {
        guard anteckning != körning.bedömning.anteckning else { return }
        let text = anteckning
        arkiv.bedöm(körning.id) { $0.anteckning = text }
    }
}

/// Ett mätvärde med etikett, i inspektören och i prestandafliken.
struct Mätchip: View {
    let etikett: String
    let värde: String
    var hjälp: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(etikett).font(Tema.xs).foregroundStyle(Tema.textSvag)
            Text(värde).font(Tema.mono(13, .medium)).foregroundStyle(Tema.text)
        }
        .padding(.horizontal, Tema.a2)
        .padding(.vertical, 6)
        .frame(minWidth: 82, alignment: .leading)
        .background(Tema.ytaUpphöjd, in: .rect(cornerRadius: Tema.radieMd))
        .help(hjälp ?? "")
    }
}

/// Var modellen behandlar dokumenten.
struct Platsbricka: View {
    let plats: Plats

    var body: some View {
        switch plats {
        case .datorn: Bricka(text: "Datorn", ikon: "desktopcomputer", färg: Tema.lyckat, bakgrund: Tema.lyckatDämpad)
        case .eu: Bricka(text: "EU", ikon: "cloud", färg: Tema.info, bakgrund: Tema.infoDämpad)
        case .usa: Bricka(text: "USA", ikon: "cloud", färg: Tema.varning, bakgrund: Tema.varningDämpad)
        case .globalt: Bricka(text: "Varierar", ikon: "cloud", färg: Tema.varning, bakgrund: Tema.varningDämpad)
        }
    }
}

extension Körningsläge {
    var namn: String {
        switch self {
        case .väntar: "Väntar"
        case .pågår: "Pågår"
        case .klar: "Klar"
        case .fel: "Fel"
        case .spärrad: "Spärrad"
        case .avböjd: "Avböjd"
        case .avbruten: "Avbruten"
        }
    }

    var ikon: String {
        switch self {
        case .väntar: "clock"
        case .pågår: "ellipsis"
        case .klar: "checkmark"
        case .fel: "exclamationmark.triangle"
        case .spärrad: "lock.fill"
        case .avböjd: "hand.raised"
        case .avbruten: "stop.circle"
        }
    }

    var färg: Color {
        switch self {
        case .klar: Tema.lyckat
        case .fel, .avböjd: Tema.fara
        case .spärrad: Tema.varning
        default: Tema.textSvag
        }
    }
}

enum Tal {
    static func fart(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) tok/s" } ?? "–" }
    static func sek(_ v: Double?) -> String { v.map(Format.sekunder) ?? "–" }
    static func gb(_ v: Double?) -> String { v.map(Format.gb) ?? "–" }
    static func usd(_ v: Double?) -> String { v.map(Format.usd) ?? "–" }
    static func heltal(_ v: Int?) -> String { v.map(Format.heltal) ?? "–" }
    static func procent(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) %" } ?? "–" }

    static func tecken(_ n: Int) -> String {
        n >= 10_000 ? "\(Format.heltal(n / 1000))k tecken" : "\(Format.heltal(n)) tecken"
    }
}

/// En tom vy med en mening och ibland en knapp.
struct Tomt: View {
    let ikon: String
    let rubrik: String
    let text: String

    var body: some View {
        VStack(spacing: Tema.a2) {
            Image(systemName: ikon)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Tema.textSvag)
            Text(rubrik).font(Tema.md.weight(.semibold))
            Text(text)
                .font(Tema.sm)
                .foregroundStyle(Tema.textDämpad)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .padding(Tema.a8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Visar ett svar skrivet i markdown: rubriker, punktlistor, numrerade
/// listor och fetstil. Tabeller och kod visas som de står.
struct Markdowntext: View {
    let text: String
    var storlek: CGFloat = 13

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(Self.block(text).enumerated()), id: \.offset) { _, b in
                switch b {
                case .rubrik(let nivå, let t):
                    Text(Self.inline(t))
                        .font(Tema.sans(nivå <= 2 ? storlek + 3 : storlek + 1, .semibold))
                        .padding(.top, 4)
                case .punkt(let indrag, let märke, let t):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(märke).font(Tema.sans(storlek)).foregroundStyle(Tema.textSvag)
                            .frame(minWidth: 12, alignment: .trailing)
                        Text(Self.inline(t)).font(Tema.sans(storlek))
                    }
                    .padding(.leading, CGFloat(indrag) * 14)
                case .stycke(let t):
                    Text(Self.inline(t)).font(Tema.sans(storlek))
                case .linje:
                    Divider().padding(.vertical, 2)
                case .tom:
                    Color.clear.frame(height: 2)
                }
            }
        }
        .lineSpacing(2)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum Block {
        case rubrik(Int, String)
        case punkt(Int, String, String)
        case stycke(String)
        case linje
        case tom
    }

    static func block(_ text: String) -> [Block] {
        var ut: [Block] = []
        for rad in text.components(separatedBy: "\n") {
            let indrag = rad.prefix { $0 == " " || $0 == "\t" }.count / 2
            let t = rad.trimmingCharacters(in: .whitespaces)
            if t.isEmpty {
                if case .tom = ut.last {} else if !ut.isEmpty { ut.append(.tom) }
            } else if t.hasPrefix("#") {
                let nivå = t.prefix { $0 == "#" }.count
                ut.append(.rubrik(nivå, String(t.dropFirst(nivå)).trimmingCharacters(in: .whitespaces)))
            } else if t == "---" || t == "***" || t == "___" {
                ut.append(.linje)
            } else if let första = t.first, "*-+•".contains(första), t.dropFirst().first == " " {
                ut.append(.punkt(indrag, "•", String(t.dropFirst(2))))
            } else if let punkt = t.firstIndex(where: { $0 == "." || $0 == ")" }), t[..<punkt].allSatisfy(\.isNumber),
                      !t[..<punkt].isEmpty, t[t.index(after: punkt)...].first == " " {
                ut.append(.punkt(indrag, String(t[...punkt]), String(t[t.index(punkt, offsetBy: 2)...])))
            } else {
                ut.append(.stycke(t))
            }
        }
        return ut
    }

    static func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
