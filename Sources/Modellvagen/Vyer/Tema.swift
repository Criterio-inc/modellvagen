import SwiftUI
import AppKit
import CoreText

/// Husets designsystem (Critero Design System v1.2): naturgrön, sand och
/// varm svart. Texttonerna klarar WCAG AA mot varje bakgrund i sitt eget tema.
enum Tema {

    // MARK: Färger, ljust / mörkt

    static let bg = dyn(0xF0EAD8, 0x0A0A09)
    static let bgDämpad = dyn(0xE8DFC8, 0x101010)
    static let yta = dyn(0xFAF6ED, 0x161614)
    static let ytaUpphöjd = dyn(0xF2EBE0, 0x1D1D1A)
    static let ytaÖver = dyn(0xFAF6ED, 0x252520)

    static let kant = dyn(rgba: (20, 18, 10, 0.10), (230, 224, 208, 0.08))
    static let kantSvag = dyn(rgba: (20, 18, 10, 0.06), (230, 224, 208, 0.04))
    static let kantStark = dyn(rgba: (20, 18, 10, 0.18), (230, 224, 208, 0.14))

    static let text = dyn(0x1A1A12, 0xE4DFC8)
    static let textDämpad = dyn(0x5A5848, 0x9C9A80)
    static let textSvag = dyn(0x6E6A55, 0x8F8C74)
    static let textPåPrimär = Color.white

    static let primär = dyn(0x3D6E50, 0x4A8A62)
    static let primärHover = dyn(0x2E5540, 0x5FA878)
    static let primärDämpad = dyn(rgba: (61, 110, 80, 0.10), (74, 138, 98, 0.14))
    static let primärRing = dyn(rgba: (61, 110, 80, 0.25), (74, 138, 98, 0.30))

    static let lyckat = dyn(0x4A7A35, 0x6AAA50)
    static let lyckatDämpad = dyn(rgba: (74, 122, 53, 0.10), (106, 170, 80, 0.12))
    static let varning = dyn(0xA07828, 0xD4A030)
    static let varningDämpad = dyn(rgba: (160, 120, 40, 0.10), (212, 160, 48, 0.12))
    static let fara = dyn(0x8A3828, 0xC05848)
    static let faraDämpad = dyn(rgba: (138, 56, 40, 0.10), (192, 88, 72, 0.12))
    static let info = dyn(0x3A6878, 0x5A9AAA)
    static let infoDämpad = dyn(rgba: (58, 104, 120, 0.10), (90, 154, 170, 0.12))

    // MARK: Avstånd och radier

    static let a1: CGFloat = 4
    static let a2: CGFloat = 8
    static let a3: CGFloat = 12
    static let a4: CGFloat = 16
    static let a5: CGFloat = 20
    static let a6: CGFloat = 24
    static let a8: CGFloat = 32

    static let radieSm: CGFloat = 4
    static let radieMd: CGFloat = 6
    static let radieLg: CGFloat = 8
    static let radieXl: CGFloat = 12

    // MARK: Typsnitt: Space Grotesk och JetBrains Mono (OFL)

    /// Sant när typsnitten gick att registrera. Utan appbunt, som när
    /// `swift run` används, faller appen tillbaka på systemets typsnitt.
    static let harTypsnitt: Bool = registreraTypsnitt()

    static func sans(_ storlek: CGFloat, _ vikt: Font.Weight = .regular) -> Font {
        harTypsnitt ? Font.custom("SpaceGrotesk-Regular", size: storlek).weight(vikt)
                    : Font.system(size: storlek, weight: vikt)
    }

    static func mono(_ storlek: CGFloat, _ vikt: Font.Weight = .regular) -> Font {
        harTypsnitt ? Font.custom("JetBrainsMono-Regular", size: storlek).weight(vikt)
                    : Font.system(size: storlek, weight: vikt, design: .monospaced)
    }

    static let xs = sans(11)
    static let sm = sans(13)
    static let bas = sans(14)
    static let md = sans(16)
    static let lg = sans(18)

    private static func registreraTypsnitt() -> Bool {
        guard let mapp = Bundle.main.resourceURL?.appending(path: "Typsnitt") else { return false }
        var alla = true
        for namn in ["SpaceGrotesk.ttf", "JetBrainsMono.ttf"] {
            let fil = mapp.appending(path: namn)
            guard FileManager.default.fileExists(atPath: fil.path) else { alla = false; continue }
            CTFontManagerRegisterFontsForURL(fil as CFURL, .process, nil)
        }
        return alla && NSFont(name: "SpaceGrotesk-Regular", size: 12) != nil
    }

    static func dyn(_ ljus: UInt32, _ mörk: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { utseende in
            let hex = utseende.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? mörk : ljus
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static func dyn(rgba ljus: (Double, Double, Double, Double), _ mörk: (Double, Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { utseende in
            let (r, g, b, a) = utseende.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? mörk : ljus
            return NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
        })
    }
}

// MARK: - Knappar

struct Knapp: ButtonStyle {
    enum Sort { case primär, sekundär, lätt, fara }
    enum Storlek { case liten, vanlig, stor }

    var sort: Sort = .sekundär
    var storlek: Storlek = .vanlig

    func makeBody(configuration: Configuration) -> some View {
        Kropp(sort: sort, storlek: storlek, etikett: configuration.label, tryckt: configuration.isPressed)
    }

    private struct Kropp<Etikett: View>: View {
        let sort: Sort
        let storlek: Storlek
        let etikett: Etikett
        let tryckt: Bool
        @Environment(\.isEnabled) private var på
        @State private var hovrar = false

        var body: some View {
            etikett
                .font(Tema.sans(storlek == .liten ? 12 : storlek == .stor ? 15 : 13, .medium))
                .lineLimit(1)
                .padding(.horizontal, storlek == .liten ? 10 : storlek == .stor ? 18 : 14)
                .frame(minHeight: storlek == .liten ? 26 : storlek == .stor ? 40 : 32)
                .foregroundStyle(textfärg)
                .background(bakgrund, in: .rect(cornerRadius: Tema.radieLg))
                .overlay(RoundedRectangle(cornerRadius: Tema.radieLg).strokeBorder(sort == .sekundär ? Tema.kantStark : .clear))
                .opacity(på ? (tryckt ? 0.85 : 1) : 0.4)
                .contentShape(.rect(cornerRadius: Tema.radieLg))
                .onHover { hovrar = $0 && på }
                .animation(.easeOut(duration: 0.15), value: hovrar)
        }

        private var textfärg: Color {
            switch sort {
            case .primär: Tema.textPåPrimär
            case .sekundär: Tema.text
            case .lätt: hovrar ? Tema.primär : Tema.textDämpad
            case .fara: hovrar ? .white : Tema.fara
            }
        }

        private var bakgrund: Color {
            switch sort {
            case .primär: hovrar ? Tema.primärHover : Tema.primär
            case .sekundär: hovrar ? Tema.ytaÖver : Tema.ytaUpphöjd
            case .lätt: hovrar ? Tema.primärDämpad : .clear
            case .fara: hovrar ? Tema.fara : Tema.faraDämpad
            }
        }
    }
}

extension ButtonStyle where Self == Knapp {
    static var primär: Knapp { .init(sort: .primär) }
    static func primär(_ s: Knapp.Storlek) -> Knapp { .init(sort: .primär, storlek: s) }
    static var sekundär: Knapp { .init(sort: .sekundär) }
    static func sekundär(_ s: Knapp.Storlek) -> Knapp { .init(sort: .sekundär, storlek: s) }
    static var lätt: Knapp { .init(sort: .lätt, storlek: .liten) }
    static var fara: Knapp { .init(sort: .fara, storlek: .liten) }
}

// MARK: - Små delar

/// En liten etikett i en kapsel: plats, läge, spärr.
struct Bricka: View {
    let text: String
    var ikon: String?
    var färg: Color = Tema.textDämpad
    var bakgrund: Color = Tema.ytaUpphöjd

    var body: some View {
        HStack(spacing: 4) {
            if let ikon { Image(systemName: ikon).font(.system(size: 9, weight: .semibold)) }
            Text(text).font(Tema.sans(11, .medium))
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .foregroundStyle(färg)
        .background(bakgrund, in: Capsule())
    }
}

/// Ett kort med ram, för inspektörens delar.
struct Kort<Innehåll: View>: View {
    @ViewBuilder var innehåll: Innehåll

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) { innehåll }
            .padding(Tema.a3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
            .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))
    }
}

/// Rubrik över en grupp, i versaler och dämpad.
struct Gruppnamn: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(Tema.sans(10.5, .semibold))
            .kerning(0.6)
            .foregroundStyle(Tema.textSvag)
    }
}

/// Ett val mellan ett fåtal lägen, som brickor i en rad.
struct Segmentval<Värde: Hashable>: View {
    @Binding var val: Värde
    let alternativ: [(värde: Värde, namn: String)]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(alternativ.enumerated()), id: \.offset) { _, a in
                let vald = a.värde == val
                Button { val = a.värde } label: {
                    Text(a.namn)
                        .font(Tema.sans(13, vald ? .semibold : .medium))
                        .foregroundStyle(vald ? Tema.text : Tema.textDämpad)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 26)
                        .background(vald ? Tema.yta : .clear, in: .rect(cornerRadius: Tema.radieMd))
                        .overlay(RoundedRectangle(cornerRadius: Tema.radieMd).strokeBorder(vald ? Tema.kant : .clear))
                        .contentShape(.rect(cornerRadius: Tema.radieMd))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(vald ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Tema.ytaUpphöjd, in: .rect(cornerRadius: Tema.radieLg))
        .overlay(RoundedRectangle(cornerRadius: Tema.radieLg).strokeBorder(Tema.kant))
        .fixedSize()
    }
}

extension View {
    func temaRot() -> some View {
        self.font(Tema.bas)
            .foregroundStyle(Tema.text)
            .tint(Tema.primär)
    }
}

// MARK: - Utseende

enum Utseende: String, CaseIterable, Identifiable {
    case system, ljust, mörkt

    var id: String { rawValue }

    var namn: String {
        switch self {
        case .system: "Följ datorn"
        case .ljust: "Ljust"
        case .mörkt: "Mörkt"
        }
    }

    static let nyckel = "modellvagen.utseende"

    static var valt: Utseende {
        UserDefaults.standard.string(forKey: nyckel).flatMap(Utseende.init(rawValue:)) ?? .system
    }

    @MainActor static func tillämpa(_ val: Utseende = valt) {
        switch val {
        case .system: NSApp?.appearance = nil
        case .ljust: NSApp?.appearance = NSAppearance(named: .aqua)
        case .mörkt: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
