import Foundation

/// Molnspärren: ett dokument märkt känsligt skickas aldrig till en modell
/// som inte körs på datorn. Spärren gäller i körningen, i samtalet och i
/// allt som går att läsa ut ur appen. Den är regeln som resten bygger på.
public enum Molnspärr {
    public static func fårLäsa(_ dokument: Dokument, _ modell: ModellRef, ollamaAdress: URL) -> Bool {
        !dokument.känsligt || modell.körsLokalt(ollamaAdress: ollamaAdress)
    }
}

/// Ett steg i en körning: ett dokument och en fråga till en modell.
public struct Körsteg: Hashable, Sendable {
    public var dokument: Dokument
    public var modell: ModellRef
    public var fråga: Fråga
    public var spärrad: Bool
    public var omgång: Int

    public init(dokument: Dokument, modell: ModellRef, fråga: Fråga, spärrad: Bool, omgång: Int = 1) {
        self.dokument = dokument
        self.modell = modell
        self.fråga = fråga
        self.spärrad = spärrad
        self.omgång = omgång
    }
}

public enum Körningsplan {
    /// Ordningen stegen körs i. En modell i taget, så att en modell på datorn
    /// läses in en gång och mäts utan att en annan tränger sig i minnet.
    /// Molnmodellerna går först, eftersom de är klara snabbast.
    /// Med upprepningar körs varje dokument flera gånger i följd per modell,
    /// så att första gången visar en kallstart och resten varma körningar.
    /// Spärrade steg upprepas inte. Varje fråga är ett eget steg, så att
    /// svaren kan bedömas var för sig.
    public static func steg(för prov: Prov, ollamaAdress: URL, upprepningar: Int = 1,
                            bara modeller: Set<ModellRef>? = nil, baraDokument: Set<UUID>? = nil,
                            baraFrågor: Set<UUID>? = nil) -> [Körsteg] {
        let valda = prov.modeller.filter { modeller?.contains($0) ?? true }
        let ordnade = valda.filter { !$0.leverantör.ärLokal } + valda.filter { $0.leverantör.ärLokal }
        var steg: [Körsteg] = []
        for modell in ordnade {
            for dok in prov.dokument where baraDokument?.contains(dok.id) ?? true {
                let spärrad = !Molnspärr.fårLäsa(dok, modell, ollamaAdress: ollamaAdress)
                for fråga in prov.frågor where baraFrågor?.contains(fråga.id) ?? true {
                    for omgång in 1...(spärrad ? 1 : max(1, upprepningar)) {
                        steg.append(Körsteg(dokument: dok, modell: modell, fråga: fråga, spärrad: spärrad, omgång: omgång))
                    }
                }
            }
        }
        return steg
    }
}
