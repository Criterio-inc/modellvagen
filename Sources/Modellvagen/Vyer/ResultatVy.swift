import SwiftUI
import VagKarna

/// Resultat: modeller mot dokument och frågor i ett rutnät, och svaret i en inspektör.
struct ResultatVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        if let p = arkiv.valt, !p.dokument.isEmpty, !p.modeller.isEmpty {
            HStack(spacing: 0) {
                ScrollView([.horizontal, .vertical]) {
                    Rutnät(prov: p)
                        .padding(Tema.a5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                Inspektör(prov: p)
                    .frame(width: 370)
                    .background(Tema.yta)
            }
        } else {
            ScrollView { KomIgångVy() }
        }
    }
}

// MARK: - Rutnätet

private struct Rutnät: View {
    let prov: Prov
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        let flera = prov.frågor.count > 1
        Grid(alignment: .leading, horizontalSpacing: Tema.a2, verticalSpacing: Tema.a2) {
            GridRow {
                Text("")
                ForEach(prov.dokument) { d in
                    HStack(spacing: 4) {
                        if d.känsligt { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Tema.varning) }
                        Text(d.namn).lineLimit(1).truncationMode(.middle)
                    }
                    .font(Tema.sans(12, .semibold))
                    .foregroundStyle(Tema.textDämpad)
                    .frame(minWidth: 124, maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, flera ? 4 : 0)
                    .overlay(alignment: .bottom) { if flera { Rectangle().fill(Tema.kant).frame(height: 1) } }
                    .help(d.namn)
                    .gridCellColumns(prov.frågor.count)
                }
                Text("Kostnad").font(Tema.sans(12, .semibold)).foregroundStyle(Tema.textDämpad).frame(width: 56, alignment: .trailing)
                    .help("Summan för alla körningar, i USD")
                Text("Betyg").font(Tema.sans(12, .semibold)).foregroundStyle(Tema.textDämpad).frame(width: 48, alignment: .trailing)
                    .help("Snittet av dina betyg, 1–5")
            }
            if flera {
                GridRow {
                    Text("")
                    ForEach(prov.dokument) { d in
                        ForEach(Array(prov.frågor.enumerated()), id: \.element.id) { i, f in
                            Text(f.text.isEmpty ? "Fråga \(i + 1)" : "\(i + 1). \(f.text)")
                                .font(Tema.xs)
                                .foregroundStyle(f.text.isEmpty ? Tema.textSvag : Tema.textDämpad)
                                .lineLimit(2)
                                .frame(width: 124, alignment: .topLeading)
                                .help(f.text)
                        }
                    }
                    Text(""); Text("")
                }
            }
            ForEach(prov.modeller) { m in
                GridRow {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(m.namn).font(Tema.sm.weight(.medium)).lineLimit(1).truncationMode(.middle)
                        Platsbricka(plats: m.plats(ollamaAdress: arkiv.inställningar.ollamaAdress))
                    }
                    .frame(width: 140, alignment: .leading)
                    ForEach(prov.dokument) { d in
                        ForEach(prov.frågor) { f in
                            Ruta(prov: prov, dokument: d, fråga: f, modell: m)
                        }
                    }
                    Text(kostnad(m))
                        .font(Tema.mono(12))
                        .foregroundStyle(Tema.textDämpad)
                        .frame(width: 56, alignment: .trailing)
                    Text(betyg(m))
                        .font(Tema.mono(12))
                        .foregroundStyle(Tema.textDämpad)
                        .frame(width: 48, alignment: .trailing)
                }
            }
        }
    }

    private func kostnad(_ m: ModellRef) -> String {
        if m.körsLokalt(ollamaAdress: arkiv.inställningar.ollamaAdress) { return "0" }
        let c = prov.allaKörningar(för: m).compactMap { $0.mätning?.kostnadUSD }
        return c.isEmpty ? "–" : Format.usd(c.reduce(0, +)).replacingOccurrences(of: " USD", with: "")
    }

    private func betyg(_ m: ModellRef) -> String {
        let snitt = prov.körningar(för: m).compactMap(\.bedömning.snitt)
        guard !snitt.isEmpty else { return "–" }
        return String(format: "%.1f", snitt.reduce(0, +) / Double(snitt.count)).replacingOccurrences(of: ".", with: ",")
    }
}

private struct Ruta: View {
    let prov: Prov
    let dokument: Dokument
    let fråga: Fråga
    let modell: ModellRef
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        let cell = Cellval(dokument: dokument.id, fråga: fråga.id, modell: modell)
        let vald = arkiv.valdCell == cell
        Button { arkiv.valdCell = vald ? nil : cell } label: {
            innehåll
                .padding(.horizontal, Tema.a2)
                .frame(width: 124, height: 52, alignment: .leading)
                .background(vald ? Tema.primärDämpad : Tema.yta, in: .rect(cornerRadius: Tema.radieLg))
                .overlay(RoundedRectangle(cornerRadius: Tema.radieLg).strokeBorder(vald ? Tema.primär : Tema.kant))
                .contentShape(.rect(cornerRadius: Tema.radieLg))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Kör den här rutan igen") { arkiv.kör(modeller: [modell], dokument: [dokument.id], frågor: [fråga.id]) }
                .disabled(arkiv.körs || fråga.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @ViewBuilder private var innehåll: some View {
        let s = arkiv.status
        let cell = Cellval(dokument: dokument.id, fråga: fråga.id, modell: modell)
        let alla = prov.allaKörningar(för: modell).filter { $0.dokumentID == dokument.id && prov.frågaID(för: $0) == fråga.id }
        if let s, cell.gäller(s.nuvarande) {
            HStack(spacing: Tema.a2) {
                ProgressView().controlSize(.small)
                Text(s.förbereder ? "Förbereder" : s.text.isEmpty ? "Läser" : "Skriver")
                    .font(Tema.sm).foregroundStyle(Tema.textDämpad)
            }
        } else if let s, alla.isEmpty, s.kvar.contains(where: cell.gäller) {
            Label("I kö", systemImage: "clock").font(Tema.sm).foregroundStyle(Tema.textSvag)
        } else if let k = alla.last {
            let klara = alla.filter { $0.läge == .klar }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: k.läge.ikon).font(.system(size: 10, weight: .bold)).foregroundStyle(k.läge.färg)
                    if k.läge == .klar || !klara.isEmpty, let tid = Spann(klara.compactMap { $0.mätning?.totalSek }) {
                        Text(Format.sekunder(tid.median)).font(Tema.mono(13, .medium)).lineLimit(1).minimumScaleFactor(0.75)
                        if tid.antal > 1 { Text("×\(tid.antal)").font(Tema.mono(10)).foregroundStyle(Tema.textSvag) }
                    } else {
                        Text(k.läge.namn).font(Tema.sm.weight(.medium)).foregroundStyle(k.läge.färg)
                    }
                    if k.anmärkning != nil && k.läge == .klar {
                        Image(systemName: "exclamationmark.circle").font(.system(size: 10)).foregroundStyle(Tema.varning)
                    }
                }
                if let snitt = k.bedömning.snitt {
                    HStack(spacing: 2) {
                        ForEach(1...5, id: \.self) { n in
                            Circle().fill(Double(n) <= snitt.rounded() ? Tema.primär : Tema.kantStark).frame(width: 6, height: 6)
                        }
                    }
                } else if k.läge == .klar {
                    Text("Inte bedömd").font(Tema.xs).foregroundStyle(Tema.textSvag)
                } else if k.läge == .spärrad {
                    Text("Känsligt dokument").font(Tema.xs).foregroundStyle(Tema.textSvag)
                }
            }
        } else {
            Text("–").font(Tema.sm).foregroundStyle(Tema.textSvag)
        }
    }
}

// MARK: - Inspektören

private struct Inspektör: View {
    let prov: Prov
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        // Utan val följer inspektören körningen som pågår.
        let cell = arkiv.valdCell ?? arkiv.status.map { Cellval($0.nuvarande) }
        if let cell, let dok = prov.dokument(cell.dokument), let fråga = prov.fråga(cell.fråga), prov.modeller.contains(cell.modell) {
            Innehåll(prov: prov, dokument: dok, fråga: fråga, modell: cell.modell)
                .id(cell)
        } else {
            Tomt(ikon: "text.magnifyingglass", rubrik: "Välj en ruta",
                 text: "Klicka på en ruta i rutnätet för att läsa svaret, se mätvärdena och sätta ditt betyg.")
        }
    }

    private struct Innehåll: View {
        let prov: Prov
        let dokument: Dokument
        let fråga: Fråga
        let modell: ModellRef
        @Environment(Arkiv.self) private var arkiv

        var body: some View {
            let cell = Cellval(dokument: dokument.id, fråga: fråga.id, modell: modell)
            let alla = prov.allaKörningar(för: modell).filter { $0.dokumentID == dokument.id && prov.frågaID(för: $0) == fråga.id }
            let körning = prov.körning(dokument: dokument.id, modell: modell, fråga: fråga.id)
            let pågår = arkiv.status.map { cell.gäller($0.nuvarande) } ?? false

            ScrollView {
                VStack(alignment: .leading, spacing: Tema.a4) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(modell.namn).font(Tema.lg.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Platsbricka(plats: modell.plats(ollamaAdress: arkiv.inställningar.ollamaAdress))
                        }
                        Text("på \(dokument.namn)").font(Tema.sm).foregroundStyle(Tema.textDämpad).lineLimit(1)
                    }

                    if prov.frågor.count > 1 || körning?.frågetext.map({ $0 != fråga.text }) == true {
                        VStack(alignment: .leading, spacing: 4) {
                            Gruppnamn(text: prov.frågor.count > 1 ? "Fråga \(prov.nummer(fråga.id) ?? 1)" : "Frågan")
                            Text(fråga.text.isEmpty ? "Frågan saknar text." : fråga.text)
                                .font(Tema.sm)
                                .textSelection(.enabled)
                            if let gammal = körning?.frågetext, gammal != fråga.text {
                                Label("Svaret gäller den tidigare lydelsen: «\(gammal)»", systemImage: "clock.arrow.circlepath")
                                    .font(Tema.xs)
                                    .foregroundStyle(Tema.varning)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Tema.a3)
                        .background(Tema.ytaUpphöjd, in: .rect(cornerRadius: Tema.radieLg))
                    }

                    if pågår, let s = arkiv.status {
                        Kort {
                            HStack(spacing: Tema.a2) {
                                ProgressView().controlSize(.small)
                                Text(s.förbereder ? "Tömmer minnet så att modellen startar kall …" : "Svaret kommer …")
                                    .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                            }
                            if !s.text.isEmpty {
                                Markdowntext(text: s.text)
                            }
                        }
                    } else if let k = körning {
                        if let m = k.mätning { mätvärden(m, alla: alla) }
                        if let fel = k.fel {
                            Kort {
                                Label(fel, systemImage: "exclamationmark.triangle").font(Tema.sm).foregroundStyle(Tema.fara)
                            }
                        }
                        if let a = k.anmärkning {
                            Label(a, systemImage: k.läge == .spärrad ? "lock.fill" : "exclamationmark.circle")
                                .font(Tema.sm).foregroundStyle(Tema.varning)
                        }
                        if !k.svar.isEmpty {
                            VStack(alignment: .leading, spacing: Tema.a2) {
                                HStack {
                                    Gruppnamn(text: "Svaret")
                                    Spacer()
                                    Button {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(k.svar, forType: .string)
                                    } label: { Label("Kopiera", systemImage: "doc.on.doc") }
                                        .buttonStyle(.lätt)
                                }
                                Markdowntext(text: k.svar)
                            }
                        }
                        if k.läge == .klar {
                            VStack(alignment: .leading, spacing: Tema.a2) {
                                Gruppnamn(text: "Din bedömning")
                                Bedömningsform(körning: k)
                            }
                            .padding(Tema.a3)
                            .background(Tema.ytaUpphöjd, in: .rect(cornerRadius: Tema.radieXl))
                        }
                        Button("Kör igen") { arkiv.kör(modeller: [modell], dokument: [dokument.id], frågor: [fråga.id]) }
                            .buttonStyle(.sekundär)
                            .disabled(arkiv.körs)
                    } else {
                        Text("Inte körd än.").font(Tema.sm).foregroundStyle(Tema.textDämpad)
                        Button("Kör den här rutan") { arkiv.kör(modeller: [modell], dokument: [dokument.id], frågor: [fråga.id]) }
                            .buttonStyle(.sekundär)
                            .disabled(arkiv.körs || fråga.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(Tema.a4)
            }
        }

        private func mätvärden(_ m: Mätning, alla: [Körning]) -> some View {
            let klara = alla.filter { $0.läge == .klar }
            let tid = Spann(klara.compactMap { $0.mätning?.totalSek })
            return VStack(alignment: .leading, spacing: Tema.a2) {
                Gruppnamn(text: klara.count > 1 ? "Mätt, senaste av \(klara.count) körningar" : "Mätt")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
                    Mätchip(etikett: "Tid", värde: Tal.sek(m.totalSek), hjälp: "Från anropet till sista ordet")
                    if let t = tid, t.antal > 1 {
                        Mätchip(etikett: "Median", värde: Tal.sek(t.median), hjälp: "Mellan \(Format.sekunder(t.min)) och \(Format.sekunder(t.max))")
                    }
                    Mätchip(etikett: "Första ordet", värde: Tal.sek(m.förstaOrdSek), hjälp: "Tiden tills svaret började synas")
                    Mätchip(etikett: "Skrivfart", värde: Tal.fart(m.tokensPerSek))
                    Mätchip(etikett: "Tokens in", värde: Tal.heltal(m.tokensIn), hjälp: m.uppskattat ? "Uppskattat ur texten" : nil)
                    Mätchip(etikett: "Tokens ut", värde: Tal.heltal(m.tokensUt), hjälp: m.uppskattat ? "Uppskattat ur texten" : nil)
                    if let l = m.laddningSek, l > 0.5 { Mätchip(etikett: "Inläsning av modellen", värde: Tal.sek(l)) }
                    if let g = m.minneGB { Mätchip(etikett: "Minne", värde: Tal.gb(g)) }
                    if let f = m.fönster { Mätchip(etikett: "Fönster", värde: Format.heltal(f)) }
                    Mätchip(etikett: "Kostnad", värde: Tal.usd(m.kostnadUSD), hjälp: m.kostnadUSD == nil ? "Priset är okänt. Lägg in det under Inställningar." : nil)
                }
                if m.uppskattat {
                    Text("Tjänsten angav inte alla tokens, så några är uppskattade ur texten.")
                        .font(Tema.xs).foregroundStyle(Tema.textSvag)
                }
            }
        }
    }
}
