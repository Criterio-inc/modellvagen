import Foundation

/// Modeller på datorn via Ollama. /api/chat används i stället för det
/// OpenAI-kompatibla gränssnittet, eftersom bara /api/chat låter oss sätta
/// kontextfönstret. Utan det klipps långa dokument vid 8 192 tokens.
public struct OllamaKlient: Modellklient {
    let bas: URL

    public init(bas: URL) { self.bas = bas }

    public static func kropp(_ f: Förfrågan) -> [String: Any] {
        var meddelanden: [[String: String]] = []
        if !f.system.isEmpty { meddelanden.append(["role": "system", "content": f.system]) }
        meddelanden += f.meddelanden.map { ["role": $0.roll.rawValue, "content": $0.text] }
        var val: [String: Any] = ["num_predict": f.maxTokens]
        if let fönster = f.fönster { val["num_ctx"] = fönster }
        // Gemma ska köras med Googles inställningar. Med låg temperatur
        // fastnade gemma4:26b i upprepningar i våra prov.
        if f.modell.lowercased().contains("gemma") {
            val["temperature"] = 1.0
            val["top_p"] = 0.95
            val["top_k"] = 64
        }
        return ["model": f.modell, "messages": meddelanden, "stream": true, "options": val]
    }

    public func ström(_ f: Förfrågan) -> AsyncThrowingStream<Strömhändelse, Error> {
        let kropp = Self.kropp(f)
        let bas = bas
        return strömma({
            var r = URLRequest(url: bas.appending(path: "api/chat"))
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try HTTP.json(kropp)
            return r
        }, tolk: OllamaTolk())
    }

    public func modeller() async throws -> [Modellinfo] {
        let data = try await HTTP.hämta(URLRequest(url: bas.appending(path: "api/tags")))
        guard let d = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lista = d["models"] as? [[String: Any]] else { throw Klientfel.ogiltigtSvar }
        return lista.compactMap { m in
            guard let namn = m["name"] as? String else { return nil }
            let detaljer = m["details"] as? [String: Any]
            let delar = [detaljer?["parameter_size"] as? String, detaljer?["quantization_level"] as? String]
                .compactMap { $0 }
            let storlek = (m["size"] as? Double ?? (m["size"] as? Int).map(Double.init)).map { $0 / 1e9 }
            let moln = namn.lowercased().contains("cloud")
            return Modellinfo(id: namn, storlekGB: moln ? nil : storlek,
                              detalj: moln ? "Ollamas moln" : delar.joined(separator: " · "))
        }
        .sorted { $0.id < $1.id }
    }

    /// Sant när Ollama svarar på adressen.
    public func svarar() async -> Bool {
        var r = URLRequest(url: bas.appending(path: "api/version"))
        r.timeoutInterval = 3
        return (try? await HTTP.hämta(r)) != nil
    }

    /// Minnet modellerna tar enligt Ollama, i byte.
    public func minnePerModell() async -> [String: Double] {
        var r = URLRequest(url: bas.appending(path: "api/ps"))
        r.timeoutInterval = 3
        guard let data = try? await HTTP.hämta(r),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lista = d["models"] as? [[String: Any]] else { return [:] }
        var ut: [String: Double] = [:]
        for m in lista {
            guard let namn = m["name"] as? String else { continue }
            ut[namn] = m["size"] as? Double ?? (m["size"] as? Int).map(Double.init) ?? 0
        }
        return ut
    }
}

/// Tolkar Ollamas ström: en JSON per rad, och sist en rad med done = true och tiderna.
public struct OllamaTolk: Strömtolk, Sendable {
    public init() {}

    public mutating func ta(emot rad: String) throws -> [Strömhändelse] {
        let rad = rad.trimmingCharacters(in: .whitespaces)
        guard !rad.isEmpty,
              let d = try? JSONSerialization.jsonObject(with: Data(rad.utf8)) as? [String: Any] else { return [] }
        if let fel = d["error"] as? String { throw Klientfel.tjänsten(fel) }
        var ut: [Strömhändelse] = []
        if let m = d["message"] as? [String: Any] {
            if (m["thinking"] as? String)?.isEmpty == false { ut.append(.tänker) }
            if let text = m["content"] as? String, !text.isEmpty { ut.append(.text(text)) }
        }
        if d["done"] as? Bool == true {
            ut.append(.användning(in: d["prompt_eval_count"] as? Int, ut: d["eval_count"] as? Int))
            if let ns = d["load_duration"] as? Double ?? (d["load_duration"] as? Int).map(Double.init), ns > 0 {
                ut.append(.laddning(sek: ns / 1e9))
            }
            ut.append(.stopp(d["done_reason"] as? String ?? "stop"))
        }
        return ut
    }
}
