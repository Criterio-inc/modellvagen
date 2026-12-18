import Foundation

/// Molnspärren: ett dokument märkt känsligt skickas aldrig till en modell
/// som inte körs på datorn. Spärren gäller i körningen, i samtalet och i
/// allt som går att läsa ut ur appen. Den är regeln som resten bygger på.
public enum Molnspärr {
    public static func fårLäsa(_ dokument: Dokument, _ modell: ModellRef, ollamaAdress: URL) -> Bool {
        !dokument.känsligt || modell.körsLokalt(ollamaAdress: ollamaAdress)
    }
}

/// Ett steg i en körning: ett dokument till en modell.
public struct Körsteg: Hashable, Sendable {
    public var dokument: Dokument
    public var modell: ModellRef
    public var spärrad: Bool
}

public enum Körningsplan {
    /// Ordningen stegen körs i. En modell i taget, så att en modell på datorn
    /// läses in en gång och mäts utan att en annan tränger sig i minnet.
    /// Molnmodellerna går först, eftersom de är klara snabbast.
    public static func steg(för prov: Prov, ollamaAdress: URL,
                            bara modeller: Set<ModellRef>? = nil, baraDokument: Set<UUID>? = nil) -> [Körsteg] {
        let valda = prov.modeller.filter { modeller?.contains($0) ?? true }
        let ordnade = valda.filter { !$0.leverantör.ärLokal } + valda.filter { $0.leverantör.ärLokal }
        var steg: [Körsteg] = []
        for modell in ordnade {
            for dok in prov.dokument where baraDokument?.contains(dok.id) ?? true {
                steg.append(Körsteg(dokument: dok, modell: modell,
                                    spärrad: !Molnspärr.fårLäsa(dok, modell, ollamaAdress: ollamaAdress)))
            }
        }
        return steg
    }
}
