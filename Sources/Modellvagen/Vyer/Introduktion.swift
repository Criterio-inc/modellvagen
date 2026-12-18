import SwiftUI
import VagKarna

/// Vad som ska hända när introduktionen stängs.
enum Startval {
    case provtexterna, egetDokument
}

/// Introduktionen som visas första gången appen startar, och sedan via
/// Hjälp-menyn. Fyra korta sidor och ett val av hur man vill börja.
struct IntroduktionVy: View {
    @Environment(Arkiv.self) private var arkiv
    @Environment(\.dismiss) private var stäng
    @State private var sida = 0

    private let antal = 4

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch sida {
                case 0: välkommen
                case 1: dokumentOchFrågor
                case 2: ModellstatusSida()
                default: körOchBedöm
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, Tema.a8)
            .padding(.top, Tema.a8)
            .id(sida)
            .transition(.opacity)

            Divider()
            fot
                .padding(.horizontal, Tema.a5)
                .padding(.vertical, Tema.a3)
        }
        .frame(width: 640, height: 540)
        .background(Tema.bg)
        .animation(.easeOut(duration: 0.18), value: sida)
    }

    // MARK: Sidorna

    private var välkommen: some View {
        VStack(alignment: .leading, spacing: Tema.a5) {
            HStack(spacing: Tema.a4) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Välkommen till Modellvågen").font(Tema.sans(24, .semibold))
                    Text("Vilken AI-modell klarar just dina dokument bäst?")
                        .font(Tema.md).foregroundStyle(Tema.textDämpad)
                }
            }
            Text("Du lägger in egna dokument, skriver vad modellerna ska svara på och låter flera modeller ta sig an samma uppgift. Tid, fart, minne och kostnad mäts åt dig. Hur bra svaren är avgör du själv, och sedan väger appen ihop allt efter det som betyder mest för dig.")
                .font(Tema.sm)
                .foregroundStyle(Tema.text)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Tema.a3) {
                Punkt(ikon: "desktopcomputer", rubrik: "Modeller på datorn och i molnet",
                      text: "Lokala modeller via Ollama, och Claude, OpenAI, Gemini, Mistral eller OpenRouter med din egen nyckel.")
                Punkt(ikon: "lock.fill", rubrik: "Känsliga dokument stannar på datorn",
                      text: "Ett dokument märkt med låset skickas aldrig till en molntjänst.")
                Punkt(ikon: "gift", rubrik: "Gratis och öppen källkod",
                      text: "Inget konto och ingen server. Proven sparas bara på din Mac.")
            }
        }
    }

    private var dokumentOchFrågor: some View {
        VStack(alignment: .leading, spacing: Tema.a4) {
            Rubrik(steg: 1, text: "Dokument och frågor")
            Text("Lägg in pdf-, Word- eller textfiler i vänsterspalten. Under dem skriver du frågorna till modellerna, en eller flera. Varje modell får varje fråga om varje dokument i ett eget anrop, så att du kan bedöma svaren var för sig.")
                .font(Tema.sm)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Tema.a2) {
                Faktor(tal: "2", text: "dokument")
                Text("×").font(Tema.lg).foregroundStyle(Tema.textSvag)
                Faktor(tal: "3", text: "frågor")
                Text("×").font(Tema.lg).foregroundStyle(Tema.textSvag)
                Faktor(tal: "2", text: "modeller")
                Text("=").font(Tema.lg).foregroundStyle(Tema.textSvag)
                Faktor(tal: "12", text: "svar att bedöma", betonad: true)
            }
            .padding(.vertical, Tema.a2)
            Kort {
                Label("Märk känsliga dokument med låset", systemImage: "lock.fill")
                    .font(Tema.sm.weight(.semibold))
                    .foregroundStyle(Tema.varning)
                Text("Då får bara modeller som körs på din egen dator läsa dem. Molnmodellerna spärras för just de dokumenten, och samtalet med vågen får aldrig se vad som stod i dem.")
                    .font(Tema.sm)
                    .foregroundStyle(Tema.textDämpad)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Tips: provtexterna är tre påhittade mötesprotokoll i olika längd. De passar bra för en första fartmätning.")
                .font(Tema.xs)
                .foregroundStyle(Tema.textSvag)
        }
    }

    private var körOchBedöm: some View {
        VStack(alignment: .leading, spacing: Tema.a4) {
            Rubrik(steg: 3, text: "Kör, bedöm och väg")
            Text("Tryck på Kör provet längst ned till vänster. Sedan har du fyra flikar att arbeta i.")
                .font(Tema.sm)
            VStack(alignment: .leading, spacing: Tema.a3) {
                Punkt(ikon: "square.grid.3x3", rubrik: "Resultat",
                      text: "Alla svar i ett rutnät. Klicka på en ruta för att läsa svaret och se mätvärdena.")
                Punkt(ikon: "speedometer", rubrik: "Prestanda",
                      text: "Tid till första ordet, fart, minne och kostnad, modell mot modell.")
                Punkt(ikon: "eye.slash", rubrik: "Granska blint",
                      text: "Svaren sida vid sida utan modellnamn. Sätt betyg först och se sedan vem som skrev vad.")
                Punkt(ikon: "scalemass", rubrik: "Väg",
                      text: "Bestäm vad som väger tyngst, som säkerhet, kvalitet eller kostnad, och se vilken modell som passar bäst.")
            }
            Text("Längst ned finns samtalet. Där kan du fråga vågen om resultaten, till exempel varför en modell hamnade först.")
                .font(Tema.sm)
                .foregroundStyle(Tema.textDämpad)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Foten

    private var fot: some View {
        HStack(spacing: Tema.a2) {
            HStack(spacing: 6) {
                ForEach(0..<antal, id: \.self) { i in
                    Circle()
                        .fill(i == sida ? Tema.primär : Tema.kantStark)
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sida \(sida + 1) av \(antal)")
            Spacer()
            if sida == antal - 1 {
                Button("Jag klarar mig själv") { klar(nil) }
                    .buttonStyle(.lätt)
                Button("Börja med provtexterna") { klar(.provtexterna) }
                    .buttonStyle(.sekundär)
                Button("Välj eget dokument …") { klar(.egetDokument) }
                    .buttonStyle(.primär)
                    .keyboardShortcut(.defaultAction)
            } else {
                if sida == 0 {
                    Button("Hoppa över") { klar(nil) }.buttonStyle(.lätt)
                } else {
                    Button("Tillbaka") { sida -= 1 }.buttonStyle(.sekundär)
                }
                Button(sida == 0 ? "Kom igång" : "Nästa") { sida += 1 }
                    .buttonStyle(.primär)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func klar(_ val: Startval?) {
        arkiv.introduktionKlar(val)
        stäng()
    }
}

// MARK: - Modellerna, med en koll av vad som finns

private struct ModellstatusSida: View {
    @Environment(Arkiv.self) private var arkiv
    @State private var ollama: Bool?
    @State private var antalLokala: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a4) {
            Rubrik(steg: 2, text: "Modellerna")
            Text("Välj modeller med plustecknet vid Modeller. De som körs på datorn hämtas från Ollama och kostar inget. Molnmodeller kräver en egen API-nyckel, som sparas i Macens nyckelring och aldrig visas igen.")
                .font(Tema.sm)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 0) {
                rad(ikon: "desktopcomputer", namn: "Ollama på datorn", status: ollamastatus, ok: ollama == true && (antalLokala ?? 0) > 0)
                ForEach(Leverantör.allCases.filter(\.behöverNyckel)) { l in
                    Divider().padding(.leading, 36)
                    let finns = Nyckelring.harNyckel(l)
                    rad(ikon: "cloud", namn: l.kortnamn, status: finns ? "Nyckel finns" : "Ingen nyckel", ok: finns)
                }
            }
            .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
            .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))

            HStack(spacing: Tema.a2) {
                SettingsLink { Text("Lägg in API-nycklar") }.buttonStyle(.sekundär)
                if ollama == false || antalLokala == 0 {
                    Link("Hämta Ollama", destination: URL(string: "https://ollama.com/download")!)
                        .font(Tema.sm)
                }
            }
            Text("Det räcker med en enda modell för att komma igång, men jämförelsen blir först intressant med två eller fler.")
                .font(Tema.xs)
                .foregroundStyle(Tema.textSvag)
        }
        .task {
            let klient = OllamaKlient(bas: arkiv.inställningar.ollamaAdress)
            ollama = await klient.svarar()
            if ollama == true { antalLokala = (try? await klient.modeller())?.count }
        }
    }

    private var ollamastatus: String {
        switch ollama {
        case nil: "Kontrollerar …"
        case false: "Svarar inte. Starta Ollama eller hämta det."
        case true:
            switch antalLokala {
            case nil: "Igång"
            case 0: "Igång, men inga modeller är hämtade"
            case 1: "Igång, 1 modell hämtad"
            case let n?: "Igång, \(n) modeller hämtade"
            }
        }
    }

    private func rad(ikon: String, namn: String, status: String, ok: Bool) -> some View {
        HStack(spacing: Tema.a3) {
            Image(systemName: ikon)
                .foregroundStyle(Tema.textSvag)
                .frame(width: 20)
            Text(namn).font(Tema.sm.weight(.medium))
            Spacer()
            Text(status).font(Tema.xs).foregroundStyle(Tema.textDämpad)
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? Tema.lyckat : Tema.kantStark)
                .accessibilityLabel(ok ? "Klar" : "Saknas")
        }
        .padding(.horizontal, Tema.a3)
        .padding(.vertical, 8)
    }
}

// MARK: - Små delar

private struct Rubrik: View {
    let steg: Int
    let text: String

    var body: some View {
        HStack(spacing: Tema.a2) {
            Text("\(steg)")
                .font(Tema.mono(13, .semibold))
                .foregroundStyle(Tema.textPåPrimär)
                .frame(width: 26, height: 26)
                .background(Tema.primär, in: .circle)
            Text(text).font(Tema.sans(22, .semibold))
        }
    }
}

private struct Punkt: View {
    let ikon: String
    let rubrik: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: Tema.a3) {
            Image(systemName: ikon)
                .font(.system(size: 14))
                .foregroundStyle(Tema.primär)
                .frame(width: 28, height: 28)
                .background(Tema.primärDämpad, in: .rect(cornerRadius: Tema.radieMd))
            VStack(alignment: .leading, spacing: 2) {
                Text(rubrik).font(Tema.sm.weight(.semibold))
                Text(text)
                    .font(Tema.sm)
                    .foregroundStyle(Tema.textDämpad)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct Faktor: View {
    let tal: String
    let text: String
    var betonad = false

    var body: some View {
        VStack(spacing: 2) {
            Text(tal)
                .font(Tema.mono(22, .semibold))
                .foregroundStyle(betonad ? Tema.primär : Tema.text)
            Text(text).font(Tema.xs).foregroundStyle(Tema.textDämpad)
        }
        .frame(minWidth: 72)
        .padding(.vertical, Tema.a2)
        .padding(.horizontal, Tema.a2)
        .background(betonad ? Tema.primärDämpad : Tema.yta, in: .rect(cornerRadius: Tema.radieLg))
        .overlay(RoundedRectangle(cornerRadius: Tema.radieLg).strokeBorder(betonad ? Tema.primärRing : Tema.kant))
    }
}

// MARK: - Kom igång

/// Listan som visas i Resultat så länge provet saknar något.
struct KomIgångVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        let p = arkiv.valt
        let harDokument = !(p?.dokument.isEmpty ?? true)
        let harFråga = p?.frågor.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        let harModell = !(p?.modeller.isEmpty ?? true)

        VStack(alignment: .leading, spacing: Tema.a4) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Kom igång").font(Tema.sans(20, .semibold))
                Text("Svaren hamnar här när provet är kört.").font(Tema.sm).foregroundStyle(Tema.textDämpad)
            }
            VStack(alignment: .leading, spacing: 0) {
                Steg(nummer: 1, klar: harDokument, rubrik: "Lägg till dokument",
                     text: "Dra in pdf-, Word- eller textfiler i vänsterspalten.") {
                    Button("Välj filer …") { arkiv.visaFilväljare = true }.buttonStyle(.sekundär(.liten))
                    Button("Provtexterna") { arkiv.läggTillProvtexter() }.buttonStyle(.lätt)
                }
                Divider().padding(.leading, 48)
                Steg(nummer: 2, klar: harFråga, rubrik: "Skriv en eller flera frågor",
                     text: "Frågorna står under dokumenten. Varje fråga blir en egen kolumn i resultatet.") { EmptyView() }
                Divider().padding(.leading, 48)
                Steg(nummer: 3, klar: harModell, rubrik: "Välj modeller",
                     text: "På datorn via Ollama, eller i molnet med din egen nyckel.") {
                    Button("Lägg till modell …") { arkiv.visaModellväljare = true }.buttonStyle(.sekundär(.liten))
                }
                Divider().padding(.leading, 48)
                Steg(nummer: 4, klar: false, rubrik: "Kör provet",
                     text: "Varje modell svarar i tur och ordning, och du ser svaren komma.") {
                    Button("Kör provet") { arkiv.kör() }
                        .buttonStyle(.primär(.liten))
                        .disabled(arkiv.körs || !(harDokument && harFråga && harModell))
                }
            }
            .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
            .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))
            Button("Visa introduktionen igen") { arkiv.visaIntroduktion = true }
                .buttonStyle(.lätt)
        }
        .frame(maxWidth: 520)
        .padding(Tema.a8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private struct Steg<Knappar: View>: View {
        let nummer: Int
        let klar: Bool
        let rubrik: String
        let text: String
        @ViewBuilder var knappar: Knappar

        var body: some View {
            HStack(alignment: .top, spacing: Tema.a3) {
                ZStack {
                    Circle().fill(klar ? Tema.lyckat : Tema.ytaUpphöjd)
                    Circle().strokeBorder(klar ? .clear : Tema.kantStark)
                    if klar {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    } else {
                        Text("\(nummer)").font(Tema.mono(12, .semibold)).foregroundStyle(Tema.textDämpad)
                    }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(rubrik)
                        .font(Tema.sm.weight(.semibold))
                        .foregroundStyle(klar ? Tema.textDämpad : Tema.text)
                    Text(text)
                        .font(Tema.xs)
                        .foregroundStyle(Tema.textSvag)
                        .fixedSize(horizontal: false, vertical: true)
                    if !klar {
                        HStack(spacing: Tema.a2) { knappar }.padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Tema.a3)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Steg \(nummer): \(rubrik)\(klar ? ", klart" : "")")
        }
    }
}
