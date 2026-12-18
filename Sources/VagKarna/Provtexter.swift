import Foundation

/// Påhittade dokument i tre längder, för att mäta fart utan egna dokument.
///
/// Texterna är protokoll från en tänkt förening, byggda av fasta meningar och
/// en fast slumpföljd. Samma längd ger alltid samma text, så att alla modeller
/// läser exakt samma sak och mätningarna går att jämföra mellan prov.
public enum Provtexter {
    public enum Längd: Int, CaseIterable, Identifiable, Sendable {
        case kort = 2_000
        case mellan = 20_000
        case lång = 80_000

        public var id: Int { rawValue }

        public var namn: String {
            switch self {
            case .kort: "Provtext kort"
            case .mellan: "Provtext mellan"
            case .lång: "Provtext lång"
            }
        }
    }

    public static func dokument(_ längd: Längd) -> Dokument {
        Dokument(namn: längd.namn, text: text(tecken: längd.rawValue, frö: UInt64(längd.rawValue)))
    }

    static let förnamn = ["Ada", "Bengt", "Cecilia", "David", "Elin", "Fredrik", "Greta", "Hassan", "Ingrid", "Jonas",
                          "Karin", "Leo", "Maja", "Nils", "Olivia", "Petra", "Rami", "Sara", "Tove", "Vilhelm"]
    static let efternamn = ["Ek", "Lind", "Berg", "Strand", "Holm", "Sjö", "Dal", "Ås", "Mo", "Lund"]
    static let ämnen = ["medlemsavgiften", "vårens städdag", "lokalens uthyrning", "den nya hemsidan", "budgeten för nästa år",
                        "samarbetet med skolan", "sommarfesten", "underhållet av bryggan", "bidraget från kommunen",
                        "valberedningens förslag", "styrelsens arbetsordning", "nyckelhanteringen"]
    static let månader = ["januari", "februari", "mars", "april", "maj", "juni", "augusti", "september", "oktober", "november"]

    static func text(tecken: Int, frö: UInt64) -> String {
        var slump = Slump(frö: frö)
        func välj<T>(_ a: [T]) -> T { a[Int(slump.nästa() % UInt64(a.count))] }
        func person() -> String { "\(välj(förnamn)) \(välj(efternamn))" }

        var t = "Protokoll fört vid styrelsemöte i Föreningen Ängsbacken\n\nNärvarande: "
        t += (0..<5).map { _ in person() }.joined(separator: ", ") + ".\n\n"
        var paragraf = 1
        while t.count < tecken {
            let ämne = välj(ämnen)
            let ansvarig = person()
            let dag = Int(slump.nästa() % 28) + 1
            let månad = välj(månader)
            let summa = (Int(slump.nästa() % 90) + 10) * 500
            t += "§ \(paragraf) Om \(ämne)\n"
            t += "\(person()) redogjorde för läget när det gäller \(ämne). "
            t += "Diskussionen gällde främst kostnaden, som beräknas till \(summa) kronor, och vem som ska hålla i arbetet. "
            switch slump.nästa() % 3 {
            case 0:
                t += "Styrelsen beslutade att godkänna förslaget. \(ansvarig) ansvarar och återkommer senast den \(dag) \(månad).\n\n"
            case 1:
                t += "Styrelsen beslutade att bordlägga frågan till nästa möte. \(ansvarig) tar fram ett nytt underlag till den \(dag) \(månad).\n\n"
            default:
                t += "Styrelsen noterade informationen utan beslut. \(ansvarig) bevakar frågan.\n\n"
            }
            paragraf += 1
        }
        return String(t.prefix(tecken))
    }

    /// En enkel slumpgenerator med fast frö (SplitMix64), samma på alla datorer.
    struct Slump {
        var tillstånd: UInt64
        init(frö: UInt64) { tillstånd = frö }
        mutating func nästa() -> UInt64 {
            tillstånd &+= 0x9E3779B97F4A7C15
            var z = tillstånd
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}
