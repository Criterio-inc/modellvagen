import Foundation

/// Underlaget som samtalsmodellen får om ett prov.
///
/// Det innehåller mätvärden, dina betyg och svaren på dokument som inte är
/// känsliga. För ett känsligt dokument följer bara mätvärden och betyg med:
/// varken namnet, texten, svaren eller dina anteckningar. Det gäller oavsett
/// vilken modell du pratar med.
public enum Samtalsunderlag {
    public static let system = """
    Du är Modellvågen, ett verktyg som hjälper användaren att jämföra AI-modeller på egna dokument. \
    Under finns resultaten från användarens prov: mätvärden, användarens egna betyg och svaren på de \
    dokument som inte är känsliga. Svar på känsliga dokument är medvetet borttagna, och du ska inte \
    gissa vad de innehöll. Svara på svenska, kort och sakligt. Utgå från siffrorna, säg när underlaget \
    är för tunt för en slutsats och hitta aldrig på mätvärden.
    """

    public static func underlag(_ prov: Prov, ollamaAdress: URL, maxTecken: Int = 150_000) -> String {
        var känsligNummer: [UUID: Int] = [:]
        for d in prov.dokument where d.känsligt { känsligNummer[d.id] = känsligNummer.count + 1 }

        func dokumentnamn(_ d: Dokument) -> String {
            if let n = känsligNummer[d.id] { return "Känsligt dokument \(n)" }
            return "«\(d.namn)»"
        }

        // Svaren som får följa med, och hur mycket av dem som ryms.
        let öppnaSvar = prov.körningar.filter { k in
            k.läge == .klar && prov.dokument(k.dokumentID).map { !$0.känsligt } == true
        }
        let summa = öppnaSvar.reduce(0) { $0 + $1.svar.count }
        let andel = summa > maxTecken ? Double(maxTecken) / Double(summa) : 1

        var t = "# Prov: \(prov.namn)\n\n## Frågor till modellerna\nVarje modell fick varje fråga om varje dokument, i ett eget anrop.\n"
        for (i, f) in prov.frågor.enumerated() { t += "\(i + 1). \(f.text)\n" }
        t += "\n## Dokument\n"
        for d in prov.dokument {
            t += "- \(dokumentnamn(d)), \(d.tecken) tecken\(d.känsligt ? ", känsligt: bara modeller på datorn fick läsa det" : "")\n"
        }
        t += "\n## Modeller\n"
        for m in prov.modeller {
            t += "- \(m.namn) (\(m.leverantör.kortnamn), behandlas: \(m.plats(ollamaAdress: ollamaAdress).namn))\n"
        }

        t += "\n## Körningar\n"
        for m in prov.modeller {
            for d in prov.dokument {
                for (nr, fråga) in prov.frågor.enumerated() {
                    guard let k = prov.körning(dokument: d.id, modell: m, fråga: fråga.id) else { continue }
                    t += "\n### \(m.namn) på \(dokumentnamn(d))" + (prov.frågor.count > 1 ? ", fråga \(nr + 1)" : "") + "\n"
                    t += "Läge: \(lägesnamn(k.läge))\n"
                    if let mät = k.mätning { t += mätrad(mät) + "\n" }
                    if let a = k.anmärkning, !d.känsligt { t += "Anmärkning: \(a)\n" }
                    if let f = k.fel { t += "Fel: \(f)\n" }
                    let b = k.bedömning
                    if b.ärBedömd {
                        var delar: [String] = []
                        if let x = b.träffsäkerhet { delar.append("träffsäkerhet \(x)/5") }
                        if let x = b.språk { delar.append("språk \(x)/5") }
                        if let x = b.struktur { delar.append("struktur \(x)/5") }
                        if let x = b.påhittat { delar.append("påhittade uppgifter: \(x.namn.lowercased())") }
                        t += "Användarens betyg: \(delar.joined(separator: ", "))\n"
                    }
                    guard !d.känsligt else { continue }
                    if !b.anteckning.isEmpty { t += "Användarens anteckning: \(b.anteckning)\n" }
                    if k.läge == .klar, !k.svar.isEmpty {
                        let gräns = Int(Double(k.svar.count) * andel)
                        let svar = gräns < k.svar.count ? String(k.svar.prefix(gräns)) + "\n[svaret är förkortat här]" : k.svar
                        t += "Svar:\n<svar>\n\(svar)\n</svar>\n"
                    }
                }
            }
        }

        let vägning = Vågen.väg(prov, ollamaAdress: ollamaAdress)
        t += "\n## Vågen\nVikter 0–100: "
        t += Egenskap.allCases.map { "\($0.namn.lowercased()) \(Int(prov.vikter.vikt(för: $0)))" }.joined(separator: ", ")
        if prov.vikter.känsligtUppdrag { t += ". Uppdraget gäller känsliga dokument, så bara modeller på datorn räknas" }
        t += ".\n"
        for v in vägning {
            if let u = v.utesluten {
                t += "- \(v.modell.namn): räknas inte (\(u))\n"
            } else if let total = v.total {
                let delar = Egenskap.allCases.compactMap { e in v.delar[e].map { "\(e.namn.lowercased()) \(Int($0.rounded()))" } }
                t += "- \(v.modell.namn): \(Int(total.rounded())) av 100 (\(delar.joined(separator: ", ")))\n"
            }
        }
        return t
    }

    static func lägesnamn(_ l: Körningsläge) -> String {
        switch l {
        case .väntar: "inte körd"
        case .pågår: "pågår"
        case .klar: "klar"
        case .fel: "fel"
        case .spärrad: "spärrad, dokumentet är känsligt"
        case .avböjd: "modellen avböjde"
        case .avbruten: "avbruten"
        }
    }

    static func mätrad(_ m: Mätning) -> String {
        var d = ["tid \(Format.sekunder(m.totalSek))"]
        if let f = m.förstaOrdSek { d.append("första ordet efter \(Format.sekunder(f))") }
        if let l = m.laddningSek, l > 0.5 { d.append("inläsning av modellen \(Format.sekunder(l))") }
        if let i = m.tokensIn { d.append("tokens in \(i)") }
        if let u = m.tokensUt { d.append("tokens ut \(u)") }
        if m.uppskattat { d.append("tokens delvis uppskattade") }
        if let s = m.tokensPerSek { d.append("\(Int(s.rounded())) tokens/s") }
        if let g = m.minneGB { d.append("minne \(Format.gb(g))") }
        if let c = m.kostnadUSD { d.append("kostnad \(Format.usd(c))") }
        return "Mätt: " + d.joined(separator: ", ")
    }
}

/// Svenska tal i text: decimalkomma och mellanslag före enheten.
public enum Format {
    public static func sekunder(_ s: Double) -> String {
        if s < 10 { return String(format: "%.1f s", s).replacingOccurrences(of: ".", with: ",") }
        if s < 120 { return "\(Int(s.rounded())) s" }
        let min = Int(s) / 60, sek = Int(s) % 60
        return "\(min) min \(sek) s"
    }

    public static func gb(_ g: Double) -> String {
        String(format: "%.1f GB", g).replacingOccurrences(of: ".", with: ",")
    }

    public static func usd(_ c: Double) -> String {
        if c == 0 { return "0 USD" }
        if c < 0.01 { return String(format: "%.4f USD", c).replacingOccurrences(of: ".", with: ",") }
        return String(format: "%.2f USD", c).replacingOccurrences(of: ".", with: ",")
    }

    public static func heltal(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{00A0}"
        f.groupingSize = 3
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}
