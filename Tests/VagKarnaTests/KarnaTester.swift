import Foundation
import Testing
@testable import VagKarna

private let lokalAdress = URL(string: "http://127.0.0.1:11434")!

@Suite("Strömtolkarna")
struct TolkTester {
    @Test("Anthropic: text, tokens och stoppskäl")
    func anthropic() throws {
        var t = AnthropicTolk()
        var h: [Strömhändelse] = []
        for rad in [
            "event: message_start",
            #"data: {"type":"message_start","message":{"usage":{"input_tokens":25,"cache_read_input_tokens":5,"output_tokens":1}}}"#,
            #"data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
            #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#,
            #"data: {"type":"ping"}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Hej"}}"#,
            #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":15}}"#,
            #"data: {"type":"message_stop"}"#,
        ] { h += try t.ta(emot: rad) }
        #expect(h.contains(.text("Hej")))
        #expect(h.contains(.tänker))
        #expect(h.contains(.användning(in: 30, ut: 15)))
        #expect(h.last == .stopp("end_turn"))
    }

    @Test("Anthropic: ett fel i strömmen blir ett fel")
    func anthropicFel() {
        var t = AnthropicTolk()
        #expect(throws: Klientfel.tjänsten("Overloaded")) {
            try t.ta(emot: #"data: {"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}"#)
        }
    }

    @Test("OpenAI-formen: text, användning och OpenRouters kostnad")
    func openai() throws {
        var t = OpenAITolk()
        var h: [Strömhändelse] = []
        for rad in [
            #"data: {"choices":[{"delta":{"role":"assistant","content":""}}]}"#,
            #"data: {"choices":[{"delta":{"reasoning":"funderar"}}]}"#,
            #"data: {"choices":[{"delta":{"content":"Svar"}}]}"#,
            #"data: {"choices":[{"delta":{},"finish_reason":"length"}]}"#,
            #"data: {"choices":[],"usage":{"prompt_tokens":100,"completion_tokens":20,"cost":0.0012}}"#,
            "data: [DONE]",
        ] { h += try t.ta(emot: rad) }
        #expect(h == [.tänker, .text("Svar"), .stopp("length"), .användning(in: 100, ut: 20), .kostnad(usd: 0.0012)])
    }

    @Test("Ollama: text, slutrad med tokens och inläsningstid")
    func ollama() throws {
        var t = OllamaTolk()
        var h: [Strömhändelse] = []
        for rad in [
            #"{"message":{"role":"assistant","content":"","thinking":"hmm"},"done":false}"#,
            #"{"message":{"role":"assistant","content":"Hej"},"done":false}"#,
            #"{"message":{"role":"assistant","content":""},"done":true,"done_reason":"stop","prompt_eval_count":5000,"eval_count":300,"load_duration":2500000000}"#,
        ] { h += try t.ta(emot: rad) }
        #expect(h == [.tänker, .text("Hej"), .användning(in: 5000, ut: 300), .laddning(sek: 2.5), .stopp("stop")])
    }

    @Test("Felmeddelanden plockas ur tjänsternas olika former")
    func felmeddelanden() {
        #expect(HTTP.felmeddelande(Data(#"{"type":"error","error":{"type":"x","message":"invalid x-api-key"}}"#.utf8)) == "invalid x-api-key")
        #expect(HTTP.felmeddelande(Data(#"{"error":"model 'x' not found"}"#.utf8)) == "model 'x' not found")
        #expect(HTTP.felmeddelande(Data(#"[{"error":{"code":400,"message":"API key not valid"}}]"#.utf8)) == "API key not valid")
    }
}

@Suite("Förfrågningarna")
struct KroppTester {
    let f = Förfrågan(modell: "m", system: "S", meddelanden: [.init(roll: .användare, text: "T")], maxTokens: 100, fönster: 32_768)

    @Test("Anthropic får system separat och ingen reservmodell")
    func anthropic() {
        let k = AnthropicKlient.kropp(f)
        #expect(k["system"] as? String == "S")
        #expect(k["stream"] as? Bool == true)
        #expect(k["fallbacks"] == nil)
        #expect(k["temperature"] == nil)
    }

    @Test("OpenAI tar max_completion_tokens, Mistral max_tokens")
    func openai() {
        let o = OpenAIKompatibelKlient.kropp(f, leverantör: .openai)
        #expect(o["max_completion_tokens"] as? Int == 100)
        #expect(o["max_tokens"] == nil)
        let m = OpenAIKompatibelKlient.kropp(f, leverantör: .mistral)
        #expect(m["max_tokens"] as? Int == 100)
        #expect((m["messages"] as? [[String: String]])?.first?["role"] == "system")
    }

    @Test("Ollama får fönstret och Gemmas inställningar")
    func ollama() {
        let vanlig = OllamaKlient.kropp(f)["options"] as? [String: Any]
        #expect(vanlig?["num_ctx"] as? Int == 32_768)
        #expect(vanlig?["temperature"] == nil)
        var g = f
        g.modell = "gemma4:26b"
        let gemma = OllamaKlient.kropp(g)["options"] as? [String: Any]
        #expect(gemma?["temperature"] as? Double == 1.0)
        #expect(gemma?["top_k"] as? Int == 64)
    }

    @Test("Modellistorna rensas från bild-, ljud- och inbäddningsmodeller")
    func modellistor() {
        let lista: [[String: Any]] = [["id": "gpt-5"], ["id": "text-embedding-3-large"], ["id": "gpt-4o-audio-preview"],
                                      ["id": "dall-e-3"], ["id": "o3"]]
        #expect(OpenAIKompatibelKlient.modeller(ur: lista, leverantör: .openai).map(\.id) == ["gpt-5", "o3"])
        let gemini: [[String: Any]] = [["id": "models/gemini-2.5-pro"], ["id": "models/text-embedding-004"]]
        #expect(OpenAIKompatibelKlient.modeller(ur: gemini, leverantör: .gemini).map(\.id) == ["gemini-2.5-pro"])
        let router: [[String: Any]] = [["id": "a/b", "pricing": ["prompt": "0.000002", "completion": "0.00001"]]]
        #expect(OpenAIKompatibelKlient.modeller(ur: router, leverantör: .openrouter).first?.pris == Pris(indata: 2, utdata: 10))
    }
}

@Suite("Körningen")
struct KorareTester {
    let känsligt = Dokument(namn: "Utredning", text: "Hemligt innehåll", känsligt: true)

    @Test("Körningen spärrar ett känsligt dokument även om planen missat det")
    func spärrIgen() async {
        let körare = Körare(inställningar: Inställningar(), nyckel: { _ in "falsk" })
        let steg = Körsteg(dokument: känsligt, modell: ModellRef(leverantör: .openai, modell: "gpt-5"), fråga: Fråga(text: "Sammanfatta"), spärrad: false)
        let k = await körare.kör(steg)
        #expect(k.läge == .spärrad)
        #expect(k.svar.isEmpty)
    }

    @Test("Fönstret sätts bara för modeller på datorn")
    func fönster() {
        let körare = Körare(inställningar: Inställningar(störstaFönster: 32_768))
        let dok = Dokument(namn: "D", text: String(repeating: "a", count: 200_000))
        let lokal = körare.förfrågan(Körsteg(dokument: dok, modell: ModellRef(leverantör: .ollama, modell: "x"), fråga: Fråga(text: "U"), spärrad: false))
        let moln = körare.förfrågan(Körsteg(dokument: dok, modell: ModellRef(leverantör: .mistral, modell: "x"), fråga: Fråga(text: "U"), spärrad: false))
        #expect(lokal.fönster == 32_768)
        #expect(moln.fönster == nil)
        #expect(lokal.meddelanden[0].text.hasSuffix("Uppdrag: U"))
    }

    @Test("Felmeddelandet innehåller aldrig nyckeln")
    func ingenNyckel() {
        let text = Körare.beskriv(Klientfel.http(status: 401, meddelande: "invalid x-api-key"), leverantör: .anthropic)
        #expect(text.contains("401"))
        #expect(!text.contains("falsk"))
    }

    @Test("Ollamas körprocesser summeras")
    func rss() {
        let ps = """
          1024 /Applications/Ollama.app/Contents/Resources/ollama serve
        2097152 /Applications/Ollama.app/Contents/Resources/ollama runner --model /x --port 5000
           512 /usr/bin/runner-annat
        """
        #expect(Minnesmätare.summeraRSS(ps) == 2097152 * 1024)
    }
}

@Suite("Vågen")
struct VagTester {
    let dok = Dokument(namn: "Rapport", text: "Text")
    let lokal = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
    let moln = ModellRef(leverantör: .anthropic, modell: "claude-opus-5-5")

    func prov(_ vikter: Vikter = Vikter()) -> Prov {
        Prov(namn: "P", dokument: [dok], modeller: [lokal, moln], körningar: [
            Körning(dokumentID: dok.id, modell: lokal, läge: .klar, svar: "a",
                    mätning: Mätning(totalSek: 40, minneGB: 18, kostnadUSD: 0),
                    bedömning: Bedömning(träffsäkerhet: 4, språk: 4, struktur: 4)),
            Körning(dokumentID: dok.id, modell: moln, läge: .klar, svar: "b",
                    mätning: Mätning(totalSek: 10, kostnadUSD: 0.05),
                    bedömning: Bedömning(träffsäkerhet: 5, språk: 5, struktur: 5, påhittat: .inget)),
        ], vikter: vikter)
    }

    @Test("Delpoängen räknas som dokumenterat")
    func delar() {
        let v = Vågen.väg(prov(), ollamaAdress: lokalAdress, datornsMinneGB: 48)
        let l = v.first { $0.modell == lokal }!
        let m = v.first { $0.modell == moln }!
        #expect(l.delar[.säkerhet] == 100)
        #expect(m.delar[.säkerhet] == 20)
        #expect(l.delar[.tid] == 25)
        #expect(m.delar[.tid] == 100)
        #expect(m.delar[.kvalitet] == 100)
        #expect(l.delar[.kvalitet] == 75)
        #expect(l.delar[.kostnad] == 100)
        #expect(l.delar[.tillgänglighet] == 100)
        #expect(m.delar[.tillgänglighet] == 70)
    }

    @Test("Säkerheten väger tungt och lyfter modellen på datorn")
    func vikter() {
        let säker = Vågen.väg(prov(Vikter(säkerhet: 100, kvalitet: 10, språk: 10, tid: 0, tillgänglighet: 0, kostnad: 0)),
                              ollamaAdress: lokalAdress, datornsMinneGB: 48)
        #expect(säker.first?.modell == lokal)
        let snabb = Vågen.väg(prov(Vikter(säkerhet: 0, kvalitet: 50, språk: 50, tid: 100, tillgänglighet: 0, kostnad: 0)),
                              ollamaAdress: lokalAdress, datornsMinneGB: 48)
        #expect(snabb.first?.modell == moln)
    }

    @Test("Ett känsligt uppdrag utesluter molnet")
    func känsligtUppdrag() {
        let v = Vågen.väg(prov(Vikter(känsligtUppdrag: true)), ollamaAdress: lokalAdress, datornsMinneGB: 48)
        #expect(v.first?.modell == lokal)
        #expect(v.last?.total == nil)
        #expect(v.last?.utesluten == "Får inte läsa känsliga dokument")
    }

    @Test("Påhittade uppgifter drar ned kvaliteten")
    func påhittat() {
        let k = Körning(dokumentID: dok.id, modell: moln, läge: .klar,
                        bedömning: Bedömning(träffsäkerhet: 5, struktur: 5, påhittat: .mycket))
        #expect(Vågen.kvalitet([k]) == 60)
    }

    @Test("Kostnaden ger poäng på logaritmisk skala")
    func kostnad() {
        #expect(Vågen.kostnadspoäng(0.0005) == 100)
        #expect(abs(Vågen.kostnadspoäng(0.01) - 66.67) < 0.01)
        #expect(Vågen.kostnadspoäng(2) == 0)
    }
}

@Suite("Samtalsunderlaget")
struct SamtalTester {
    @Test("Inget från ett känsligt dokument når samtalet")
    func ingetKänsligt() {
        let hemligt = Dokument(namn: "Utredning Anna Andersson", text: "Personnummer 19800101-1234", känsligt: true)
        let öppet = Dokument(namn: "Årsrapport", text: "Öppen text")
        let lokal = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
        let prov = Prov(namn: "P", dokument: [hemligt, öppet], modeller: [lokal], körningar: [
            Körning(dokumentID: hemligt.id, modell: lokal, läge: .klar, svar: "Anna Andersson har personnummer 19800101-1234",
                    anmärkning: "Svaret nämner Anna", mätning: Mätning(totalSek: 30),
                    bedömning: Bedömning(träffsäkerhet: 4, anteckning: "Bra om Anna")),
            Körning(dokumentID: öppet.id, modell: lokal, läge: .klar, svar: "Rapporten visar vinst",
                    mätning: Mätning(totalSek: 12), bedömning: Bedömning(språk: 3, anteckning: "Stelt")),
        ])
        let u = Samtalsunderlag.underlag(prov, ollamaAdress: lokalAdress)
        for förbjudet in ["Anna", "Andersson", "19800101", "Personnummer", "Utredning"] {
            #expect(!u.contains(förbjudet), "Underlaget innehåller «\(förbjudet)»")
        }
        #expect(u.contains("Känsligt dokument 1"))
        #expect(u.contains("träffsäkerhet 4/5"))
        #expect(u.contains("Rapporten visar vinst"))
        #expect(u.contains("Stelt"))
    }

    @Test("Långa svar förkortas synligt, inte i tysthet")
    func förkortas() {
        let d = Dokument(namn: "D", text: "x")
        let m = ModellRef(leverantör: .mistral, modell: "m")
        let prov = Prov(namn: "P", dokument: [d], modeller: [m],
                        körningar: [Körning(dokumentID: d.id, modell: m, läge: .klar, svar: String(repeating: "a", count: 1_000))])
        let u = Samtalsunderlag.underlag(prov, ollamaAdress: lokalAdress, maxTecken: 100)
        #expect(u.contains("[svaret är förkortat här]"))
    }
}

@Suite("Dokument och lagring")
struct DokumentTester {
    func tillfälligMapp() throws -> URL {
        let m = FileManager.default.temporaryDirectory.appending(path: "modellvagen-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }

    @Test("Text och RTF läses, tomrader städas")
    func läs() throws {
        let m = try tillfälligMapp()
        defer { try? FileManager.default.removeItem(at: m) }
        let txt = m.appending(path: "Anteckning.txt")
        try "Rad ett\n\n\n\nRad två  \n".write(to: txt, atomically: true, encoding: .utf8)
        let d = try Dokumentläsare.läs(txt)
        #expect(d.namn == "Anteckning")
        #expect(d.text == "Rad ett\n\nRad två")
        #expect(!d.känsligt)

        let rtf = m.appending(path: "Brev.rtf")
        let s = NSAttributedString(string: "Hej från RTF")
        let data = try s.data(from: NSRange(location: 0, length: s.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        try data.write(to: rtf)
        #expect(try Dokumentläsare.läs(rtf).text == "Hej från RTF")
    }

    @Test("Okänt format och tomt dokument ger begripliga fel")
    func fel() throws {
        let m = try tillfälligMapp()
        defer { try? FileManager.default.removeItem(at: m) }
        let tom = m.appending(path: "Tom.txt")
        try "  \n ".write(to: tom, atomically: true, encoding: .utf8)
        #expect(throws: Dokumentläsare.Fel.self) { try Dokumentläsare.läs(tom) }
        let okänd = m.appending(path: "Bild.png")
        try Data([1, 2, 3]).write(to: okänd)
        #expect(throws: Dokumentläsare.Fel.self) { try Dokumentläsare.läs(okänd) }
    }

    @Test("Ett prov sparas och läses tillbaka, bara läsbart för ägaren")
    func lagring() throws {
        let m = try tillfälligMapp()
        defer { try? FileManager.default.removeItem(at: m) }
        let lagring = Lagring(mapp: m)
        let dok = Dokument(namn: "D", text: "T", känsligt: true)
        let prov = Prov(namn: "P", dokument: [dok], modeller: [ModellRef(leverantör: .ollama, modell: "x")])
        try lagring.spara(prov)
        #expect(lagring.allaProv() == [prov])
        let fil = m.appending(path: "prov/\(prov.id.uuidString).json")
        let rättigheter = try FileManager.default.attributesOfItem(atPath: fil.path)[.posixPermissions] as? Int
        #expect(rättigheter == 0o600)
        lagring.taBort(prov.id)
        #expect(lagring.allaProv().isEmpty)

        var i = Inställningar()
        i.maxTokens = 4_000
        try lagring.spara(i)
        #expect(lagring.inställningar().maxTokens == 4_000)
    }
}
