import SwiftUI
import VagKarna

/// En ruta i resultatet: ett dokument och en modell.
struct Cellval: Hashable {
    var dokument: UUID
    var modell: ModellRef
}

/// Läget medan ett prov körs.
struct Körstatus: Equatable {
    var steg: [Körsteg]
    var index: Int
    var stegID = UUID()
    var text = ""
    var förbereder = false

    var nuvarande: Körsteg { steg[index] }
    var kvar: ArraySlice<Körsteg> { steg[(index + 1)...] }
}

/// Appens tillstånd: proven, inställningarna, en pågående körning och samtalet.
@MainActor @Observable
final class Arkiv {
    var prov: [Prov]
    var valtID: UUID?
    var inställningar: Inställningar { didSet { try? lagring.spara(inställningar) } }
    var status: Körstatus?
    var samtalSvarar = false
    var samtalText = ""
    var meddelande: String?
    var valdCell: Cellval?
    var visaFilväljare = false
    var visaModellväljare = false

    @ObservationIgnored let lagring: Lagring
    @ObservationIgnored private var körUppgift: Task<Void, Never>?
    @ObservationIgnored private var samtalsUppgift: Task<Void, Never>?

    init(lagring: Lagring = Lagring()) {
        self.lagring = lagring
        self.inställningar = lagring.inställningar()
        var alla = lagring.allaProv()
        if alla.isEmpty {
            let första = Prov(namn: "Mitt första prov")
            try? lagring.spara(första)
            alla = [första]
        }
        // En körning som avbröts när appen stängdes ska inte se ut att pågå.
        for i in alla.indices {
            for j in alla[i].körningar.indices where alla[i].körningar[j].läge == .pågår {
                alla[i].körningar[j].läge = .avbruten
            }
        }
        prov = alla
        valtID = alla.first?.id
    }

    var valt: Prov? { prov.first { $0.id == valtID } }
    var körs: Bool { status != nil }

    /// Ändrar det valda provet och sparar det.
    func ändra(_ ändring: (inout Prov) -> Void) {
        guard let i = prov.firstIndex(where: { $0.id == valtID }) else { return }
        ändring(&prov[i])
        spara(prov[i])
    }

    private func spara(_ p: Prov) {
        do { try lagring.spara(p) } catch { meddelande = "Provet gick inte att spara: \(error.localizedDescription)" }
    }

    // MARK: Prov

    func nyttProv() {
        let p = Prov(namn: "Prov \(prov.count + 1)", uppdrag: valt?.uppdrag ?? Prov.standarduppdrag,
                     modeller: valt?.modeller ?? [], vikter: valt?.vikter ?? Vikter())
        prov.insert(p, at: 0)
        spara(p)
        valtID = p.id
        valdCell = nil
    }

    func taBortProv(_ id: UUID) {
        guard !körs || id != valtID else { return }
        lagring.taBort(id)
        prov.removeAll { $0.id == id }
        if prov.isEmpty { nyttProv() }
        if valtID == id { valtID = prov.first?.id }
    }

    // MARK: Dokument

    func läggTill(filer: [URL]) {
        var fel: [String] = []
        var nya: [Dokument] = []
        for url in filer {
            let åtkomst = url.startAccessingSecurityScopedResource()
            defer { if åtkomst { url.stopAccessingSecurityScopedResource() } }
            do { nya.append(try Dokumentläsare.läs(url)) } catch {
                fel.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        if !nya.isEmpty { ändra { $0.dokument += nya } }
        if !fel.isEmpty { meddelande = fel.joined(separator: "\n") }
    }

    func läggTillProvtexter() {
        ändra { p in
            for längd in Provtexter.Längd.allCases where !p.dokument.contains(where: { $0.namn == längd.namn }) {
                p.dokument.append(Provtexter.dokument(längd))
            }
        }
    }

    func växlaKänsligt(_ id: UUID) {
        ändra { p in
            guard let i = p.dokument.firstIndex(where: { $0.id == id }) else { return }
            p.dokument[i].känsligt.toggle()
        }
    }

    func taBortDokument(_ id: UUID) {
        ändra { p in
            p.dokument.removeAll { $0.id == id }
            p.körningar.removeAll { $0.dokumentID == id }
        }
    }

    // MARK: Modeller

    func läggTill(_ m: ModellRef) {
        ändra { p in if !p.modeller.contains(m) { p.modeller.append(m) } }
        if inställningar.samtalsmodell == nil { inställningar.samtalsmodell = m }
    }

    func taBortModell(_ m: ModellRef) {
        ändra { p in
            p.modeller.removeAll { $0 == m }
            p.körningar.removeAll { $0.modell == m }
        }
    }

    // MARK: Körning

    /// Kör provet, eller bara en del av det. Tidigare svar och betyg för de
    /// par som körs ersätts.
    func kör(modeller: Set<ModellRef>? = nil, dokument: Set<UUID>? = nil) {
        guard !körs, let p = valt else { return }
        let steg = Körningsplan.steg(för: p, ollamaAdress: inställningar.ollamaAdress,
                                     upprepningar: inställningar.upprepningar, bara: modeller, baraDokument: dokument)
        guard !steg.isEmpty else {
            meddelande = "Lägg till minst ett dokument och en modell först."
            return
        }
        ändra { $0.rensa(dokument: Set(steg.map(\.dokument.id)), modeller: Set(steg.map(\.modell))) }
        valdCell = nil
        let körare = Körare(inställningar: inställningar)
        let uppdrag = p.uppdrag
        let provID = p.id
        status = Körstatus(steg: steg, index: 0)

        körUppgift = Task { [weak self] in
            for (i, s) in steg.enumerated() {
                guard !Task.isCancelled, let self else { break }
                self.status?.index = i
                self.status?.stegID = UUID()
                self.status?.text = ""
                self.status?.förbereder = true
                await körare.förbered(s, efter: i > 0 ? steg[i - 1] : nil)
                self.status?.förbereder = false
                let stegID = self.status?.stegID
                let k = await körare.kör(s, uppdrag: uppdrag) { [weak self] text in
                    Task { @MainActor in
                        if self?.status?.stegID == stegID { self?.status?.text = text }
                    }
                }
                self.lägg(k, i: provID)
                if k.läge == .avbruten || Task.isCancelled { break }
            }
            self?.status = nil
            self?.körUppgift = nil
        }
    }

    func avbryt() { körUppgift?.cancel() }

    private func lägg(_ k: Körning, i provID: UUID) {
        guard let i = prov.firstIndex(where: { $0.id == provID }) else { return }
        prov[i].körningar.append(k)
        spara(prov[i])
    }

    func bedöm(_ körningID: UUID, _ ändring: (inout Bedömning) -> Void) {
        ändra { p in
            guard let i = p.körningar.firstIndex(where: { $0.id == körningID }) else { return }
            ändring(&p.körningar[i].bedömning)
        }
    }

    // MARK: Samtal

    /// Modellen som svarar i samtalet: den valda, annars första modellen i provet.
    var samtalsmodell: ModellRef? { inställningar.samtalsmodell ?? valt?.modeller.first }

    func fråga(_ fråga: String) {
        let text = fråga.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !samtalSvarar, let p = valt else { return }
        guard let modell = samtalsmodell else {
            meddelande = "Välj en modell för samtalet först."
            return
        }
        ändra { $0.samtal.append(Samtalsrad(roll: .du, text: text)) }
        // De senaste raderna, och samtalet måste börja med en fråga.
        let historik = (valt?.samtal ?? []).suffix(20)
            .drop { $0.roll == .vågen }
            .filter { !$0.text.isEmpty }
            .map { Förfrågan.Meddelande(roll: $0.roll == .du ? .användare : .assistent, text: $0.text) }
        // Underlaget tar aldrig med något från känsliga dokument. Det gäller
        // oavsett vilken modell som svarar.
        let system = Samtalsunderlag.system + "\n\n" + Samtalsunderlag.underlag(p, ollamaAdress: inställningar.ollamaAdress)
        let förfrågan = Förfrågan(modell: modell.modell, system: system, meddelanden: Array(historik),
                                  maxTokens: 4_000, tänk: modell.leverantör.ärLokal ? false : nil)
        let klient = Klienter.klient(för: modell.leverantör, nyckel: Nyckelring.nyckel(för: modell.leverantör),
                                     ollamaAdress: inställningar.ollamaAdress)
        let provID = p.id
        samtalSvarar = true
        samtalText = ""

        samtalsUppgift = Task { [weak self] in
            var svar = ""
            var fel: String?
            do {
                for try await h in klient.ström(förfrågan) {
                    if case .text(let t) = h {
                        svar += t
                        self?.samtalText = svar
                    }
                }
            } catch is CancellationError {
            } catch {
                fel = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            guard let self else { return }
            let text = fel.map { "Det gick inte att få svar: \($0)" } ?? (svar.isEmpty ? "Svaret avbröts." : svar)
            let rad = Samtalsrad(roll: .vågen, text: text, modell: modell)
            if let i = self.prov.firstIndex(where: { $0.id == provID }) {
                self.prov[i].samtal.append(rad)
                self.spara(self.prov[i])
            }
            self.samtalSvarar = false
            self.samtalText = ""
        }
    }

    func avbrytSamtal() { samtalsUppgift?.cancel() }

    func rensaSamtal() { ändra { $0.samtal = [] } }
}
