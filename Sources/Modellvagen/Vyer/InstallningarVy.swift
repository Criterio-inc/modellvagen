import SwiftUI
import VagKarna

struct InställningarVy: View {
    var body: some View {
        TabView {
            NyckelVy().tabItem { Label("Nycklar", systemImage: "key") }
            KörningsVy().tabItem { Label("Körning", systemImage: "gauge.with.dots.needle.50percent") }
            PrisVy().tabItem { Label("Priser", systemImage: "dollarsign.circle") }
            UtseendeVy().tabItem { Label("Utseende", systemImage: "paintpalette") }
        }
        .frame(width: 640, height: 520)
    }
}

// MARK: - Nycklar

private struct NyckelVy: View {
    @Environment(Arkiv.self) private var arkiv
    @State private var adress = ""
    @State private var ollamaSvar: String?

    var body: some View {
        Form {
            Section {
                ForEach(Leverantör.allCases.filter(\.behöverNyckel)) { l in Nyckelrad(leverantör: l) }
            } header: {
                Text("API-nycklar")
            } footer: {
                Text("Nycklarna sparas i Macens nyckelring och visas aldrig igen, inte heller i loggar eller felmeddelanden. Du betalar själv för det du kör hos tjänsterna.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
            Section("Ollama") {
                HStack {
                    TextField("Adress", text: $adress)
                        .onSubmit(sparaAdress)
                    Button("Spara", action: sparaAdress)
                    Button("Prova") {
                        Task {
                            let ok = await OllamaKlient(bas: arkiv.inställningar.ollamaAdress).svarar()
                            ollamaSvar = ok ? "Ollama svarar." : "Ollama svarar inte. Är det igång?"
                        }
                    }
                }
                if let ollamaSvar { Text(ollamaSvar).font(Tema.xs).foregroundStyle(Tema.textDämpad) }
                if !Adress.ärDatorn(arkiv.inställningar.ollamaAdress) {
                    Label("Adressen pekar inte på den här datorn. Modellerna där räknas som moln och får inte läsa känsliga dokument.",
                          systemImage: "exclamationmark.triangle")
                        .font(Tema.xs).foregroundStyle(Tema.varning)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { adress = arkiv.inställningar.ollamaAdress.absoluteString }
    }

    private func sparaAdress() {
        let text = adress.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: text), url.scheme == "http" || url.scheme == "https", url.host() != nil else {
            ollamaSvar = "Adressen ser inte rätt ut. Skriv till exempel http://127.0.0.1:11434"
            return
        }
        arkiv.inställningar.ollamaAdress = url
        ollamaSvar = "Sparad."
    }
}

private struct Nyckelrad: View {
    let leverantör: Leverantör
    @Environment(Arkiv.self) private var arkiv
    @State private var ny = ""
    @State private var finns = false
    @State private var svar: String?
    @State private var provar = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(leverantör.namn).font(Tema.sm.weight(.medium))
                Platsbricka(plats: leverantör.plats)
                Spacer()
                if finns {
                    Label("Nyckel sparad", systemImage: "checkmark.seal").font(Tema.xs).foregroundStyle(Tema.lyckat)
                } else if let sida = leverantör.nyckelsida {
                    Link("Skapa en nyckel", destination: sida).font(Tema.xs)
                }
            }
            HStack {
                SecureField(finns ? "Klistra in en ny nyckel för att byta" : "Klistra in nyckeln", text: $ny)
                    .onSubmit(spara)
                Button("Spara", action: spara).disabled(ny.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if finns {
                    Button(provar ? "Provar …" : "Prova", action: prova).disabled(provar)
                    Button("Ta bort", role: .destructive) {
                        Nyckelring.taBort(leverantör)
                        finns = false
                        svar = "Nyckeln är borttagen."
                    }
                }
            }
            if let svar { Text(svar).font(Tema.xs).foregroundStyle(Tema.textDämpad) }
        }
        .padding(.vertical, 4)
        .onAppear { finns = Nyckelring.harNyckel(leverantör) }
    }

    private func spara() {
        let nyckel = ny.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nyckel.isEmpty else { return }
        ny = ""
        if Nyckelring.spara(nyckel, för: leverantör) {
            finns = true
            prova()
        } else {
            svar = "Nyckeln gick inte att spara i nyckelringen."
        }
    }

    private func prova() {
        provar = true
        svar = nil
        let l = leverantör
        let adress = arkiv.inställningar.ollamaAdress
        Task {
            do {
                let antal = try await Klienter.klient(for: l, adress: adress).modeller().count
                svar = "Nyckeln fungerar. \(l.kortnamn) har \(antal) modeller att välja bland."
            } catch {
                svar = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            provar = false
        }
    }
}

private extension Klienter {
    static func klient(for l: Leverantör, adress: URL) -> Modellklient {
        klient(för: l, nyckel: Nyckelring.nyckel(för: l), ollamaAdress: adress)
    }
}

// MARK: - Körning

private struct KörningsVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        @Bindable var arkiv = arkiv
        Form {
            Section {
                Picker("Längsta svar", selection: $arkiv.inställningar.maxTokens) {
                    ForEach([2_048, 4_096, 8_192, 16_384, 32_768], id: \.self) { Text("\(Format.heltal($0)) tokens").tag($0) }
                }
                Picker("Största fönster på datorn", selection: $arkiv.inställningar.störstaFönster) {
                    ForEach([16_384, 32_768, 65_536, 131_072], id: \.self) { Text("\(Format.heltal($0)) tokens").tag($0) }
                }
            } footer: {
                Text("Samma tak gäller alla modeller. Fönstret på datorn väljs efter dokumentets längd, upp till taket. Ett större fönster tar mer minne. Ryms inte dokumentet syns det som en anmärkning, det förkortas aldrig i tysthet.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
            Section("Prestanda") {
                Picker("Kör varje dokument", selection: $arkiv.inställningar.upprepningar) {
                    Text("1 gång").tag(1); Text("3 gånger").tag(3); Text("5 gånger").tag(5)
                }
                Picker("Tänkande på datorn", selection: $arkiv.inställningar.tänkandePåDatorn) {
                    ForEach(Inställningar.Tänkande.allCases, id: \.self) { Text($0.namn).tag($0) }
                }
                Toggle("Kallstart för varje modell på datorn", isOn: $arkiv.inställningar.tömMinnetFöreModell)
            }
            Section {
                TextEditor(text: $arkiv.inställningar.systemtext)
                    .font(Tema.sm)
                    .frame(height: 90)
                Button("Återställ") { arkiv.inställningar.systemtext = Prompt.analys }
                    .disabled(arkiv.inställningar.systemtext == Prompt.analys)
            } header: {
                Text("Instruktion till modellerna")
            } footer: {
                Text("Alla modeller får samma instruktion före dokumentet, så att jämförelsen blir rättvis.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
        }
        .formStyle(.grouped)
        .disabled(arkiv.körs)
    }
}

// MARK: - Priser

private struct PrisVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        let moln = Array(Set(arkiv.prov.flatMap(\.modeller).filter { !$0.leverantör.ärLokal })).sorted { $0.id < $1.id }
        Form {
            Section {
                if moln.isEmpty {
                    Text("Inga molnmodeller i proven än.").foregroundStyle(Tema.textDämpad)
                }
                ForEach(moln) { m in Prisrad(modell: m) }
            } header: {
                Text("Pris per miljon tokens, i USD")
            } footer: {
                Text("Claudes priser är inbyggda (\(Prislista.prisdatum)). OpenRouter anger själv vad varje körning kostar. För övriga tjänster, skriv in priset från deras prissida. Ett eget pris går före det inbyggda.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
        }
        .formStyle(.grouped)
    }
}

private struct Prisrad: View {
    let modell: ModellRef
    @Environment(Arkiv.self) private var arkiv
    @State private var indata = ""
    @State private var utdata = ""

    var body: some View {
        let inbyggt = Prislista.pris(för: modell, egna: [:])
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(modell.namn).font(Tema.sm)
                Text(inbyggt.map { "Inbyggt: \(tal($0.indata)) in, \(tal($0.utdata)) ut" } ?? modell.leverantör.kortnamn)
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
            Spacer()
            TextField("In", text: $indata).frame(width: 70).onSubmit(spara)
            TextField("Ut", text: $utdata).frame(width: 70).onSubmit(spara)
            Button("Spara", action: spara)
        }
        .onAppear {
            if let p = arkiv.inställningar.egnaPriser[modell.id] {
                indata = tal(p.indata)
                utdata = tal(p.utdata)
            }
        }
    }

    private func tal(_ v: Double) -> String {
        String(format: "%g", v).replacingOccurrences(of: ".", with: ",")
    }

    private func spara() {
        func läs(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
        if indata.isEmpty && utdata.isEmpty {
            arkiv.inställningar.egnaPriser[modell.id] = nil
        } else if let i = läs(indata), let u = läs(utdata), i >= 0, u >= 0 {
            arkiv.inställningar.egnaPriser[modell.id] = Pris(indata: i, utdata: u)
        }
    }
}

// MARK: - Utseende

private struct UtseendeVy: View {
    @AppStorage(Utseende.nyckel) private var val: Utseende = .system

    var body: some View {
        Form {
            Picker("Utseende", selection: $val) {
                ForEach(Utseende.allCases) { Text($0.namn).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .onChange(of: val) { Utseende.tillämpa(val) }
            Section {
                Text("Modellvågen \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") är fri programvara under MIT-licensen.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
                Link("Källkoden på GitHub", destination: URL(string: "https://github.com/Criterio-inc/modellvagen")!)
                    .font(Tema.xs)
            }
        }
        .formStyle(.grouped)
    }
}
