import SwiftUI
import VagKarna

/// En ruta i resultatet: ett dokument, en fråga och en modell.
struct Cellval: Hashable {
    var dokument: UUID
    var fråga: UUID
    var modell: ModellRef

    init(dokument: UUID, fråga: UUID, modell: ModellRef) {
        self.dokument = dokument
        self.fråga = fråga
        self.modell = modell
    }

    init(_ steg: Körsteg) { self.init(dokument: steg.dokument.id, fråga: steg.fråga.id, modell: steg.modell) }

    func gäller(_ steg: Körsteg) -> Bool { self == Cellval(steg) }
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
    /// Introduktionen visas första gången appen startar.
    var visaIntroduktion = !UserDefaults.standard.bool(forKey: Arkiv.introduktionNyckel)
    @ObservationIgnored private var efterIntroduktion: Startval?
    static let introduktionNyckel = "modellvagen.introduktionVisad"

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

    // MARK: Introduktion

    /// Sparar att introduktionen är sedd och minns hur användaren vill börja.
    func introduktionKlar(_ val: Startval?) {
        UserDefaults.standard.set(true, forKey: Self.introduktionNyckel)
        efterIntroduktion = val
    }

    /// Körs när introduktionen har stängts helt, så att filväljaren inte
    /// krockar med arket som försvinner.
    func introduktionStängd() {
        UserDefaults.standard.set(true, forKey: Self.introduktionNyckel)
        let val = efterIntroduktion
        efterIntroduktion = nil
        switch val {
        case .provtexterna: if !körs { läggTillProvtexter() }
        case .egetDokument: if !körs { visaFilväljare = true }
        case nil: break
        }
    }

    // MARK: Prov

    func nyttProv() {
        // Frågorna och modellerna följer med, men inte dokumenten eller svaren.
        let frågor = (valt?.frågor ?? []).map { Fråga(text: $0.text) }
        let p = Prov(namn: "Prov \(prov.count + 1)", frågor: frågor,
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

    // MARK: Frågor

    /// Lägger till en tom fråga sist och ger dess id, så att den kan få fokus.
    @discardableResult
    func läggTillFråga(_ text: String = "") -> UUID {
        let f = Fråga(text: text)
        ändra { $0.frågor.append(f) }
        return f.id
    }

    func ändraFråga(_ id: UUID, _ text: String) {
        ändra { p in
            guard let i = p.frågor.firstIndex(where: { $0.id == id }) else { return }
            p.frågor[i].text = text
        }
    }

    /// Tar bort en fråga och alla svar på den. Den sista frågan blir kvar.
    func taBortFråga(_ id: UUID) {
        ändra { p in
            guard p.frågor.count > 1 else { return }
            let första = p.frågor.first?.id
            p.körningar.removeAll { ($0.frågaID ?? första) == id }
            p.frågor.removeAll { $0.id == id }
        }
        if valdCell?.fråga == id { valdCell = nil }
    }

    /// Antal svar som finns på en fråga.
    func svar(på fråga: UUID) -> Int {
        guard let p = valt else { return 0 }
        return p.körningar.filter { p.frågaID(för: $0) == fråga && $0.läge == .klar }.count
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

    /// Kör provet, eller bara en del av det. Tidigare svar och betyg för det
    /// som körs ersätts. Tomma frågor hoppas över.
    func kör(modeller: Set<ModellRef>? = nil, dokument: Set<UUID>? = nil, frågor: Set<UUID>? = nil) {
        guard !körs, let p = valt else { return }
        let steg = Self.steg(för: p, inställningar, modeller: modeller, dokument: dokument, frågor: frågor)
        guard !steg.isEmpty else {
            meddelande = "Lägg till minst ett dokument, en fråga och en modell först."
            return
        }
        ändra { $0.rensa(steg) }
        valdCell = nil
        let körare = Körare(inställningar: inställningar)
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
                let k = await körare.kör(s) { [weak self] text in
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

    /// Stegen en körning skulle ta, utan frågor som saknar text.
    static func steg(för p: Prov, _ inst: Inställningar, modeller: Set<ModellRef>? = nil,
                     dokument: Set<UUID>? = nil, frågor: Set<UUID>? = nil) -> [Körsteg] {
        let ifyllda = Set(p.frågor.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map(\.id))
        return Körningsplan.steg(för: p, ollamaAdress: inst.ollamaAdress, upprepningar: inst.upprepningar,
                                 bara: modeller, baraDokument: dokument,
                                 baraFrågor: frågor.map { $0.intersection(ifyllda) } ?? ifyllda)
    }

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
