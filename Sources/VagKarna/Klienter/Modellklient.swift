import Foundation

/// Det som skickas till en modell: en systemtext och ett samtal.
public struct Förfrågan: Sendable, Hashable {
    public struct Meddelande: Sendable, Hashable {
        public enum Roll: String, Sendable { case användare = "user", assistent = "assistant" }
        public var roll: Roll
        public var text: String
        public init(roll: Roll, text: String) {
            self.roll = roll
            self.text = text
        }
    }

    public var modell: String
    public var system: String
    public var meddelanden: [Meddelande]
    public var maxTokens: Int
    /// Kontextfönstret för en modell på datorn. Molntjänsterna väljer själva.
    public var fönster: Int?
    /// Om en modell på datorn ska tänka före svaret. nil låter modellen välja.
    public var tänk: Bool?

    public init(modell: String, system: String, meddelanden: [Meddelande], maxTokens: Int,
                fönster: Int? = nil, tänk: Bool? = nil) {
        self.modell = modell
        self.system = system
        self.meddelanden = meddelanden
        self.maxTokens = maxTokens
        self.fönster = fönster
        self.tänk = tänk
    }

    /// Antal tecken som skickas, för att räkna ut fönstret.
    public var tecken: Int { system.count + meddelanden.reduce(0) { $0 + $1.text.count } }
}

/// Det en ström från en modell kan ge.
public enum Strömhändelse: Sendable, Equatable {
    /// En bit av svaret.
    case text(String)
    /// Modellen tänker. Räknas inte som första ordet.
    case tänker
    /// Tokens hittills. Ett nil-värde betyder att just det inte angavs.
    case användning(in: Int?, ut: Int?)
    /// Tiden det tog att läsa in modellen i minnet (Ollama).
    case laddning(sek: Double)
    /// Kostnaden som tjänsten själv angav (OpenRouter).
    case kostnad(usd: Double)
    /// Varför modellen slutade: end_turn, stop, length, max_tokens, refusal …
    case stopp(String)
    /// Hur fort dokumentet lästes in, mätt av Ollama.
    case inläsningsfart(tokens: Int, sek: Double)
    /// Hur fort svaret skrevs, mätt av Ollama utan omkostnader runt omkring.
    case skrivfart(tokens: Int, sek: Double)
}

public enum Klientfel: LocalizedError, Equatable {
    case saknarNyckel(Leverantör)
    case http(status: Int, meddelande: String)
    case tjänsten(String)
    case ogiltigtSvar

    public var errorDescription: String? {
        switch self {
        case .saknarNyckel(let l): "Det finns ingen nyckel för \(l.kortnamn). Lägg in den i Inställningar."
        case .http(let status, let meddelande):
            switch status {
            case 401, 403: "Tjänsten godtog inte nyckeln (\(status)). \(meddelande)"
            case 404: "Modellen eller adressen finns inte (404). \(meddelande)"
            case 429: "För många anrop just nu (429). Vänta en stund och kör igen. \(meddelande)"
            case 500...599: "Tjänsten svarade med ett fel (\(status)). \(meddelande)"
            default: "Tjänsten svarade \(status). \(meddelande)"
            }
        case .tjänsten(let m): m
        case .ogiltigtSvar: "Svaret från tjänsten gick inte att läsa."
        }
    }
}

/// En modell som en tjänst erbjuder.
public struct Modellinfo: Sendable, Hashable, Identifiable {
    public var id: String
    public var namn: String
    /// Storleken på disken, för modeller på datorn.
    public var storlekGB: Double?
    public var detalj: String?
    public var pris: Pris?

    public init(id: String, namn: String? = nil, storlekGB: Double? = nil, detalj: String? = nil, pris: Pris? = nil) {
        self.id = id
        self.namn = namn ?? id
        self.storlekGB = storlekGB
        self.detalj = detalj
        self.pris = pris
    }
}

public protocol Modellklient: Sendable {
    func ström(_ f: Förfrågan) -> AsyncThrowingStream<Strömhändelse, Error>
    func modeller() async throws -> [Modellinfo]
}

public enum Klienter {
    /// Klienten för en leverantör. Nyckeln läses ur nyckelringen av den som anropar.
    public static func klient(för l: Leverantör, nyckel: String?, ollamaAdress: URL) -> Modellklient {
        switch l {
        case .anthropic: AnthropicKlient(nyckel: nyckel ?? "", bas: l.standardadress)
        case .ollama: OllamaKlient(bas: ollamaAdress)
        case .openai, .gemini, .mistral, .openrouter: OpenAIKompatibelKlient(leverantör: l, nyckel: nyckel ?? "", bas: l.standardadress)
        }
    }
}

// MARK: - Gemensamt för HTTP

enum HTTP {
    static let session: URLSession = {
        let k = URLSessionConfiguration.ephemeral
        // En modell på datorn kan läsa ett långt dokument i flera minuter
        // innan första ordet kommer.
        k.timeoutIntervalForRequest = 900
        k.timeoutIntervalForResource = 3_600
        k.urlCache = nil
        return URLSession(configuration: k)
    }()

    static func json(_ objekt: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: objekt, options: [.sortedKeys])
    }

    /// Läser en ström rad för rad och kastar ett begripligt fel vid fel status.
    static func rader(_ förfrågan: URLRequest) async throws -> URLSession.AsyncBytes {
        let (bytes, svar) = try await session.bytes(for: förfrågan)
        guard let http = svar as? HTTPURLResponse else { throw Klientfel.ogiltigtSvar }
        guard (200..<300).contains(http.statusCode) else {
            var data = Data()
            for try await b in bytes {
                data.append(b)
                if data.count > 16_384 { break }
            }
            throw Klientfel.http(status: http.statusCode, meddelande: felmeddelande(data))
        }
        return bytes
    }

    static func hämta(_ förfrågan: URLRequest) async throws -> Data {
        let (data, svar) = try await session.data(for: förfrågan)
        guard let http = svar as? HTTPURLResponse else { throw Klientfel.ogiltigtSvar }
        guard (200..<300).contains(http.statusCode) else {
            throw Klientfel.http(status: http.statusCode, meddelande: felmeddelande(data))
        }
        return data
    }

    /// Plockar ut felmeddelandet ur tjänstens svar, oavsett form.
    static func felmeddelande(_ data: Data) -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else {
            return String(decoding: data.prefix(300), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let d = obj as? [String: Any] {
            if let fel = d["error"] as? [String: Any], let m = fel["message"] as? String { return m }
            if let m = d["error"] as? String { return m }
            if let m = d["message"] as? String { return m }
            if let m = d["detail"] as? String { return m }
        }
        if let lista = obj as? [[String: Any]], let fel = lista.first?["error"] as? [String: Any],
           let m = fel["message"] as? String { return m }
        return ""
    }
}

/// Tolkar rader i en ström. Varje tjänst har sin form.
public protocol Strömtolk {
    mutating func ta(emot rad: String) throws -> [Strömhändelse]
}

extension Modellklient {
    /// Kör en tolk över rader från en förfrågan och lämnar händelserna vidare.
    func strömma<T: Strömtolk & Sendable>(_ förfrågan: @escaping @Sendable () async throws -> URLRequest,
                                         tolk: T) -> AsyncThrowingStream<Strömhändelse, Error> {
        AsyncThrowingStream { fortsättning in
            let uppgift = Task {
                do {
                    var tolk = tolk
                    let bytes = try await HTTP.rader(try await förfrågan())
                    for try await rad in bytes.lines {
                        try Task.checkCancellation()
                        for h in try tolk.ta(emot: rad) { fortsättning.yield(h) }
                    }
                    fortsättning.finish()
                } catch {
                    fortsättning.finish(throwing: error)
                }
            }
            fortsättning.onTermination = { _ in uppgift.cancel() }
        }
    }
}
