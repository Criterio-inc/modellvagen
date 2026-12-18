import Foundation

/// OpenAI, Google Gemini, Mistral och OpenRouter, via det OpenAI-kompatibla
/// gränssnittet /chat/completions som alla fyra har.
public struct OpenAIKompatibelKlient: Modellklient {
    let leverantör: Leverantör
    let nyckel: String
    let bas: URL

    public init(leverantör: Leverantör, nyckel: String, bas: URL) {
        self.leverantör = leverantör
        self.nyckel = nyckel
        self.bas = bas
    }

    func förfrågan(_ väg: String, kropp: Data? = nil) throws -> URLRequest {
        guard !nyckel.isEmpty else { throw Klientfel.saknarNyckel(leverantör) }
        var r = URLRequest(url: bas.appending(path: väg))
        r.httpMethod = kropp == nil ? "GET" : "POST"
        r.setValue("Bearer \(nyckel)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if leverantör == .openrouter {
            // OpenRouter visar appens namn i sin statistik. Ingen annan uppgift skickas.
            r.setValue("Modellvagen", forHTTPHeaderField: "X-Title")
        }
        r.httpBody = kropp
        return r
    }

    public static func kropp(_ f: Förfrågan, leverantör: Leverantör) -> [String: Any] {
        var meddelanden: [[String: String]] = []
        if !f.system.isEmpty { meddelanden.append(["role": "system", "content": f.system]) }
        meddelanden += f.meddelanden.map { ["role": $0.roll.rawValue, "content": $0.text] }
        var k: [String: Any] = [
            "model": f.modell,
            "messages": meddelanden,
            "stream": true,
        ]
        switch leverantör {
        case .openai:
            // OpenAI:s nyare modeller tar bara max_completion_tokens.
            k["max_completion_tokens"] = f.maxTokens
            k["stream_options"] = ["include_usage": true]
        case .openrouter:
            k["max_tokens"] = f.maxTokens
            k["stream_options"] = ["include_usage": true]
            k["usage"] = ["include": true]
        case .gemini:
            k["max_tokens"] = f.maxTokens
            k["stream_options"] = ["include_usage": true]
        default:
            k["max_tokens"] = f.maxTokens
        }
        return k
    }

    public func ström(_ f: Förfrågan) -> AsyncThrowingStream<Strömhändelse, Error> {
        let kropp = Self.kropp(f, leverantör: leverantör)
        return strömma({ try förfrågan("chat/completions", kropp: try HTTP.json(kropp)) }, tolk: OpenAITolk())
    }

    public func modeller() async throws -> [Modellinfo] {
        let data = try await HTTP.hämta(try förfrågan("models"))
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lista = d["data"] as? [[String: Any]] else { throw Klientfel.ogiltigtSvar }
        return Self.modeller(ur: lista, leverantör: leverantör)
    }

    /// Bara modeller som skriver text. Listorna innehåller också modeller för
    /// bild, ljud och inbäddningar.
    static func modeller(ur lista: [[String: Any]], leverantör: Leverantör) -> [Modellinfo] {
        let bort = ["embed", "tts", "whisper", "audio", "realtime", "transcribe", "image", "dall-e",
                    "moderation", "imagen", "aqa", "veo", "search", "davinci", "babbage", "ocr"]
        return lista.compactMap { m -> Modellinfo? in
            guard var id = m["id"] as? String else { return nil }
            if id.hasPrefix("models/") { id.removeFirst(7) }
            let liten = id.lowercased()
            if bort.contains(where: liten.contains) { return nil }
            switch leverantör {
            case .openai:
                guard liten.hasPrefix("gpt-") || liten.hasPrefix("o1") || liten.hasPrefix("o3")
                        || liten.hasPrefix("o4") || liten.hasPrefix("chatgpt") else { return nil }
            case .gemini:
                guard liten.contains("gemini") || liten.contains("gemma") else { return nil }
            case .mistral:
                if let f = m["capabilities"] as? [String: Any], f["completion_chat"] as? Bool == false { return nil }
            default: break
            }
            var pris: Pris?
            if let p = m["pricing"] as? [String: Any],
               let i = Double(p["prompt"] as? String ?? ""), let u = Double(p["completion"] as? String ?? ""),
               i >= 0, u >= 0 {
                pris = Pris(indata: i * 1_000_000, utdata: u * 1_000_000)
            }
            let fönster = (m["context_length"] as? Int).map { "\($0 / 1000)k fönster" }
            return Modellinfo(id: id, namn: m["name"] as? String ?? m["display_name"] as? String,
                              detalj: fönster, pris: pris)
        }
        .sorted { $0.id < $1.id }
    }
}

/// Tolkar OpenAI-formens ström: «data: {...}» och sist «data: [DONE]».
public struct OpenAITolk: Strömtolk, Sendable {
    public init() {}

    public mutating func ta(emot rad: String) throws -> [Strömhändelse] {
        guard rad.hasPrefix("data:") else { return [] }
        let json = rad.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard json != "[DONE]",
              let d = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return [] }
        if let fel = d["error"] as? [String: Any] {
            throw Klientfel.tjänsten((fel["message"] as? String) ?? "Tjänsten avbröt svaret.")
        }
        var ut: [Strömhändelse] = []
        if let val = (d["choices"] as? [[String: Any]])?.first {
            let delta = val["delta"] as? [String: Any]
            if let text = delta?["content"] as? String, !text.isEmpty { ut.append(.text(text)) }
            if (delta?["reasoning"] as? String)?.isEmpty == false
                || (delta?["reasoning_content"] as? String)?.isEmpty == false { ut.append(.tänker) }
            if let skäl = val["finish_reason"] as? String { ut.append(.stopp(skäl)) }
        }
        if let u = d["usage"] as? [String: Any] {
            ut.append(.användning(in: u["prompt_tokens"] as? Int, ut: u["completion_tokens"] as? Int))
            if let c = u["cost"] as? Double { ut.append(.kostnad(usd: c)) }
        }
        return ut
    }
}
