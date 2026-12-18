import Foundation
import Testing
@testable import VagKarna

private let lokalAdress = URL(string: "http://127.0.0.1:11434")!

@Suite("Prestandan")
struct PrestandaTester {
    let kort = Dokument(namn: "Kort", text: String(repeating: "a", count: 1_000))
    let lång = Dokument(namn: "Lång", text: String(repeating: "a", count: 50_000))
    let lokal = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
    let moln = ModellRef(leverantör: .mistral, modell: "mistral-large")

    func körning(_ d: Dokument, _ m: ModellRef, tid: Double, första: Double, omgång: Int = 1,
                 laddning: Double? = nil, läge: Körningsläge = .klar) -> Körning {
        var k = Körning(dokumentID: d.id, modell: m, läge: läge, svar: "svar",
                        mätning: Mätning(totalSek: tid, förstaOrdSek: första, laddningSek: laddning,
                                         tokensIn: 400, tokensUt: 100, minneGB: m == lokal ? 17 : nil,
                                         kostnadUSD: m == lokal ? 0 : 0.002))
        k.omgång = omgång
        return k
    }

    @Test("Spannet ger median, min, max och spridning")
    func spann() {
        let s = Spann([10, 12, 30])!
        #expect(s.median == 12)
        #expect(s.min == 10 && s.max == 30)
        #expect(abs(s.spridning! - 166.67) < 0.01)
        #expect(Spann([4])?.spridning == nil)
        #expect(Spann([]) == nil)
    }

    @Test("Upprepningar ger flera steg per par, men spärrade steg körs en gång")
    func upprepningar() {
        let känsligt = Dokument(namn: "K", text: "x", känsligt: true)
        let prov = Prov(namn: "P", dokument: [kort, känsligt], modeller: [lokal, moln])
        let steg = Körningsplan.steg(för: prov, ollamaAdress: lokalAdress, upprepningar: 3)
        #expect(steg.filter { $0.modell == lokal }.count == 6)
        #expect(steg.filter { $0.modell == moln && $0.dokument == kort }.map(\.omgång) == [1, 2, 3])
        #expect(steg.filter { $0.spärrad }.count == 1)
    }

    @Test("Sammanställningen räknar alla omgångar och visar kallstarten")
    func sammanställ() {
        let prov = Prov(namn: "P", dokument: [kort], modeller: [lokal, moln], körningar: [
            körning(kort, lokal, tid: 20, första: 6, omgång: 1, laddning: 5),
            körning(kort, lokal, tid: 12, första: 1, omgång: 2, laddning: 0.1),
            körning(kort, lokal, tid: 14, första: 1.2, omgång: 3, laddning: 0.1),
            körning(kort, moln, tid: 8, första: 0.8),
            körning(kort, moln, tid: 9, första: 0.9, läge: .fel),
        ])
        let rader = Prestanda.sammanställ(prov, ollamaAdress: lokalAdress)
        #expect(rader.first?.modell == moln)
        let l = rader.first { $0.modell == lokal }!
        #expect(l.total?.median == 14)
        #expect(l.total?.antal == 3)
        #expect(l.kallstartSek == 5)
        #expect(l.minneGB == 17)
        let m = rader.first { $0.modell == moln }!
        #expect(m.försök == 2 && m.klara == 1)
        #expect(m.lyckade == 0.5)
        #expect(m.minneGB == nil)
    }

    @Test("Skalningen ordnar dokumenten efter längd och tar medianen")
    func skalning() {
        let prov = Prov(namn: "P", dokument: [lång, kort], modeller: [lokal], körningar: [
            körning(lång, lokal, tid: 60, första: 20),
            körning(kort, lokal, tid: 10, första: 1),
            körning(kort, lokal, tid: 12, första: 1, omgång: 2),
        ])
        let p = Prestanda.skalning(prov)
        #expect(p.map(\.tecken) == [1_000, 50_000])
        #expect(p.first?.totalSek == 11)
    }

    @Test("Ollamas egen skrivfart går före den räknade")
    func skrivfart() {
        var m = Mätning(totalSek: 10, förstaOrdSek: 2, tokensUt: 400)
        #expect(m.tokensPerSek == 50)
        m.uppmättSkrivfart = 61.5
        #expect(m.tokensPerSek == 61.5)
    }

    @Test("Ollamas slutrad ger inläsnings- och skrivfart")
    func ollamaFart() throws {
        var t = OllamaTolk()
        let h = try t.ta(emot: #"{"done":true,"done_reason":"stop","prompt_eval_count":2000,"prompt_eval_duration":1000000000,"eval_count":300,"eval_duration":5000000000}"#)
        #expect(h.contains(.inläsningsfart(tokens: 2000, sek: 1)))
        #expect(h.contains(.skrivfart(tokens: 300, sek: 5)))
    }

    @Test("think skickas bara till modeller som kan tänka")
    func tänk() {
        var f = Förfrågan(modell: "gemma4:12b", system: "S", meddelanden: [.init(roll: .användare, text: "T")], maxTokens: 10)
        f.tänk = false
        #expect(OllamaKlient.kropp(f, kanTänka: true)["think"] as? Bool == false)
        #expect(OllamaKlient.kropp(f, kanTänka: false)["think"] == nil)
        f.tänk = nil
        #expect(OllamaKlient.kropp(f, kanTänka: true)["think"] == nil)
    }

    @Test("Körningen stänger av tänkandet på datorn som standard, men inte i molnet")
    func tänkStandard() {
        let körare = Körare(inställningar: Inställningar())
        let l = körare.förfrågan(Körsteg(dokument: kort, modell: lokal, fråga: Fråga(text: "U"), spärrad: false))
        let m = körare.förfrågan(Körsteg(dokument: kort, modell: moln, fråga: Fråga(text: "U"), spärrad: false))
        #expect(l.tänk == false)
        #expect(m.tänk == nil)
    }

    @Test("Provtexterna har rätt längd och är alltid desamma")
    func provtexter() {
        for längd in Provtexter.Längd.allCases {
            let a = Provtexter.dokument(längd)
            let b = Provtexter.dokument(längd)
            #expect(a.text.count == längd.rawValue)
            #expect(a.text == b.text)
            #expect(!a.känsligt)
            #expect(a.text.contains("Styrelsen beslutade"))
        }
    }

    @Test("Prestandaprofilen låter den snabbaste modellen vinna")
    func profil() {
        var prov = Prov(namn: "P", dokument: [kort], modeller: [lokal, moln], körningar: [
            körning(kort, lokal, tid: 30, första: 5),
            körning(kort, moln, tid: 6, första: 0.5),
        ])
        prov.vikter = .prestanda
        #expect(Vågen.väg(prov, ollamaAdress: lokalAdress, datornsMinneGB: 48).first?.modell == moln)
        prov.vikter = .säkerhetFörst
        #expect(Vågen.väg(prov, ollamaAdress: lokalAdress, datornsMinneGB: 48).first?.modell == lokal)
    }
}

@Suite("Spridning per dokument")
struct SpridningTester {
    @Test("Olika långa dokument ger ingen spridning, upprepningar av samma dokument gör det")
    func spridningPerDokument() {
        let m = ModellRef(leverantör: .ollama, modell: "liten")
        let kort = Dokument(namn: "kort", text: "a")
        let lång = Dokument(namn: "lång", text: String(repeating: "a", count: 1000))
        var prov = Prov(namn: "p")
        prov.dokument = [kort, lång]
        prov.modeller = [m]
        func körning(_ d: Dokument, _ sek: Double) -> Körning {
            var k = Körning(dokumentID: d.id, modell: m)
            k.läge = .klar
            k.mätning = Mätning(totalSek: sek)
            return k
        }
        prov.körningar = [körning(kort, 2), körning(lång, 60)]
        let enGång = Prestanda.sammanställ(prov, ollamaAdress: URL(string: "http://127.0.0.1:11434")!)
        #expect(enGång[0].spridning == nil)

        prov.körningar += [körning(kort, 3), körning(lång, 66)]
        let tvåGånger = Prestanda.sammanställ(prov, ollamaAdress: URL(string: "http://127.0.0.1:11434")!)
        // Kort: (3-2)/2,5 = 40 %. Lång: (66-60)/63 ≈ 9,5 %. Medianen av två är snittet.
        let s = tvåGånger[0].spridning!
        #expect(abs(s - (40 + 600.0 / 63) / 2) < 0.01)
    }
}
