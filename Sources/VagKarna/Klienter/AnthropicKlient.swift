import Foundation

/// Claude via Anthropics Messages API, med rå HTTP och strömning.
///
/// Ingen reservmodell (fallbacks) och inga inställningar för tänkande eller
/// effort skickas: varje modell körs som den är, så att mätningen gäller just
/// den modellen. Avböjer modellen syns det som stoppskälet «refusal».
public struct AnthropicKlient: Modellklient {
    public static let apiVersion = "2026-10-21"

    let nyckel: String
    let bas: URL

    public init(nyckel: String, bas: URL) {
        self.nyckel = nyckel
        self.bas = bas
    }

    func förfrågan(_ väg: String, kropp: Data? = nil) throws -> URLRequest {
        guard !nyckel.isEmpty else { throw Klientfel.saknarNyckel(.anthropic) }
        var r = URLRequest(url: bas.appending(path: väg))
        r.httpMethod = kropp == nil ? "GET" : "POST"
        r.setValue(nyckel, forHTTPHeaderField: "x-api-key")
        r.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.httpBody = kropp
        return r
    }

    public static func kropp(_ f: Förfrågan) -> [String: Any] {
        var k: [String: Any] = [
            "model": f.modell,
            "max_tokens": f.maxTokens,
            "stream": true,
            "messages": f.meddelanden.map { ["role": $0.roll.rawValue, "content": $0.text] },
        ]
        if !f.system.isEmpty { k["system"] = f.system }
        return k
    }

    public func ström(_ f: Förfrågan) -> AsyncThrowingStream<Strömhändelse, Error> {
        let kropp = Self.kropp(f)
        return strömma({ try förfrågan("v1/messages", kropp: try HTTP.json(kropp)) }, tolk: AnthropicTolk())
    }

    public func modeller() async throws -> [Modellinfo] {
        var r = try förfrågan("v1/models")
        r.url = r.url.flatMap { URL(string: $0.absoluteString + "?limit=100") }
        let data = try await HTTP.hämta(r)
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lista = d["data"] as? [[String: Any]] else { throw Klientfel.ogiltigtSvar }
        return lista.compactMap { m in
            guard let id = m["id"] as? String else { return nil }
            return Modellinfo(id: id, namn: m["display_name"] as? String, pris: Prislista.anthropic[id])
        }
    }
}

/// Tolkar Anthropics server-sent events. Användningen i message_delta är
/// sammanlagd, inte en ökning, så det senaste värdet gäller.
public struct AnthropicTolk: Strömtolk, Sendable {
    var tokensIn: Int?
    public init() {}

    public mutating func ta(emot rad: String) throws -> [Strömhändelse] {
        guard rad.hasPrefix("data:") else { return [] }
        let json = rad.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard let d = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let typ = d["type"] as? String else { return [] }
        switch typ {
        case "message_start":
            let msg = d["message"] as? [String: Any]
            let u = msg?["usage"] as? [String: Any]
            tokensIn = Self.indata(u)
            return tokensIn.map { [.användning(in: $0, ut: nil)] } ?? []
        case "content_block_start":
            let block = d["content_block"] as? [String: Any]
            let t = block?["type"] as? String
            return (t == "thinking" || t == "redacted_thinking") ? [.tänker] : []
        case "content_block_delta":
            let delta = d["delta"] as? [String: Any]
            switch delta?["type"] as? String {
            case "text_delta": return [.text(delta?["text"] as? String ?? "")]
            case "thinking_delta", "signature_delta": return [.tänker]
            default: return []
            }
        case "message_delta":
            var ut: [Strömhändelse] = []
            if let u = d["usage"] as? [String: Any] {
                if let i = Self.indata(u) { tokensIn = i }
                ut.append(.användning(in: tokensIn, ut: u["output_tokens"] as? Int))
            }
            if let delta = d["delta"] as? [String: Any], let skäl = delta["stop_reason"] as? String {
                ut.append(.stopp(skäl))
            }
            return ut
        case "error":
            let fel = d["error"] as? [String: Any]
            throw Klientfel.tjänsten((fel?["message"] as? String) ?? "Tjänsten avbröt svaret.")
        default:
            return []
        }
    }

    /// Indata räknas samman med cachade tokens, så att alla modeller jämförs på samma sätt.
    static func indata(_ u: [String: Any]?) -> Int? {
        guard let u, let i = u["input_tokens"] as? Int else { return nil }
        return i + (u["cache_creation_input_tokens"] as? Int ?? 0) + (u["cache_read_input_tokens"] as? Int ?? 0)
    }
}
