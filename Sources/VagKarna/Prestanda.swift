import Foundation

/// Median och spann för ett mått över flera körningar.
public struct Spann: Hashable, Sendable {
    public var median: Double
    public var min: Double
    public var max: Double
    public var antal: Int

    public init?(_ värden: [Double]) {
        guard !värden.isEmpty else { return nil }
        let s = värden.sorted()
        median = s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        min = s[0]
        max = s[s.count - 1]
        antal = s.count
    }

    /// Hur mycket körningarna skiljer sig åt, i procent av medianen.
    public var spridning: Double? {
        guard antal > 1, median > 0 else { return nil }
        return (max - min) / median * 100
    }
}

/// En modells prestanda i ett prov, utan hänsyn till betyg eller säkerhet.
public struct Prestandarad: Identifiable, Hashable, Sendable {
    public var modell: ModellRef
    public var plats: Plats
    public var försök: Int
    public var klara: Int
    public var total: Spann?
    public var förstaOrd: Spann?
    /// Tokens per sekund när svaret skrevs.
    public var skrivfart: Spann?
    /// Tokens per sekund när dokumentet lästes in (bara Ollama mäter det).
    public var inläsningsfart: Spann?
    /// Längsta inläsningen av modellen i minnet, en kallstart.
    public var kallstartSek: Double?
    public var minneGB: Double?
    public var kostnadPerKörning: Double?
    public var tokensUt: Spann?
    /// Hur mycket upprepade körningar av samma dokument skiljer sig åt, i
    /// procent av medianen. Medianen över dokumenten. Saknas när inget
    /// dokument körts mer än en gång.
    public var spridning: Double?
    public var tänkte: Bool

    public var id: String { modell.id }
    public var lyckade: Double { försök == 0 ? 0 : Double(klara) / Double(försök) }
}

/// En punkt i hur tiden växer med dokumentets längd.
public struct Skalpunkt: Identifiable, Hashable, Sendable {
    public var modell: ModellRef
    public var tecken: Int
    public var totalSek: Double
    public var förstaOrdSek: Double?
    public var id: String { "\(modell.id)#\(tecken)" }
}

public enum Prestanda {
    public static func sammanställ(_ prov: Prov, ollamaAdress: URL) -> [Prestandarad] {
        prov.modeller.map { m in
            let alla = prov.allaKörningar(för: m).filter { $0.läge != .spärrad && $0.läge != .väntar && $0.läge != .pågår }
            let klara = alla.filter { $0.läge == .klar }
            let mät = klara.compactMap(\.mätning)
            let lokal = m.körsLokalt(ollamaAdress: ollamaAdress)
            return Prestandarad(
                modell: m, plats: m.plats(ollamaAdress: ollamaAdress),
                försök: alla.count, klara: klara.count,
                total: Spann(mät.map(\.totalSek)),
                förstaOrd: Spann(mät.compactMap(\.förstaOrdSek)),
                skrivfart: Spann(mät.compactMap(\.tokensPerSek)),
                inläsningsfart: Spann(mät.compactMap(\.inläsningPerSek)),
                kallstartSek: mät.compactMap(\.laddningSek).filter { $0 > 0.5 }.max(),
                minneGB: lokal ? mät.compactMap(\.minneGB).max() : nil,
                kostnadPerKörning: Vågen.medel(mät.compactMap(\.kostnadUSD)),
                tokensUt: Spann(mät.compactMap(\.tokensUt).map(Double.init)),
                spridning: spridning(klara, i: prov),
                tänkte: mät.contains { $0.tänkte == true })
        }
        .sorted { ($0.total?.median ?? .infinity) < ($1.total?.median ?? .infinity) }
    }

    /// Spridningen räknas per dokument och fråga, eftersom olika långa
    /// dokument och olika frågor naturligt tar olika lång tid.
    static func spridning(_ klara: [Körning], i prov: Prov) -> Double? {
        let perDokument = Dictionary(grouping: klara, by: { "\($0.dokumentID)#\(prov.frågaID(för: $0)?.uuidString ?? "")" }).values.compactMap { k in
            Spann(k.compactMap { $0.mätning?.totalSek })?.spridning
        }
        return Spann(perDokument)?.median
    }

    /// Mediantiden per dokument och modell, ordnad efter dokumentets längd.
    public static func skalning(_ prov: Prov) -> [Skalpunkt] {
        var punkter: [Skalpunkt] = []
        for m in prov.modeller {
            for d in prov.dokument.sorted(by: { $0.tecken < $1.tecken }) {
                let mät = prov.allaKörningar(för: m).filter { $0.dokumentID == d.id && $0.läge == .klar }.compactMap(\.mätning)
                guard let total = Spann(mät.map(\.totalSek)) else { continue }
                punkter.append(Skalpunkt(modell: m, tecken: d.tecken, totalSek: total.median,
                                         förstaOrdSek: Spann(mät.compactMap(\.förstaOrdSek))?.median))
            }
        }
        return punkter
    }
}

extension Prov {
    /// Alla körningar för en modell, också upprepningarna.
    public func allaKörningar(för modell: ModellRef) -> [Körning] {
        let finns = Set(dokument.map(\.id))
        let frågorna = Set(frågor.map(\.id))
        return körningar.filter { k in
            k.modell == modell && finns.contains(k.dokumentID) && frågaID(för: k).map(frågorna.contains) == true
        }
    }

    /// Tar bort tidigare körningar för de steg som ska köras om.
    public mutating func rensa(_ steg: [Körsteg]) {
        let par = Set(steg.map { "\($0.dokument.id)#\($0.modell.id)#\($0.fråga.id)" })
        let första = frågor.first?.id
        körningar.removeAll { k in par.contains("\(k.dokumentID)#\(k.modell.id)#\((k.frågaID ?? första)?.uuidString ?? "")") }
    }
}
