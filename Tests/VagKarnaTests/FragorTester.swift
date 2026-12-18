import Foundation
import Testing
@testable import VagKarna

@Suite("Flera frågor i samma prov")
struct FragorTester {
    let lokal = URL(string: "http://127.0.0.1:11434")!
    let påDatorn = ModellRef(leverantör: .ollama, modell: "liten")
    let iMolnet = ModellRef(leverantör: .openai, modell: "gpt-5")

    @Test("Ett äldre prov med ett uppdrag får det som fråga 1, och alla svar hör dit")
    func flyttAvÄldreProv() throws {
        let dok = UUID(), prov = UUID(), körning = UUID()
        let json = """
        {"id":"\(prov)","namn":"Gammalt","uppdrag":"Lista besluten","skapad":0,
         "dokument":[{"id":"\(dok)","namn":"a","text":"x","känsligt":false,"tillagd":0}],
         "modeller":[{"leverantör":"ollama","modell":"liten"}],
         "körningar":[{"id":"\(körning)","dokumentID":"\(dok)","modell":{"leverantör":"ollama","modell":"liten"},
                       "läge":"klar","svar":"ok","bedömning":{"anteckning":""},"tid":0}],
         "vikter":{"säkerhet":90,"kvalitet":80,"språk":70,"tid":45,"tillgänglighet":40,"kostnad":20,"känsligtUppdrag":false},
         "samtal":[]}
        """
        let p = try JSONDecoder().decode(Prov.self, from: Data(json.utf8))
        #expect(p.frågor.map(\.text) == ["Lista besluten"])
        #expect(p.körningar[0].frågaID == p.frågor[0].id)
        #expect(p.körning(dokument: dok, modell: påDatorn, fråga: p.frågor[0].id)?.svar == "ok")

        // Och tillbaka igen utan att något försvinner.
        let igen = try JSONDecoder().decode(Prov.self, from: JSONEncoder().encode(p))
        #expect(igen == p)
    }

    @Test("Varje fråga blir ett eget steg, och molnspärren gäller för varje fråga")
    func stegPerFråga() {
        let öppet = Dokument(namn: "öppet", text: "a")
        let känsligt = Dokument(namn: "känsligt", text: "b", känsligt: true)
        let f1 = Fråga(text: "Vilka beslut?"), f2 = Fråga(text: "Vilka risker?")
        let p = Prov(namn: "p", frågor: [f1, f2], dokument: [öppet, känsligt], modeller: [påDatorn, iMolnet])
        let steg = Körningsplan.steg(för: p, ollamaAdress: lokal)
        #expect(steg.count == 8)
        let moln = steg.filter { $0.modell == iMolnet }
        #expect(moln.filter(\.spärrad).map(\.fråga) == [f1, f2])
        #expect(moln.filter(\.spärrad).allSatisfy { $0.dokument == känsligt })
        #expect(steg.filter { $0.modell == påDatorn }.allSatisfy { !$0.spärrad })

        let bara = Körningsplan.steg(för: p, ollamaAdress: lokal, baraFrågor: [f2.id])
        #expect(bara.count == 4 && bara.allSatisfy { $0.fråga == f2 })
    }

    @Test("Svaren hålls isär per fråga, och en omkörning rör bara sin fråga")
    func svarPerFråga() {
        let d = Dokument(namn: "d", text: "x")
        let f1 = Fråga(text: "1"), f2 = Fråga(text: "2")
        var p = Prov(namn: "p", frågor: [f1, f2], dokument: [d], modeller: [påDatorn])
        p.körningar = [
            Körning(dokumentID: d.id, modell: påDatorn, frågaID: f1.id, läge: .klar, svar: "svar 1"),
            Körning(dokumentID: d.id, modell: påDatorn, frågaID: f2.id, läge: .klar, svar: "svar 2"),
        ]
        #expect(p.körning(dokument: d.id, modell: påDatorn, fråga: f1.id)?.svar == "svar 1")
        #expect(p.körning(dokument: d.id, modell: påDatorn, fråga: f2.id)?.svar == "svar 2")
        #expect(p.körningar(för: påDatorn).count == 2)

        p.rensa(Körningsplan.steg(för: p, ollamaAdress: lokal, baraFrågor: [f2.id]))
        #expect(p.körningar.map(\.svar) == ["svar 1"])
    }

    @Test("Köraren märker svaret med frågan och dess lydelse")
    func köraren() async {
        let känsligt = Dokument(namn: "k", text: "hemligt", känsligt: true)
        let f = Fråga(text: "Vilka risker?")
        let körare = Körare(inställningar: Inställningar(), nyckel: { _ in nil })
        let k = await körare.kör(Körsteg(dokument: känsligt, modell: iMolnet, fråga: f, spärrad: false))
        #expect(k.läge == .spärrad)
        #expect(k.frågaID == f.id && k.frågetext == "Vilka risker?")
        let förfrågan = körare.förfrågan(Körsteg(dokument: Dokument(namn: "d", text: "x"), modell: påDatorn, fråga: f, spärrad: false))
        #expect(förfrågan.meddelanden[0].text.hasSuffix("Uppdrag: Vilka risker?"))
    }

    @Test("Samtalet ser alla frågor men inget svar på känsliga dokument")
    func samtalet() {
        let öppet = Dokument(namn: "öppet", text: "a")
        let känsligt = Dokument(namn: "känsligt", text: "b", känsligt: true)
        let f1 = Fråga(text: "Vilka beslut?"), f2 = Fråga(text: "Vilka risker?")
        var p = Prov(namn: "p", frågor: [f1, f2], dokument: [öppet, känsligt], modeller: [påDatorn])
        p.körningar = [
            Körning(dokumentID: öppet.id, modell: påDatorn, frågaID: f2.id, läge: .klar, svar: "ÖPPET SVAR"),
            Körning(dokumentID: känsligt.id, modell: påDatorn, frågaID: f2.id, läge: .klar, svar: "HEMLIGT SVAR"),
        ]
        let t = Samtalsunderlag.underlag(p, ollamaAdress: lokal)
        #expect(t.contains("1. Vilka beslut?") && t.contains("2. Vilka risker?"))
        #expect(t.contains("ÖPPET SVAR") && t.contains(", fråga 2"))
        #expect(!t.contains("HEMLIGT SVAR"))
    }
}
