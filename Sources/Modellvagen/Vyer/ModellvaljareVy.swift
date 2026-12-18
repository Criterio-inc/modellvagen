import SwiftUI
import VagKarna

/// Lägg till modeller: välj tjänst till vänster och modell till höger.
struct ModellväljareVy: View {
    @Environment(Arkiv.self) private var arkiv
    @Environment(\.dismiss) private var stäng
    @State private var leverantör: Leverantör = .ollama
    @State private var lista: [Modellinfo] = []
    @State private var laddar = false
    @State private var fel: String?
    @State private var sök = ""
    @State private var egetNamn = ""
    @State private var ollamaSvarar: Bool?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                tjänster
                    .frame(width: 230)
                    .background(Tema.bgDämpad)
                Divider()
                modeller
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text("Modeller på datorn hämtas från Ollama. Molnmodeller kräver en egen API-nyckel.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
                Spacer()
                Button("Klar") { stäng() }.buttonStyle(.primär).keyboardShortcut(.defaultAction)
            }
            .padding(Tema.a3)
        }
        .frame(width: 780, height: 560)
        .background(Tema.bg)
        .task(id: leverantör) { await hämta() }
    }

    private var tjänster: some View {
        VStack(alignment: .leading, spacing: 2) {
            Gruppnamn(text: "Tjänst").padding([.horizontal, .top], Tema.a3).padding(.bottom, Tema.a1)
            ForEach(Leverantör.allCases) { l in
                let vald = l == leverantör
                Button { leverantör = l } label: {
                    HStack(spacing: Tema.a2) {
                        Image(systemName: l.ärLokal ? "desktopcomputer" : "cloud")
                            .frame(width: 18)
                            .foregroundStyle(Tema.textDämpad)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l.namn).font(Tema.sm.weight(vald ? .semibold : .regular))
                            Text(status(l)).font(Tema.xs).foregroundStyle(Tema.textSvag)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, Tema.a3)
                    .padding(.vertical, 6)
                    .background(vald ? Tema.yta : .clear, in: .rect(cornerRadius: Tema.radieMd))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Tema.a1)
            }
            Spacer()
        }
    }

    private func status(_ l: Leverantör) -> String {
        if l.ärLokal {
            switch ollamaSvarar {
            case true: return "Igång"
            case false: return "Svarar inte"
            default: return "Kontrollerar …"
            }
        }
        return Nyckelring.harNyckel(l) ? "Nyckel finns" : "Ingen nyckel"
    }

    @ViewBuilder private var modeller: some View {
        VStack(alignment: .leading, spacing: Tema.a3) {
            HStack {
                Text(leverantör.namn).font(Tema.lg.weight(.semibold))
                Platsbricka(plats: leverantör.ärLokal ? (Adress.ärDatorn(arkiv.inställningar.ollamaAdress) ? .datorn : .globalt) : leverantör.plats)
                Spacer()
            }
            if leverantör.behöverNyckel && !Nyckelring.harNyckel(leverantör) {
                Kort {
                    Text("Det finns ingen nyckel för \(leverantör.kortnamn) än.").font(Tema.sm.weight(.medium))
                    Text("Lägg in din egen API-nyckel under Inställningar. Den sparas i Macens nyckelring och visas aldrig igen.")
                        .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                    HStack {
                        SettingsLink { Text("Öppna Inställningar") }.buttonStyle(.sekundär)
                        if let sida = leverantör.nyckelsida {
                            Link("Skapa en nyckel hos \(leverantör.kortnamn)", destination: sida).font(Tema.sm)
                        }
                    }
                }
                Spacer()
            } else {
                TextField("Sök bland modellerna", text: $sök)
                    .textFieldStyle(.roundedBorder)
                if laddar {
                    ProgressView("Hämtar modellerna …").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let fel {
                    Label(fel, systemImage: "exclamationmark.triangle").font(Tema.sm).foregroundStyle(Tema.fara)
                    Button("Försök igen") { Task { await hämta() } }.buttonStyle(.sekundär)
                    Spacer()
                } else {
                    List(filtrerad) { m in rad(m) }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                }
                HStack {
                    TextField("Eller skriv modellens namn", text: $egetNamn)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(läggTillEget)
                    Button("Lägg till", action: läggTillEget)
                        .buttonStyle(.sekundär)
                        .disabled(egetNamn.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .padding(Tema.a4)
    }

    private var filtrerad: [Modellinfo] {
        let s = sök.trimmingCharacters(in: .whitespaces).lowercased()
        return s.isEmpty ? lista : lista.filter { $0.id.lowercased().contains(s) || $0.namn.lowercased().contains(s) }
    }

    private func rad(_ m: Modellinfo) -> some View {
        let ref = ModellRef(leverantör: leverantör, modell: m.id, visningsnamn: m.namn == m.id ? nil : m.namn)
        let finns = arkiv.valt?.modeller.contains { $0.leverantör == leverantör && $0.modell == m.id } ?? false
        let moln = leverantör.ärLokal && !ref.körsLokalt(ollamaAdress: arkiv.inställningar.ollamaAdress)
        return HStack(spacing: Tema.a3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.namn).font(Tema.sm.weight(.medium))
                HStack(spacing: Tema.a2) {
                    if m.namn != m.id { Text(m.id).font(Tema.mono(11)).foregroundStyle(Tema.textSvag) }
                    if let g = m.storlekGB { Text(Format.gb(g)).font(Tema.mono(11)).foregroundStyle(Tema.textSvag) }
                    if let p = m.pris {
                        Text("\(Format.usd(p.indata)) in, \(Format.usd(p.utdata)) ut per miljon tokens")
                            .font(Tema.xs).foregroundStyle(Tema.textSvag)
                    }
                    if let d = m.detalj { Text(d).font(Tema.xs).foregroundStyle(Tema.textSvag) }
                }
                if moln {
                    Label("Körs inte på datorn och räknas som moln", systemImage: "cloud")
                        .font(Tema.xs).foregroundStyle(Tema.varning)
                }
            }
            Spacer()
            if finns {
                Label("Tillagd", systemImage: "checkmark").font(Tema.sm).foregroundStyle(Tema.lyckat)
            } else {
                Button("Lägg till") { läggTill(ref, pris: m.pris) }.buttonStyle(.sekundär(.liten))
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
    }

    private func läggTill(_ ref: ModellRef, pris: Pris?) {
        if let pris, arkiv.inställningar.egnaPriser[ref.id] == nil, Prislista.pris(för: ref, egna: [:]) == nil {
            arkiv.inställningar.egnaPriser[ref.id] = pris
        }
        arkiv.läggTill(ref)
    }

    private func läggTillEget() {
        let namn = egetNamn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !namn.isEmpty else { return }
        läggTill(ModellRef(leverantör: leverantör, modell: namn), pris: nil)
        egetNamn = ""
    }

    private func hämta() async {
        fel = nil
        lista = []
        if leverantör.ärLokal || ollamaSvarar == nil {
            ollamaSvarar = await OllamaKlient(bas: arkiv.inställningar.ollamaAdress).svarar()
        }
        if leverantör.ärLokal && ollamaSvarar == false {
            fel = "Ollama svarar inte på \(arkiv.inställningar.ollamaAdress.absoluteString). Starta Ollama och försök igen."
            return
        }
        guard !leverantör.behöverNyckel || Nyckelring.harNyckel(leverantör) else { return }
        laddar = true
        defer { laddar = false }
        let klient = Klienter.klient(för: leverantör, nyckel: Nyckelring.nyckel(för: leverantör),
                                     ollamaAdress: arkiv.inställningar.ollamaAdress)
        do {
            lista = try await klient.modeller().sorted { $0.namn.localizedStandardCompare($1.namn) == .orderedAscending }
            if lista.isEmpty { fel = "Tjänsten gav inga modeller att välja." }
        } catch {
            fel = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
