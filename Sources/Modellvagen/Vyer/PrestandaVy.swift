import SwiftUI
import Charts
import VagKarna

extension Tema {
    /// Diagramfärger i fast ordning, en per modell. Kontrollerade mot appens
    /// ljusa och mörka yta för färgblindhet. I ljust läge är kontrasten mot
    /// sanden låg för några, därför har varje diagram etiketter och en tabell.
    static let serier: [Color] = [
        dyn(0x257DE0, 0x338CED), dyn(0xF47230, 0xE76624), dyn(0x00B894, 0x00A888), dyn(0xF2A600, 0xD28E05),
        dyn(0xEE7FAC, 0xE24D8B), dyn(0x008A17, 0x0AAC23), dyn(0x6A4CE2, 0x9887EF), dyn(0xEC4647, 0xEB6263),
    ]
}

/// Prestanda: hur fort och hur tungt modellerna arbetar, utan betyg och utan säkerhet.
struct PrestandaVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tema.a5) {
                Inställningsrad()
                if let p = arkiv.valt {
                    let rader = Prestanda.sammanställ(p, ollamaAdress: arkiv.inställningar.ollamaAdress)
                    if rader.allSatisfy({ $0.klara == 0 }) {
                        tomt(p)
                    } else {
                        Toppkort(rader: rader.filter { $0.klara > 0 })
                        Tabell(rader: rader)
                        HStack(alignment: .top, spacing: Tema.a4) {
                            TidDiagram(rader: rader.filter { $0.total != nil })
                            FartDiagram(rader: rader.filter { $0.skrivfart != nil })
                        }
                        let skalning = Prestanda.skalning(p)
                        if Set(skalning.map(\.tecken)).count > 1 {
                            SkalDiagram(punkter: skalning, modeller: p.modeller)
                        } else {
                            Label("Lägg till dokument i olika längd, till exempel provtexterna, så syns hur tiden växer med dokumentet.",
                                  systemImage: "chart.line.uptrend.xyaxis")
                                .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                        }
                        SåMätsDet()
                    }
                }
            }
            .padding(Tema.a5)
        }
    }

    private func tomt(_ p: Prov) -> some View {
        VStack(spacing: Tema.a3) {
            Tomt(ikon: "gauge.with.dots.needle.50percent", rubrik: "Ingen prestanda att visa än",
                 text: "Kör provet så mäts tid, första ordet, skrivfart, minne och kostnad för varje modell. "
                     + "För en ren fartmätning räcker provtexterna: tre påhittade protokoll i olika längd.")
            if !p.dokument.contains(where: { $0.namn.hasPrefix("Provtext") }) {
                Button("Lägg till provtexterna") { arkiv.läggTillProvtexter() }
                    .buttonStyle(.sekundär)
                    .disabled(arkiv.körs)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Inställningar för mätningen

private struct Inställningsrad: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        @Bindable var arkiv = arkiv
        VStack(alignment: .leading, spacing: Tema.a3) {
            Label(Dator.beskrivning, systemImage: "cpu")
                .font(Tema.sm)
                .foregroundStyle(Tema.textDämpad)
            // Etiketterna får aldrig brytas mitt i ett ord. Räcker bredden inte till en rad
            // hamnar kallstarten på en egen rad, och i ett smalt fönster står valen under varandra.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tema.a5) { upprepningar; tänkande; kallstart; Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: Tema.a3) {
                    HStack(spacing: Tema.a5) { upprepningar; tänkande }
                    kallstart
                }
                VStack(alignment: .leading, spacing: Tema.a3) { upprepningar; tänkande; kallstart }
            }
            .disabled(arkiv.körs)
        }
    }

    private var upprepningar: some View {
        @Bindable var arkiv = arkiv
        return HStack(spacing: Tema.a2) {
            Text("Kör varje dokument").font(Tema.sm).foregroundStyle(Tema.textDämpad).fixedSize()
            Segmentval(val: $arkiv.inställningar.upprepningar, alternativ: [(1, "1 gång"), (3, "3 gånger"), (5, "5 gånger")])
        }
        .help("Fler körningar ger median och spridning. Första gången visar kallstarten.")
    }

    private var tänkande: some View {
        @Bindable var arkiv = arkiv
        return HStack(spacing: Tema.a2) {
            Text("Tänkande på datorn").font(Tema.sm).foregroundStyle(Tema.textDämpad).fixedSize()
            Segmentval(val: $arkiv.inställningar.tänkandePåDatorn,
                       alternativ: Inställningar.Tänkande.allCases.map { ($0, $0.namn) })
        }
        .help("Modeller som kan tänka gör det före svaret. Det tar tid och tokens, och mäts då med i tiden.")
    }

    private var kallstart: some View {
        @Bindable var arkiv = arkiv
        return Toggle("Kallstart för varje modell", isOn: $arkiv.inställningar.tömMinnetFöreModell)
            .toggleStyle(.checkbox)
            .font(Tema.sm)
            .fixedSize()
            .help("Töm Ollamas minne före varje ny modell, så att den mäts ensam och från början.")
    }
}

// MARK: - De bästa i varje mått

private struct Toppkort: View {
    let rader: [Prestandarad]

    var body: some View {
        HStack(spacing: Tema.a3) {
            kort("Snabbast svar", rader.min(by: mindre(\.total?.median)), värde: { Tal.sek($0.total?.median) })
            kort("Först med första ordet", rader.min(by: mindre(\.förstaOrd?.median)), värde: { Tal.sek($0.förstaOrd?.median) })
            kort("Högst skrivfart", rader.max(by: mindre(\.skrivfart?.median, saknas: -1)), värde: { Tal.fart($0.skrivfart?.median) })
            kort("Minst minne", rader.filter { $0.minneGB != nil }.min(by: mindre(\.minneGB)), värde: { Tal.gb($0.minneGB) })
        }
    }

    private func mindre(_ v: KeyPath<Prestandarad, Double?>, saknas: Double = .infinity) -> (Prestandarad, Prestandarad) -> Bool {
        { ($0[keyPath: v] ?? saknas) < ($1[keyPath: v] ?? saknas) }
    }

    private func kort(_ rubrik: String, _ rad: Prestandarad?, värde: (Prestandarad) -> String) -> some View {
        Kort {
            Gruppnamn(text: rubrik)
            if let rad {
                Text(värde(rad)).font(Tema.mono(20, .semibold))
                Text(rad.modell.namn).font(Tema.sm).foregroundStyle(Tema.textDämpad).lineLimit(1)
            } else {
                Text("–").font(Tema.mono(20, .semibold)).foregroundStyle(Tema.textSvag)
                Text("Inget mätt").font(Tema.sm).foregroundStyle(Tema.textSvag)
            }
        }
    }
}

// MARK: - Tabellen

private struct Tabell: View {
    let rader: [Prestandarad]

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            Gruppnamn(text: "Alla mätvärden")
            ScrollView(.horizontal) {
                Grid(alignment: .trailing, horizontalSpacing: Tema.a4, verticalSpacing: Tema.a2) {
                    GridRow {
                        rubrik("Modell", .leading)
                        rubrik("Plats", .leading)
                        rubrik("Tid, median"); rubrik("Kortast–längst"); rubrik("Spridning")
                        rubrik("Första ordet"); rubrik("Skrivfart"); rubrik("Inläsning")
                        rubrik("Kallstart"); rubrik("Minne"); rubrik("Kostnad per körning"); rubrik("Lyckade")
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(rader) { r in
                        GridRow {
                            Text(r.modell.namn).font(Tema.sm.weight(.medium)).lineLimit(1).frame(maxWidth: 200, alignment: .leading)
                                .gridColumnAlignment(.leading)
                            Platsbricka(plats: r.plats).gridColumnAlignment(.leading)
                            tal(Tal.sek(r.total?.median))
                            tal(r.total.map { "\(Format.sekunder($0.min))–\(Format.sekunder($0.max))" } ?? "–")
                            tal(Tal.procent(r.spridning))
                            tal(Tal.sek(r.förstaOrd?.median))
                            tal(Tal.fart(r.skrivfart?.median) + (r.tänkte ? " *" : ""))
                            tal(Tal.fart(r.inläsningsfart?.median))
                            tal(Tal.sek(r.kallstartSek))
                            tal(Tal.gb(r.minneGB))
                            tal(Tal.usd(r.kostnadPerKörning))
                            tal(r.försök == 0 ? "–" : "\(r.klara) av \(r.försök)")
                                .foregroundStyle(r.klara < r.försök ? Tema.fara : Tema.text)
                        }
                    }
                }
                .padding(Tema.a3)
            }
            .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
            .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))
            if rader.contains(where: \.tänkte) {
                Text("* Modellen tänkte före svaret. Tänkandet räknas in i tiden men syns inte i svaret.")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
        }
    }

    private func rubrik(_ t: String, _ j: HorizontalAlignment = .trailing) -> some View {
        Text(t).font(Tema.sans(11.5, .semibold)).foregroundStyle(Tema.textDämpad).gridColumnAlignment(j)
    }

    private func tal(_ t: String) -> some View {
        Text(t).font(Tema.mono(12.5)).lineLimit(1)
    }
}

// MARK: - Diagrammen

private struct Diagramram<Innehåll: View>: View {
    let rubrik: String
    let undertext: String
    @ViewBuilder var innehåll: Innehåll

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            Text(rubrik).font(Tema.md.weight(.semibold))
            Text(undertext).font(Tema.xs).foregroundStyle(Tema.textSvag)
            innehåll.padding(.top, Tema.a2)
        }
        .padding(Tema.a4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
        .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))
    }
}

private extension View {
    func diskretaAxlar() -> some View {
        self
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Tema.kantSvag)
                    AxisValueLabel().font(Tema.mono(10)).foregroundStyle(Tema.textSvag)
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisValueLabel().font(Tema.sans(11)).foregroundStyle(Tema.textDämpad)
                }
            }
    }
}

/// Mediantiden per modell, med ett streck från kortaste till längsta körningen.
private struct TidDiagram: View {
    let rader: [Prestandarad]
    @State private var vald: String?

    var body: some View {
        Diagramram(rubrik: "Tid per körning", undertext: "Stapeln är medianen, strecket går från kortaste till längsta körningen.") {
            Chart(rader) { r in
                if let t = r.total {
                    BarMark(xStart: .value("Från", 0), xEnd: .value("Median", t.median), y: .value("Modell", r.modell.namn),
                            height: .fixed(14))
                        .cornerRadius(4)
                        .foregroundStyle(Tema.primär.opacity(vald == nil || vald == r.modell.namn ? 1 : 0.35))
                        .annotation(position: .trailing, spacing: 6) {
                            if vald == r.modell.namn {
                                Text("\(Format.sekunder(t.median)), \(Format.sekunder(t.min))–\(Format.sekunder(t.max))")
                                    .font(Tema.mono(11)).foregroundStyle(Tema.text)
                            }
                        }
                    if t.antal > 1 {
                        RuleMark(xStart: .value("Kortast", t.min), xEnd: .value("Längst", t.max), y: .value("Modell", r.modell.namn))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                            .foregroundStyle(Tema.text.opacity(0.55))
                    }
                }
            }
            .chartYSelection(value: $vald)
            .diskretaAxlar()
            .chartXAxisLabel("sekunder", alignment: .trailing)
            .frame(height: max(120, CGFloat(rader.count) * 34))
        }
    }
}

/// Skrivfarten per modell.
private struct FartDiagram: View {
    let rader: [Prestandarad]
    @State private var vald: String?

    var body: some View {
        Diagramram(rubrik: "Skrivfart", undertext: "Tokens per sekund när svaret skrivs. Högre är snabbare.") {
            Chart(rader) { r in
                if let f = r.skrivfart {
                    BarMark(xStart: .value("Från", 0), xEnd: .value("Tokens per sekund", f.median), y: .value("Modell", r.modell.namn),
                            height: .fixed(14))
                        .cornerRadius(4)
                        .foregroundStyle(Tema.primär.opacity(vald == nil || vald == r.modell.namn ? 1 : 0.35))
                        .annotation(position: .trailing, spacing: 6) {
                            if vald == r.modell.namn {
                                Text(Tal.fart(f.median)).font(Tema.mono(11)).foregroundStyle(Tema.text)
                            }
                        }
                }
            }
            .chartYSelection(value: $vald)
            .diskretaAxlar()
            .chartXAxisLabel("tokens per sekund", alignment: .trailing)
            .frame(height: max(120, CGFloat(rader.count) * 34))
        }
    }
}

/// Hur tiden växer med dokumentets längd, en linje per modell.
private struct SkalDiagram: View {
    let punkter: [Skalpunkt]
    let modeller: [ModellRef]
    @State private var valtX: Int?

    var body: some View {
        // Färgen följer modellen och dess plats i provet, inte rangordningen.
        let med = Array(modeller.filter { m in punkter.contains { $0.modell == m } }.prefix(Tema.serier.count))
        let namn = med.map(\.namn)
        let färger = med.compactMap { m in modeller.firstIndex(of: m).map { Tema.serier[$0 % Tema.serier.count] } }
        let synliga = punkter.filter { med.contains($0.modell) }
        let längder = Array(Set(synliga.map(\.tecken))).sorted()
        let närmast = valtX.flatMap { x in längder.min { abs($0 - x) < abs($1 - x) } }

        Diagramram(rubrik: "Tid mot dokumentets längd",
                   undertext: "Mediantiden för varje dokument. En brant linje betyder att modellen tappar fart med längre texter.") {
            Chart {
                ForEach(synliga) { p in
                    LineMark(x: .value("Tecken", p.tecken), y: .value("Sekunder", p.totalSek))
                        .foregroundStyle(by: .value("Modell", p.modell.namn))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.linear)
                    PointMark(x: .value("Tecken", p.tecken), y: .value("Sekunder", p.totalSek))
                        .foregroundStyle(by: .value("Modell", p.modell.namn))
                        .symbolSize(64)
                }
                if let x = närmast {
                    RuleMark(x: .value("Tecken", x))
                        .foregroundStyle(Tema.kantStark)
                        .annotation(position: .top, alignment: .leading, overflowResolution: .init(x: .fit, y: .disabled)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Tal.tecken(x)).font(Tema.sans(11, .semibold))
                                ForEach(synliga.filter { $0.tecken == x }.sorted { $0.totalSek < $1.totalSek }) { p in
                                    Text("\(p.modell.namn): \(Format.sekunder(p.totalSek))").font(Tema.mono(11))
                                }
                            }
                            .padding(Tema.a2)
                            .background(Tema.ytaÖver, in: .rect(cornerRadius: Tema.radieMd))
                            .overlay(RoundedRectangle(cornerRadius: Tema.radieMd).strokeBorder(Tema.kant))
                        }
                }
            }
            .chartForegroundStyleScale(domain: namn, range: färger)
            .chartXSelection(value: $valtX)
            .chartLegend(position: .bottom, alignment: .leading, spacing: Tema.a3)
            .chartXAxis {
                AxisMarks(values: längder) { v in
                    AxisGridLine().foregroundStyle(Tema.kantSvag)
                    AxisValueLabel { if let n = v.as(Int.self) { Text(Tal.tecken(n)) } }
                        .font(Tema.mono(10)).foregroundStyle(Tema.textSvag)
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Tema.kantSvag)
                    AxisValueLabel().font(Tema.mono(10)).foregroundStyle(Tema.textSvag)
                }
            }
            .chartYAxisLabel("sekunder")
            .frame(height: 260)
        }
    }
}

// MARK: - Förklaringen

private struct SåMätsDet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            Gruppnamn(text: "Så mäts det")
            Group {
                Text("**Tid** räknas från anropet till sista ordet, och **första ordet** till det första synliga ordet i svaret. Det är den väntan du själv känner.")
                Text("**Skrivfart** kommer från Ollamas egen mätning för modeller på datorn. För molnmodeller räknas den från första ordet till sista, och där ingår nätet.")
                Text("**Inläsning** är hur fort modellen läser dokumentet, och **kallstart** hur lång tid det tog att ladda modellen i minnet. Med kallstart för varje modell töms minnet först, så att alla börjar lika.")
                Text("**Minne** mäts medan modellen arbetar, som det högsta av vad Ollama anger och vad dess processer faktiskt tar. **Kostnad** kommer från tjänsten eller från prislistan.")
                Text("Kör varje dokument flera gånger för att se **spridningen**. Molnet varierar med belastningen, datorn med värme och vad mer som körs.")
            }
            .font(Tema.sm)
            .foregroundStyle(Tema.textDämpad)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 760, alignment: .leading)
    }
}
