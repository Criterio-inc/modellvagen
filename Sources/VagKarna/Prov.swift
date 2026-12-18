import Foundation

/// Ett inläst dokument. Texten sparas bara på datorn.
public struct Dokument: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var namn: String
    public var text: String
    /// Ett känsligt dokument får bara läsas av modeller som körs på datorn.
    public var känsligt: Bool
    public var tillagd: Date

    public init(id: UUID = UUID(), namn: String, text: String, känsligt: Bool = false, tillagd: Date = .now) {
        self.id = id
        self.namn = namn
        self.text = text
        self.känsligt = känsligt
        self.tillagd = tillagd
    }

    public var tecken: Int { text.count }
}

public enum Påhittat: String, Codable, CaseIterable, Sendable {
    case inget, lite, mycket

    public var namn: String {
        switch self {
        case .inget: "Inget"
        case .lite: "Lite"
        case .mycket: "Mycket"
        }
    }
}

/// Användarens egen bedömning av ett svar. Betygen går från 1 till 5.
public struct Bedömning: Codable, Hashable, Sendable {
    public var träffsäkerhet: Int?
    public var språk: Int?
    public var struktur: Int?
    public var påhittat: Påhittat?
    public var anteckning: String

    public init(träffsäkerhet: Int? = nil, språk: Int? = nil, struktur: Int? = nil,
                påhittat: Påhittat? = nil, anteckning: String = "") {
        self.träffsäkerhet = träffsäkerhet
        self.språk = språk
        self.struktur = struktur
        self.påhittat = påhittat
        self.anteckning = anteckning
    }

    public var ärBedömd: Bool { träffsäkerhet != nil || språk != nil || struktur != nil || påhittat != nil }

    /// Snittet av de betyg som är satta, eller nil.
    public var snitt: Double? {
        let satta = [träffsäkerhet, språk, struktur].compactMap { $0 }
        guard !satta.isEmpty else { return nil }
        return Double(satta.reduce(0, +)) / Double(satta.count)
    }
}

/// Det som mättes under en körning.
public struct Mätning: Codable, Hashable, Sendable {
    /// Från anropet till sista ordet.
    public var totalSek: Double
    /// Från anropet till första ordet i svaret (tänkande räknas inte).
    public var förstaOrdSek: Double?
    /// Tiden Ollama tog att läsa in modellen i minnet, när den inte redan låg där.
    public var laddningSek: Double?
    public var tokensIn: Int?
    public var tokensUt: Int?
    /// Sant när tjänsten inte angav tokens och de är uppskattade ur texten.
    public var uppskattat: Bool
    /// Högsta minnet modellen tog, bara för modeller på datorn.
    public var minneGB: Double?
    public var kostnadUSD: Double?
    /// Kontextfönstret som användes på datorn.
    public var fönster: Int?
    /// Tokens per sekund när dokumentet lästes in (Ollama).
    public var inläsningPerSek: Double?
    /// Tokens per sekund när svaret skrevs, som Ollama själv mätte det.
    public var uppmättSkrivfart: Double?
    /// Sant när modellen tänkte innan den svarade.
    public var tänkte: Bool?

    public init(totalSek: Double, förstaOrdSek: Double? = nil, laddningSek: Double? = nil,
                tokensIn: Int? = nil, tokensUt: Int? = nil, uppskattat: Bool = false,
                minneGB: Double? = nil, kostnadUSD: Double? = nil, fönster: Int? = nil) {
        self.totalSek = totalSek
        self.förstaOrdSek = förstaOrdSek
        self.laddningSek = laddningSek
        self.tokensIn = tokensIn
        self.tokensUt = tokensUt
        self.uppskattat = uppskattat
        self.minneGB = minneGB
        self.kostnadUSD = kostnadUSD
        self.fönster = fönster
    }

    /// Hur fort svaret skrevs. Ollamas egen mätning går före, annars räknat
    /// från första ordet till sista.
    public var tokensPerSek: Double? {
        if let u = uppmättSkrivfart { return u }
        guard let ut = tokensUt, ut > 0 else { return nil }
        let skrivtid = totalSek - (förstaOrdSek ?? 0)
        guard skrivtid > 0.05 else { return nil }
        return Double(ut) / skrivtid
    }
}

public enum Körningsläge: String, Codable, Sendable {
    /// Ännu inte körd.
    case väntar
    case pågår
    case klar
    case fel
    /// Dokumentet är känsligt och modellen körs inte på datorn.
    case spärrad
    /// Modellen avböjde att svara.
    case avböjd
    case avbruten
}

/// Ett svar från en modell på ett dokument.
public struct Körning: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var dokumentID: UUID
    public var modell: ModellRef
    public var läge: Körningsläge
    public var svar: String
    public var fel: String?
    /// Något att veta om svaret: avkortat, för långt dokument, avböjt.
    public var anmärkning: String?
    public var mätning: Mätning?
    public var bedömning: Bedömning
    public var tid: Date
    /// Vilken gång i ordningen, när varje körning upprepas. nil är första gången.
    public var omgång: Int?
    /// Frågan svaret gäller. Äldre prov utan frågor får sin första fråga när
    /// de läses in.
    public var frågaID: UUID?
    /// Frågan som den löd när den skickades, ifall den ändrats sedan.
    public var frågetext: String?

    public init(id: UUID = UUID(), dokumentID: UUID, modell: ModellRef, frågaID: UUID? = nil,
                läge: Körningsläge = .väntar,
                svar: String = "", fel: String? = nil, anmärkning: String? = nil, mätning: Mätning? = nil,
                bedömning: Bedömning = Bedömning(), tid: Date = .now) {
        self.id = id
        self.dokumentID = dokumentID
        self.modell = modell
        self.frågaID = frågaID
        self.läge = läge
        self.svar = svar
        self.fel = fel
        self.anmärkning = anmärkning
        self.mätning = mätning
        self.bedömning = bedömning
        self.tid = tid
    }
}

/// Hur tungt varje egenskap väger, 0–100.
public struct Vikter: Codable, Hashable, Sendable {
    public var säkerhet: Double
    public var kvalitet: Double
    public var språk: Double
    public var tid: Double
    public var tillgänglighet: Double
    public var kostnad: Double
    /// Gäller uppdraget känsliga dokument räknas bara modeller på datorn.
    public var känsligtUppdrag: Bool

    public init(säkerhet: Double = 90, kvalitet: Double = 80, språk: Double = 70, tid: Double = 45,
                tillgänglighet: Double = 40, kostnad: Double = 20, känsligtUppdrag: Bool = false) {
        self.säkerhet = säkerhet
        self.kvalitet = kvalitet
        self.språk = språk
        self.tid = tid
        self.tillgänglighet = tillgänglighet
        self.kostnad = kostnad
        self.känsligtUppdrag = känsligtUppdrag
    }

    /// Färdiga profiler för vikterna.
    public static let säkerhetFörst = Vikter()
    public static let kvalitetFörst = Vikter(säkerhet: 40, kvalitet: 100, språk: 80, tid: 20, tillgänglighet: 20, kostnad: 20)
    public static let prestanda = Vikter(säkerhet: 0, kvalitet: 0, språk: 0, tid: 100, tillgänglighet: 60, kostnad: 40)

    public func vikt(för e: Egenskap) -> Double {
        switch e {
        case .säkerhet: säkerhet
        case .kvalitet: kvalitet
        case .språk: språk
        case .tid: tid
        case .tillgänglighet: tillgänglighet
        case .kostnad: kostnad
        }
    }

    public mutating func sätt(_ e: Egenskap, _ värde: Double) {
        let v = min(100, max(0, värde))
        switch e {
        case .säkerhet: säkerhet = v
        case .kvalitet: kvalitet = v
        case .språk: språk = v
        case .tid: tid = v
        case .tillgänglighet: tillgänglighet = v
        case .kostnad: kostnad = v
        }
    }
}

public enum Egenskap: String, Codable, CaseIterable, Identifiable, Sendable {
    case säkerhet, kvalitet, språk, tid, tillgänglighet, kostnad

    public var id: String { rawValue }

    public var namn: String {
        switch self {
        case .säkerhet: "Säkerhet"
        case .kvalitet: "Kvalitet"
        case .språk: "Språk"
        case .tid: "Tid"
        case .tillgänglighet: "Tillgänglighet"
        case .kostnad: "Kostnad"
        }
    }

    public var förklaring: String {
        switch self {
        case .säkerhet: "var dokumentet behandlas"
        case .kvalitet: "dina betyg"
        case .språk: "dina betyg"
        case .tid: "total tid och första ordet"
        case .tillgänglighet: "minne, nät, fel"
        case .kostnad: "per körning"
        }
    }
}

public struct Samtalsrad: Codable, Hashable, Identifiable, Sendable {
    public enum Roll: String, Codable, Sendable { case du, vågen }

    public var id: UUID
    public var roll: Roll
    public var text: String
    public var modell: ModellRef?
    public var tid: Date

    public init(id: UUID = UUID(), roll: Roll, text: String, modell: ModellRef? = nil, tid: Date = .now) {
        self.id = id
        self.roll = roll
        self.text = text
        self.modell = modell
        self.tid = tid
    }
}

/// En fråga eller ett uppdrag som varje modell får tillsammans med varje dokument.
public struct Fråga: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var text: String

    public init(id: UUID = UUID(), text: String) {
        self.id = id
        self.text = text
    }
}

/// Ett prov: några frågor, några dokument och de modeller som ska jämföras.
/// Varje modell svarar på varje fråga om varje dokument, i ett eget anrop.
public struct Prov: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var namn: String
    public var frågor: [Fråga]
    public var skapad: Date
    public var dokument: [Dokument]
    public var modeller: [ModellRef]
    public var körningar: [Körning]
    public var vikter: Vikter
    public var samtal: [Samtalsrad]

    public init(id: UUID = UUID(), namn: String, frågor: [Fråga] = [Fråga(text: Prov.standarduppdrag)],
                skapad: Date = .now,
                dokument: [Dokument] = [], modeller: [ModellRef] = [], körningar: [Körning] = [],
                vikter: Vikter = Vikter(), samtal: [Samtalsrad] = []) {
        self.id = id
        self.namn = namn
        self.frågor = frågor.isEmpty ? [Fråga(text: Prov.standarduppdrag)] : frågor
        self.skapad = skapad
        self.dokument = dokument
        self.modeller = modeller
        self.körningar = körningar
        self.vikter = vikter
        self.samtal = samtal
    }

    /// Ett prov med en enda fråga.
    public init(id: UUID = UUID(), namn: String, uppdrag: String, dokument: [Dokument] = [],
                modeller: [ModellRef] = [], körningar: [Körning] = []) {
        let fråga = Fråga(text: uppdrag)
        self.init(id: id, namn: namn, frågor: [fråga], dokument: dokument, modeller: modeller,
                  körningar: körningar.map { var k = $0; k.frågaID = k.frågaID ?? fråga.id; return k })
    }

    public static let standarduppdrag = "Sammanfatta dokumentet. Lista beslut, ansvariga och datum, och peka ut alla personuppgifter."

    private enum ÄldreNycklar: String, CodingKey { case uppdrag }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        namn = try c.decode(String.self, forKey: .namn)
        skapad = try c.decode(Date.self, forKey: .skapad)
        dokument = try c.decode([Dokument].self, forKey: .dokument)
        modeller = try c.decode([ModellRef].self, forKey: .modeller)
        körningar = try c.decode([Körning].self, forKey: .körningar)
        vikter = try c.decode(Vikter.self, forKey: .vikter)
        samtal = try c.decodeIfPresent([Samtalsrad].self, forKey: .samtal) ?? []
        // Prov från före frågorna hade ett enda uppdrag. Det blir fråga 1, och
        // alla svar som fanns hör till den.
        if let f = try c.decodeIfPresent([Fråga].self, forKey: .frågor), !f.isEmpty {
            frågor = f
        } else {
            let äldre = try decoder.container(keyedBy: ÄldreNycklar.self)
            frågor = [Fråga(text: try äldre.decodeIfPresent(String.self, forKey: .uppdrag) ?? Prov.standarduppdrag)]
        }
        let första = frågor[0].id
        for i in körningar.indices where körningar[i].frågaID == nil { körningar[i].frågaID = första }
    }

    public func dokument(_ id: UUID) -> Dokument? { dokument.first { $0.id == id } }
    public func fråga(_ id: UUID?) -> Fråga? { frågor.first { $0.id == id } }

    /// Frågans nummer, från 1.
    public func nummer(_ fråga: UUID?) -> Int? { frågor.firstIndex { $0.id == fråga }.map { $0 + 1 } }

    /// Frågan en körning hör till. En körning utan fråga hör till den första.
    public func frågaID(för k: Körning) -> UUID? { k.frågaID ?? frågor.first?.id }

    /// Den senaste körningen för ett dokument, en modell och en fråga.
    public func körning(dokument: UUID, modell: ModellRef, fråga: UUID) -> Körning? {
        körningar.last { $0.dokumentID == dokument && $0.modell == modell && frågaID(för: $0) == fråga }
    }

    /// Den senaste körningen för varje dokument och fråga.
    public func körningar(för modell: ModellRef) -> [Körning] {
        dokument.flatMap { d in frågor.compactMap { körning(dokument: d.id, modell: modell, fråga: $0.id) } }
    }
}
