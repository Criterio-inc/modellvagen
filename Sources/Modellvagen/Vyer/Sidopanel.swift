import SwiftUI
import UniformTypeIdentifiers
import VagKarna

/// Vänsterspalten: provet, uppdraget, dokumenten, modellerna och Kör-knappen.
struct Sidopanel: View {
    @Environment(Arkiv.self) private var arkiv
    @State private var tarEmot = false

    var body: some View {
        @Bindable var arkiv = arkiv
        VStack(spacing: 0) {
            provväljare
                .padding(Tema.a3)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: Tema.a5) {
                    uppdrag
                    dokument
                    modeller
                }
                .padding(Tema.a3)
            }
            Divider()
            körpanel
                .padding(Tema.a3)
        }
        .background(Tema.bgDämpad)
        .fileImporter(isPresented: $arkiv.visaFilväljare, allowedContentTypes: Self.typer, allowsMultipleSelection: true) { resultat in
            if case .success(let urls) = resultat { arkiv.läggTill(filer: urls) }
        }
        .sheet(isPresented: $arkiv.visaModellväljare) { ModellväljareVy().environment(arkiv).temaRot() }
        .dropDestination(for: URL.self) { urls, _ in
            arkiv.läggTill(filer: urls)
            return true
        } isTargeted: { tarEmot = $0 }
        .overlay {
            if tarEmot {
                RoundedRectangle(cornerRadius: Tema.radieXl)
                    .strokeBorder(Tema.primär, style: StrokeStyle(lineWidth: 2, dash: [6]))
                    .padding(Tema.a2)
                    .allowsHitTesting(false)
            }
        }
    }

    static let typer: [UTType] = Dokumentläsare.filändelser.compactMap { UTType(filenameExtension: $0) }

    // MARK: Delar

    private var provväljare: some View {
        HStack(spacing: Tema.a2) {
            Menu {
                ForEach(arkiv.prov) { p in
                    Button { arkiv.valtID = p.id; arkiv.valdCell = nil } label: {
                        if p.id == arkiv.valtID { Label(p.namn, systemImage: "checkmark") } else { Text(p.namn) }
                    }
                }
                Divider()
                Button("Nytt prov") { arkiv.nyttProv() }
                if let p = arkiv.valt, arkiv.prov.count > 1 {
                    Button("Ta bort «\(p.namn)»", role: .destructive) { arkiv.taBortProv(p.id) }
                }
            } label: {
                Image(systemName: "tray.full")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(arkiv.körs)
            .help("Byt prov eller börja ett nytt")

            TextField("Provets namn", text: Binding(get: { arkiv.valt?.namn ?? "" },
                                                    set: { v in arkiv.ändra { $0.namn = v } }))
                .textFieldStyle(.plain)
                .font(Tema.md.weight(.semibold))
        }
    }

    private var uppdrag: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            Gruppnamn(text: "Uppdrag till modellerna")
            TextField("Vad ska modellerna göra med dokumenten?",
                      text: Binding(get: { arkiv.valt?.uppdrag ?? "" }, set: { v in arkiv.ändra { $0.uppdrag = v } }),
                      axis: .vertical)
                .lineLimit(3...7)
                .textFieldStyle(.plain)
                .font(Tema.sm)
                .padding(Tema.a2)
                .background(Tema.yta, in: .rect(cornerRadius: Tema.radieMd))
                .overlay(RoundedRectangle(cornerRadius: Tema.radieMd).strokeBorder(Tema.kant))
                .disabled(arkiv.körs)
        }
    }

    private var dokument: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            HStack {
                Gruppnamn(text: "Dokument")
                Spacer()
                Menu {
                    Button("Välj filer …") { arkiv.visaFilväljare = true }
                    Button("Lägg till provtexterna") { arkiv.läggTillProvtexter() }
                } label: { Image(systemName: "plus") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .disabled(arkiv.körs)
                    .help("Lägg till dokument")
            }
            if let p = arkiv.valt, !p.dokument.isEmpty {
                ForEach(p.dokument) { d in Dokumentrad(dokument: d) }
            } else {
                Text("Dra in pdf-, Word- eller textfiler hit, eller lägg till provtexterna för en ren fartmätning.")
                    .font(Tema.xs)
                    .foregroundStyle(Tema.textSvag)
            }
        }
    }

    private var modeller: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            HStack {
                Gruppnamn(text: "Modeller")
                Spacer()
                Button { arkiv.visaModellväljare = true } label: { Image(systemName: "plus") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Tema.textDämpad)
                    .disabled(arkiv.körs)
                    .help("Lägg till en modell")
            }
            if let p = arkiv.valt, !p.modeller.isEmpty {
                ForEach(p.modeller) { m in Modellrad(modell: m) }
            } else {
                Text("Lägg till modeller på datorn via Ollama, eller i molnet med en egen API-nyckel.")
                    .font(Tema.xs)
                    .foregroundStyle(Tema.textSvag)
            }
        }
    }

    private var körpanel: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            if let s = arkiv.status {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: Double(s.index), total: Double(s.steg.count))
                    Text(s.förbereder ? "Tömmer minnet före \(s.nuvarande.modell.namn) …"
                                      : "\(s.nuvarande.modell.namn) läser \(s.nuvarande.dokument.namn)")
                        .font(Tema.xs)
                        .foregroundStyle(Tema.textDämpad)
                        .lineLimit(1)
                    Text("Steg \(s.index + 1) av \(s.steg.count)")
                        .font(Tema.mono(11))
                        .foregroundStyle(Tema.textSvag)
                }
                Button { arkiv.avbryt() } label: { Text("Avbryt").frame(maxWidth: .infinity) }
                    .buttonStyle(.sekundär)
            } else {
                Button {
                    arkiv.kör()
                } label: {
                    Label("Kör provet", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primär(.stor))
                .disabled((arkiv.valt?.dokument.isEmpty ?? true) || (arkiv.valt?.modeller.isEmpty ?? true))
                Text(körtext)
                    .font(Tema.xs)
                    .foregroundStyle(Tema.textSvag)
            }
        }
    }

    private var körtext: String {
        guard let p = arkiv.valt else { return "" }
        let n = arkiv.inställningar.upprepningar
        let steg = Körningsplan.steg(för: p, ollamaAdress: arkiv.inställningar.ollamaAdress, upprepningar: n)
        let spärrade = steg.filter(\.spärrad).count
        var t = n > 1 ? "\(steg.count - spärrade) körningar, varje dokument \(n) gånger." : "\(steg.count - spärrade) körningar."
        if spärrade > 0 { t += " \(spärrade) spärras av molnspärren." }
        return t
    }
}

private struct Dokumentrad: View {
    let dokument: Dokument
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        HStack(spacing: Tema.a2) {
            Image(systemName: "doc.text")
                .foregroundStyle(Tema.textSvag)
            VStack(alignment: .leading, spacing: 1) {
                Text(dokument.namn).font(Tema.sm).lineLimit(1).truncationMode(.middle)
                Text("\(Tal.tecken(dokument.tecken)), cirka \(Format.heltal(Tokens.uppskatta(dokument.text))) tokens")
                    .font(Tema.xs)
                    .foregroundStyle(Tema.textSvag)
            }
            Spacer(minLength: 0)
            Button { arkiv.växlaKänsligt(dokument.id) } label: {
                Image(systemName: dokument.känsligt ? "lock.fill" : "lock.open")
                    .foregroundStyle(dokument.känsligt ? Tema.varning : Tema.textSvag)
                    .frame(width: 22, height: 22)
                    .background(dokument.känsligt ? Tema.varningDämpad : .clear, in: .rect(cornerRadius: Tema.radieSm))
            }
            .buttonStyle(.plain)
            .disabled(arkiv.körs)
            .help(dokument.känsligt ? "Känsligt: bara modeller på datorn får läsa det. Klicka för att släppa spärren."
                                    : "Märk som känsligt, så att dokumentet aldrig skickas till molnet")
            .accessibilityLabel(dokument.känsligt ? "Känsligt dokument" : "Märk som känsligt")
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("Kör bara det här dokumentet") { arkiv.kör(dokument: [dokument.id]) }.disabled(arkiv.körs)
            Button(dokument.känsligt ? "Släpp molnspärren" : "Märk som känsligt") { arkiv.växlaKänsligt(dokument.id) }
            Divider()
            Button("Ta bort", role: .destructive) { arkiv.taBortDokument(dokument.id) }.disabled(arkiv.körs)
        }
    }
}

private struct Modellrad: View {
    let modell: ModellRef
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        HStack(spacing: Tema.a2) {
            Image(systemName: modell.leverantör.ärLokal ? "desktopcomputer" : "cloud")
                .foregroundStyle(Tema.textSvag)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(modell.namn).font(Tema.sm).lineLimit(1).truncationMode(.middle)
                Text(modell.leverantör.kortnamn).font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
            Spacer(minLength: 0)
            Platsbricka(plats: modell.plats(ollamaAdress: arkiv.inställningar.ollamaAdress))
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("Kör bara den här modellen") { arkiv.kör(modeller: [modell]) }.disabled(arkiv.körs)
            Button("Använd i samtalet") { arkiv.inställningar.samtalsmodell = modell }
            Divider()
            Button("Ta bort", role: .destructive) { arkiv.taBortModell(modell) }.disabled(arkiv.körs)
        }
    }
}
