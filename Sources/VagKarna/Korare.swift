import Foundation

/// Inställningar som gäller hela appen.
public struct Inställningar: Codable, Hashable, Sendable {
    public var ollamaAdress: URL
    /// Taket för svarets längd, samma för alla modeller.
    public var maxTokens: Int
    /// Största kontextfönster för modeller på datorn. Ett större fönster tar mer minne.
    public var störstaFönster: Int
    /// Egna priser per modell (ModellRef.id), före de inbyggda.
    public var egnaPriser: [String: Pris]
    /// Modellen som svarar i samtalet med vågen.
    public var samtalsmodell: ModellRef?
    /// Instruktionen som alla modeller får före dokumentet.
    public var systemtext: String
    /// Hur många gånger varje dokument körs per modell, för median och spridning.
    public var upprepningar: Int
    /// Om modeller på datorn ska tänka före svaret.
    public var tänkandePåDatorn: Tänkande
    /// Töm Ollamas minne före varje ny modell på datorn, för en rättvis kallstart.
    public var tömMinnetFöreModell: Bool

    public enum Tänkande: String, Codable, CaseIterable, Sendable {
        case av, på, modellensVal

        public var namn: String {
            switch self {
            case .av: "Av"
            case .på: "På"
            case .modellensVal: "Modellens val"
            }
        }

        var ollamaVärde: Bool? {
            switch self {
            case .av: false
            case .på: true
            case .modellensVal: nil
            }
        }
    }

    public init(ollamaAdress: URL = Leverantör.ollama.standardadress, maxTokens: Int = 8_192,
                störstaFönster: Int = 65_536, egnaPriser: [String: Pris] = [:],
                samtalsmodell: ModellRef? = nil, systemtext: String = Prompt.analys,
                upprepningar: Int = 1, tänkandePåDatorn: Tänkande = .av, tömMinnetFöreModell: Bool = true) {
        self.ollamaAdress = ollamaAdress
        self.maxTokens = maxTokens
        self.störstaFönster = störstaFönster
        self.egnaPriser = egnaPriser
        self.samtalsmodell = samtalsmodell
        self.systemtext = systemtext
        self.upprepningar = upprepningar
        self.tänkandePåDatorn = tänkandePåDatorn
        self.tömMinnetFöreModell = tömMinnetFöreModell
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let s = Inställningar()
        ollamaAdress = try c.decodeIfPresent(URL.self, forKey: .ollamaAdress) ?? s.ollamaAdress
        maxTokens = try c.decodeIfPresent(Int.self, forKey: .maxTokens) ?? s.maxTokens
        störstaFönster = try c.decodeIfPresent(Int.self, forKey: .störstaFönster) ?? s.störstaFönster
        egnaPriser = try c.decodeIfPresent([String: Pris].self, forKey: .egnaPriser) ?? [:]
        samtalsmodell = try c.decodeIfPresent(ModellRef.self, forKey: .samtalsmodell)
        systemtext = try c.decodeIfPresent(String.self, forKey: .systemtext) ?? s.systemtext
        upprepningar = try c.decodeIfPresent(Int.self, forKey: .upprepningar) ?? s.upprepningar
        tänkandePåDatorn = try c.decodeIfPresent(Tänkande.self, forKey: .tänkandePåDatorn) ?? s.tänkandePåDatorn
        tömMinnetFöreModell = try c.decodeIfPresent(Bool.self, forKey: .tömMinnetFöreModell) ?? s.tömMinnetFöreModell
    }
}

public enum Prompt {
    /// Samma instruktion till alla modeller, så att jämförelsen blir rättvis.
    public static let analys = """
    Du analyserar ett dokument åt en användare. Följ uppdraget och håll dig till det som står i \
    dokumentet. Saknas något i dokumentet, säg det i stället för att gissa. Svara på samma språk som \
    uppdraget.
    """

    /// Dokumentet först och uppdraget sist, som modellerna klarar långa texter bäst.
    public static func analysmeddelande(_ d: Dokument, uppdrag: String) -> String {
        "<dokument namn=\"\(d.namn)\">\n\(d.text)\n</dokument>\n\nUppdrag: \(uppdrag)"
    }
}

/// Kör ett dokument genom en modell och mäter vad som händer.
public struct Körare: Sendable {
    public let inställningar: Inställningar
    let nyckel: @Sendable (Leverantör) -> String?

    public init(inställningar: Inställningar, nyckel: @escaping @Sendable (Leverantör) -> String? = { Nyckelring.nyckel(för: $0) }) {
        self.inställningar = inställningar
        self.nyckel = nyckel
    }

    /// Bygger förfrågan för ett steg. Fönstret sätts bara för modeller på datorn.
    public func förfrågan(_ steg: Körsteg) -> Förfrågan {
        var f = Förfrågan(modell: steg.modell.modell, system: inställningar.systemtext,
                          meddelanden: [.init(roll: .användare, text: Prompt.analysmeddelande(steg.dokument, uppdrag: steg.fråga.text))],
                          maxTokens: inställningar.maxTokens)
        if steg.modell.leverantör.ärLokal {
            f.fönster = Tokens.fönster(tecken: f.tecken, svar: inställningar.maxTokens, tak: inställningar.störstaFönster)
            f.tänk = inställningar.tänkandePåDatorn.ollamaVärde
        }
        return f
    }

    /// Körs före ett steg. När en ny modell på datorn tar vid töms Ollamas
    /// minne, så att modellen inte trängs med den förra.
    public func förbered(_ steg: Körsteg, efter föregående: Körsteg?) async {
        guard inställningar.tömMinnetFöreModell, !steg.spärrad,
              steg.modell.körsLokalt(ollamaAdress: inställningar.ollamaAdress),
              föregående?.modell != steg.modell else { return }
        await OllamaKlient(bas: inställningar.ollamaAdress).töm()
    }

    /// Kör ett steg. `påväg` får svaret så långt det kommit, några gånger i sekunden.
    public func kör(_ steg: Körsteg,
                    påväg: @escaping @Sendable (String) -> Void = { _ in }) async -> Körning {
        var k = Körning(dokumentID: steg.dokument.id, modell: steg.modell, frågaID: steg.fråga.id, läge: .pågår)
        k.omgång = steg.omgång
        k.frågetext = steg.fråga.text
        // Molnspärren prövas här en gång till, oavsett vad planen säger.
        guard !steg.spärrad, Molnspärr.fårLäsa(steg.dokument, steg.modell, ollamaAdress: inställningar.ollamaAdress) else {
            k.läge = .spärrad
            k.anmärkning = "Dokumentet är märkt som känsligt och skickades inte till molnet."
            return k
        }

        let f = förfrågan(steg)
        var anmärkningar: [String] = []
        if let fönster = f.fönster, Tokens.rymsInte(tecken: f.tecken, fönster: fönster, svar: f.maxTokens) {
            anmärkningar.append("Dokumentet ryms troligen inte i fönstret på \(fönster) tokens, och slutet kan ha klippts bort.")
        }

        let lokal = steg.modell.körsLokalt(ollamaAdress: inställningar.ollamaAdress)
        let mätare = lokal ? Minnesmätare(klient: OllamaKlient(bas: inställningar.ollamaAdress), modell: steg.modell.modell) : nil
        await mätare?.starta()

        let klient = Klienter.klient(för: steg.modell.leverantör, nyckel: nyckel(steg.modell.leverantör),
                                     ollamaAdress: inställningar.ollamaAdress)
        let klocka = ContinuousClock()
        let start = klocka.now
        var första: Duration?
        var svar = ""
        var tokensIn: Int?
        var tokensUt: Int?
        var laddning: Double?
        var kostnad: Double?
        var stopp: String?
        var tänkte = false
        var inläsning: Double?
        var skrivfart: Double?
        var senastUtskick = start

        do {
            for try await h in klient.ström(f) {
                switch h {
                case .text(let t):
                    if första == nil, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        första = klocka.now - start
                    }
                    svar += t
                    if klocka.now - senastUtskick > .milliseconds(150) {
                        senastUtskick = klocka.now
                        påväg(svar)
                    }
                case .tänker: tänkte = true
                case .inläsningsfart(let n, let s): inläsning = Double(n) / s
                case .skrivfart(let n, let s): skrivfart = Double(n) / s
                case .användning(let i, let u):
                    if let i { tokensIn = i }
                    if let u { tokensUt = u }
                case .laddning(let s): laddning = s
                case .kostnad(let c): kostnad = c
                case .stopp(let s): stopp = s
                }
            }
            k.läge = .klar
        } catch is CancellationError {
            k.läge = .avbruten
        } catch let fel as URLError where fel.code == .cancelled {
            k.läge = .avbruten
        } catch {
            k.läge = .fel
            k.fel = Self.beskriv(error, leverantör: steg.modell.leverantör)
        }
        let total = klocka.now - start
        let minne = await mätare?.stoppa()
        påväg(svar)

        switch stopp {
        case "refusal", "content_filter":
            k.läge = .avböjd
            anmärkningar.append("Modellen avböjde att svara.")
        case "max_tokens", "length":
            anmärkningar.append("Svaret nådde taket på \(f.maxTokens) tokens och är avkortat.")
        default: break
        }
        if k.läge == .klar, svar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            k.läge = .fel
            k.fel = tänkte && (stopp == "length" || stopp == "max_tokens")
                ? "Modellen hann bara tänka innan taket på \(f.maxTokens) tokens nåddes."
                : "Modellen gav ett tomt svar."
        }

        var uppskattat = false
        if tokensIn == nil { tokensIn = Tokens.uppskatta(f.system) + Tokens.uppskatta(f.meddelanden[0].text); uppskattat = true }
        if tokensUt == nil, !svar.isEmpty { tokensUt = Tokens.uppskatta(svar); uppskattat = true }
        if kostnad == nil, !lokal, let pris = Prislista.pris(för: steg.modell, egna: inställningar.egnaPriser) {
            kostnad = pris.kostnad(tokensIn: tokensIn ?? 0, tokensUt: tokensUt ?? 0)
        }
        if lokal { kostnad = 0 }

        k.svar = svar
        k.anmärkning = anmärkningar.isEmpty ? nil : anmärkningar.joined(separator: " ")
        k.mätning = Mätning(totalSek: Self.sekunder(total), förstaOrdSek: första.map(Self.sekunder),
                            laddningSek: laddning, tokensIn: tokensIn, tokensUt: tokensUt, uppskattat: uppskattat,
                            minneGB: minne, kostnadUSD: kostnad, fönster: f.fönster)
        k.mätning?.inläsningPerSek = inläsning
        k.mätning?.uppmättSkrivfart = skrivfart
        k.mätning?.tänkte = tänkte
        k.tid = .now
        return k
    }

    static func sekunder(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    /// Ett felmeddelande att visa. Det innehåller aldrig nyckeln.
    static func beskriv(_ fel: Error, leverantör: Leverantör) -> String {
        if let u = fel as? URLError {
            switch u.code {
            case .cannotConnectToHost, .cannotFindHost:
                return leverantör.ärLokal ? "Ollama svarar inte. Är Ollama igång?" : "\(leverantör.kortnamn) gick inte att nå."
            case .notConnectedToInternet: return "Datorn är inte ansluten till internet."
            case .timedOut: return "Ingen svarade i tid."
            default: return u.localizedDescription
            }
        }
        return (fel as? LocalizedError)?.errorDescription ?? fel.localizedDescription
    }
}
