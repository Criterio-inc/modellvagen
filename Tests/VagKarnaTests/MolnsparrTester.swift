import Foundation
import Testing
@testable import VagKarna

private let lokalAdress = URL(string: "http://127.0.0.1:11434")!

@Suite("Molnspärren")
struct MolnsparrTester {
    let känsligt = Dokument(namn: "Protokoll", text: "Hemligt", känsligt: true)
    let öppet = Dokument(namn: "Rapport", text: "Öppet")

    @Test("Ett känsligt dokument når bara modeller på datorn")
    func känsligtBaraLokalt() {
        let lokal = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
        let moln = ModellRef(leverantör: .anthropic, modell: "claude-opus-5-5")
        #expect(Molnspärr.fårLäsa(känsligt, lokal, ollamaAdress: lokalAdress))
        #expect(!Molnspärr.fårLäsa(känsligt, moln, ollamaAdress: lokalAdress))
        #expect(Molnspärr.fårLäsa(öppet, moln, ollamaAdress: lokalAdress))
    }

    @Test("Alla molntjänster spärras", arguments: Leverantör.allCases.filter { !$0.ärLokal })
    func allaMolntjänster(_ l: Leverantör) {
        #expect(!Molnspärr.fårLäsa(känsligt, ModellRef(leverantör: l, modell: "x"), ollamaAdress: lokalAdress))
    }

    @Test("Ollamas molnmodeller räknas inte som lokala")
    func ollamaMoln() {
        let m = ModellRef(leverantör: .ollama, modell: "gpt-oss:120b-cloud")
        #expect(!m.körsLokalt(ollamaAdress: lokalAdress))
        #expect(!Molnspärr.fårLäsa(känsligt, m, ollamaAdress: lokalAdress))
    }

    @Test("Ollama på en annan dator räknas inte som lokal")
    func ollamaAnnanDator() {
        let m = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
        #expect(!m.körsLokalt(ollamaAdress: URL(string: "http://192.168.1.20:11434")!))
        #expect(m.körsLokalt(ollamaAdress: URL(string: "http://localhost:11434")!))
        #expect(m.körsLokalt(ollamaAdress: URL(string: "http://[::1]:11434")!))
    }

    @Test("Körningsplanen märker spärrade steg och tar molnet först")
    func plan() {
        let lokal = ModellRef(leverantör: .ollama, modell: "gemma4:26b")
        let moln = ModellRef(leverantör: .mistral, modell: "mistral-large-latest")
        let prov = Prov(namn: "P", dokument: [känsligt, öppet], modeller: [lokal, moln])
        let steg = Körningsplan.steg(för: prov, ollamaAdress: lokalAdress)
        #expect(steg.count == 4)
        #expect(steg.first?.modell == moln)
        #expect(steg.filter(\.spärrad).count == 1)
        #expect(steg.first { $0.spärrad }?.dokument.id == känsligt.id)
    }
}

@Suite("Mått och priser")
struct MattTester {
    @Test("Fönstret växer med dokumentet")
    func fönster() {
        #expect(Tokens.fönster(tecken: 1_000) == 8_192)
        #expect(Tokens.fönster(tecken: 56_465) == 32_768)
        #expect(Tokens.fönster(tecken: 10_000_000) == 131_072)
    }

    @Test("Uppskattade tokens följer 2,5 tecken per token")
    func uppskattning() {
        #expect(Tokens.uppskatta(String(repeating: "a", count: 250)) == 100)
    }

    @Test("Tokens per sekund räknas från första ordet")
    func hastighet() {
        let m = Mätning(totalSek: 12, förstaOrdSek: 2, tokensUt: 500)
        #expect(m.tokensPerSek == 50)
        #expect(Mätning(totalSek: 1, tokensUt: 0).tokensPerSek == nil)
    }

    @Test("Kostnaden räknas per miljon tokens")
    func kostnad() {
        let p = Pris(indata: 4, utdata: 20)
        #expect(abs(p.kostnad(tokensIn: 10_000, tokensUt: 1_000) - 0.06) < 1e-9)
    }

    @Test("Eget pris går före det inbyggda")
    func egetPris() {
        let m = ModellRef(leverantör: .anthropic, modell: "claude-opus-5-5")
        #expect(Prislista.pris(för: m, egna: [:]) == Pris(indata: 4, utdata: 20))
        #expect(Prislista.pris(för: m, egna: [m.id: Pris(indata: 1, utdata: 2)]) == Pris(indata: 1, utdata: 2))
        #expect(Prislista.pris(för: ModellRef(leverantör: .mistral, modell: "x"), egna: [:]) == nil)
    }

    @Test("Blindordningen är stabil och blandar")
    func blind() {
        let saker = Array(0..<6)
        let a = Blindordning.ordning(saker, frö: "prov-1/dok-1")
        #expect(a == Blindordning.ordning(saker, frö: "prov-1/dok-1"))
        #expect(a.sorted() == saker)
        #expect(Blindordning.bokstav(0) == "A")
        #expect(Blindordning.bokstav(26) == "27")
    }
}
