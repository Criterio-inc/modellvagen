import Foundation
import Testing
@testable import VagKarna

/// Prov mot en riktig Ollama på datorn. Körs bara med MODELLVAGEN_LIVE=1
/// och MODELLVAGEN_LIVE_MODELL=<modell>, eftersom det tar tid och kräver Ollama.
@Suite("Live mot Ollama", .enabled(if: ProcessInfo.processInfo.environment["MODELLVAGEN_LIVE"] == "1"))
struct LiveProv {
    @Test("En kort analys mäts från början till slut")
    func ollama() async throws {
        let modell = ProcessInfo.processInfo.environment["MODELLVAGEN_LIVE_MODELL"] ?? "gemma4:12b"
        let körare = Körare(inställningar: Inställningar(maxTokens: 300))
        let dok = Dokument(namn: "Mötesanteckning", text: "Styrgruppen beslutade den 3 mars att införa en ny e-tjänst. Eva ansvarar för upphandlingen, som ska vara klar i juni.")
        let steg = Körsteg(dokument: dok, modell: ModellRef(leverantör: .ollama, modell: modell), fråga: Fråga(text: "Lista beslut, ansvariga och datum i en kort punktlista."), spärrad: false)
        let k = await körare.kör(steg)
        print("LÄGE:", k.läge, "FEL:", k.fel ?? "-", "ANM:", k.anmärkning ?? "-")
        print("MÄTNING:", k.mätning.map(Samtalsunderlag.mätrad) ?? "-")
        print("SVAR:", k.svar)
        print("FART: in", k.mätning?.inläsningPerSek ?? -1, "ut", k.mätning?.uppmättSkrivfart ?? -1, "tänkte", k.mätning?.tänkte ?? false)
        #expect(k.läge == .klar)
        #expect(k.mätning?.förstaOrdSek != nil)
        #expect(k.mätning?.tokensUt ?? 0 > 0)
        #expect(k.mätning?.uppskattat == false)
        #expect(k.mätning?.minneGB ?? 0 > 1)
        #expect(k.mätning?.uppmättSkrivfart ?? 0 > 1)
        #expect(k.mätning?.tänkte == false)
        let lista = try await OllamaKlient(bas: Leverantör.ollama.standardadress).modeller()
        #expect(!lista.contains { $0.id.contains("embed") })
        print("MODELLER:", lista.map(\.id))
    }
}
