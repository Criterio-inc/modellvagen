import Foundation

/// En modells plats på vågen.
public struct Vägning: Identifiable, Hashable, Sendable {
    public var modell: ModellRef
    public var plats: Plats
    /// Sammanvägd poäng 0–100, eller nil när modellen är utesluten.
    public var total: Double?
    /// Delpoäng 0–100 per egenskap. Saknas en del finns inget att räkna på.
    public var delar: [Egenskap: Double]
    /// Varför modellen inte räknas, om den inte gör det.
    public var utesluten: String?
    public var klara: Int
    public var bedömda: Int

    public var id: String { modell.id }
}

/// Vågen väger ihop mätningarna och dina betyg efter vikterna.
///
/// Delarna:
/// - Säkerhet: var dokumentet behandlas. Datorn 100, EU 50, USA och okänt 20.
/// - Kvalitet: dina betyg för träffsäkerhet och struktur, minus avdrag för påhittade uppgifter.
/// - Språk: ditt betyg för språket.
/// - Tid: snabbaste modellens mediantid delat med den här modellens, i
///   snitt med samma kvot för tiden till första ordet.
/// - Tillgänglighet: på datorn efter hur stor del av minnet modellen tar, i
///   molnet 70 eftersom nät och konto behövs. Gånger andelen lyckade körningar.
/// - Kostnad: på datorn 100. I molnet efter kostnaden per körning, där en
///   tiondels cent ger 100 och en dollar 0, på logaritmisk skala.
public enum Vågen {
    public static func väg(_ prov: Prov, ollamaAdress: URL,
                           datornsMinneGB: Double = Minnesmätare.datornsMinneGB) -> [Vägning] {
        let v = prov.vikter
        let perModell = prov.modeller.map { m in (m, prov.körningar(för: m)) }

        let medianer: [String: Double] = Dictionary(uniqueKeysWithValues: perModell.compactMap { m, k in
            let tider = k.filter { $0.läge == .klar }.compactMap { $0.mätning?.totalSek }
            return median(tider).map { (m.id, $0) }
        })
        let snabbast = medianer.values.min()
        let förstaOrd: [String: Double] = Dictionary(uniqueKeysWithValues: perModell.compactMap { m, k in
            median(k.filter { $0.läge == .klar }.compactMap { $0.mätning?.förstaOrdSek }).map { (m.id, $0) }
        })
        let snabbastFörsta = förstaOrd.values.min()

        var resultat: [Vägning] = []
        for (modell, körningar) in perModell {
            let plats = modell.plats(ollamaAdress: ollamaAdress)
            let lokal = modell.körsLokalt(ollamaAdress: ollamaAdress)
            let klara = körningar.filter { $0.läge == .klar }
            let misslyckade = körningar.filter { $0.läge == .fel || $0.läge == .avböjd }
            let bedömda = klara.filter { $0.bedömning.ärBedömd }

            var vägning = Vägning(modell: modell, plats: plats, total: nil, delar: [:], utesluten: nil,
                                  klara: klara.count, bedömda: bedömda.count)

            if v.känsligtUppdrag && !lokal {
                vägning.utesluten = "Får inte läsa känsliga dokument"
            } else if klara.isEmpty {
                vägning.utesluten = misslyckade.isEmpty ? "Inte körd än" : "Inga lyckade svar"
            }

            var delar: [Egenskap: Double] = [.säkerhet: plats.säkerhetspoäng]
            if let k = kvalitet(klara) { delar[.kvalitet] = k }
            if let s = medel(klara.compactMap { $0.bedömning.språk }.map(skala)) { delar[.språk] = s }
            if let snabbast, let egen = medianer[modell.id], egen > 0 {
                var tid = min(100, 100 * snabbast / egen)
                if let s = snabbastFörsta, let e = förstaOrd[modell.id], e > 0 {
                    tid = (tid + min(100, 100 * max(s, 0.05) / max(e, 0.05))) / 2
                }
                delar[.tid] = tid
            }
            if !klara.isEmpty {
                let andel = Double(klara.count) / Double(klara.count + misslyckade.count)
                let bas: Double
                if lokal {
                    let minne = klara.compactMap { $0.mätning?.minneGB }.max()
                    bas = minne.map { minnespoäng(andel: $0 / datornsMinneGB) } ?? 80
                } else {
                    bas = 70
                }
                delar[.tillgänglighet] = bas * andel
            }
            if lokal {
                delar[.kostnad] = 100
            } else if let c = medel(klara.compactMap { $0.mätning?.kostnadUSD }) {
                delar[.kostnad] = kostnadspoäng(c)
            }
            vägning.delar = delar

            if vägning.utesluten == nil {
                let summaVikt = delar.keys.reduce(0) { $0 + v.vikt(för: $1) }
                if summaVikt > 0 {
                    vägning.total = delar.reduce(0) { $0 + $1.value * v.vikt(för: $1.key) } / summaVikt
                }
            }
            resultat.append(vägning)
        }
        return resultat.sorted { a, b in
            switch (a.total, b.total) {
            case let (x?, y?): x > y
            case (_?, nil): true
            case (nil, _?): false
            default: a.modell.namn < b.modell.namn
            }
        }
    }

    /// Betyg 1–5 som 0–100.
    static func skala(_ betyg: Int) -> Double { Double(min(5, max(1, betyg)) - 1) / 4 * 100 }

    static func kvalitet(_ klara: [Körning]) -> Double? {
        let värden = klara.compactMap { k -> Double? in
            let b = k.bedömning
            guard let bas = medel([b.träffsäkerhet, b.struktur].compactMap { $0 }.map(skala)) else { return nil }
            let avdrag: Double = switch b.påhittat {
            case .lite: 15
            case .mycket: 40
            default: 0
            }
            return max(0, bas - avdrag)
        }
        return medel(värden)
    }

    /// 100 när modellen tar högst 40 % av minnet, 0 vid 95 % eller mer.
    static func minnespoäng(andel: Double) -> Double {
        if andel <= 0.4 { return 100 }
        if andel >= 0.95 { return 0 }
        return 100 * (0.95 - andel) / 0.55
    }

    static func kostnadspoäng(_ usd: Double) -> Double {
        if usd <= 0.001 { return 100 }
        if usd >= 1 { return 0 }
        return 100 * (1 - log10(usd / 0.001) / 3)
    }

    static func medel(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}
