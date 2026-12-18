import SwiftUI
import VagKarna

/// Granska blint: svaren på ett dokument och en fråga sida vid sida, utan
/// modellnamn och mätvärden, så att betygen inte färgas av vem som skrev.
struct GranskaVy: View {
    @Environment(Arkiv.self) private var arkiv
    @State private var valtDokument: UUID?
    @State private var valdFråga: UUID?
    @State private var visaModeller = false

    var body: some View {
        if let p = arkiv.valt {
            let medSvar = p.dokument.filter { d in !frågorMedSvar(p, d).isEmpty }
            if medSvar.isEmpty {
                Tomt(ikon: "eye.slash", rubrik: "Inga svar att granska än",
                     text: "När provet är kört visas svaren här utan modellnamn. Sätt dina betyg först och se sedan vem som skrev vad.")
            } else {
                let dok = medSvar.first { $0.id == valtDokument } ?? medSvar[0]
                let frågor = frågorMedSvar(p, dok)
                let fråga = frågor.first { $0.id == valdFråga } ?? frågor[0]
                VStack(alignment: .leading, spacing: 0) {
                    huvud(p, dokument: dok, alla: medSvar, fråga: fråga, frågor: frågor)
                        .padding(.horizontal, Tema.a5)
                        .padding(.vertical, Tema.a3)
                    if p.frågor.count > 1 {
                        Text(fråga.text)
                            .font(Tema.sm)
                            .foregroundStyle(Tema.textDämpad)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Tema.a5)
                            .padding(.bottom, Tema.a3)
                    }
                    Divider()
                    svaren(p, dokument: dok, fråga: fråga)
                }
                .onChange(of: arkiv.valtID) { valtDokument = nil; valdFråga = nil; visaModeller = false }
            }
        }
    }

    /// Frågorna som minst en modell har svarat på för dokumentet.
    private func frågorMedSvar(_ p: Prov, _ d: Dokument) -> [Fråga] {
        p.frågor.filter { f in p.modeller.contains { p.körning(dokument: d.id, modell: $0, fråga: f.id)?.läge == .klar } }
    }

    private func blinda(_ p: Prov, _ d: Dokument, _ f: Fråga) -> [Körning] {
        let klara = p.modeller.compactMap { p.körning(dokument: d.id, modell: $0, fråga: f.id) }.filter { $0.läge == .klar }
        // Varje fråga får sin egen ordning, så att bokstäverna inte avslöjar
        // samma modell från fråga till fråga. Första frågan behåller den gamla.
        let frö = p.id.uuidString + d.id.uuidString + (f.id == p.frågor.first?.id ? "" : f.id.uuidString)
        return Blindordning.ordning(klara, frö: frö)
    }

    private func huvud(_ p: Prov, dokument d: Dokument, alla: [Dokument], fråga f: Fråga, frågor: [Fråga]) -> some View {
        let svar = blinda(p, d, f)
        let bedömda = svar.filter(\.bedömning.ärBedömd).count
        return HStack(spacing: Tema.a4) {
            Picker("Dokument", selection: Binding(get: { d.id }, set: { valtDokument = $0; visaModeller = false })) {
                ForEach(alla) { Text($0.namn).tag($0.id) }
            }
            .labelsHidden()
            .frame(maxWidth: 240)
            if p.frågor.count > 1 {
                Picker("Fråga", selection: Binding(get: { f.id }, set: { valdFråga = $0; visaModeller = false })) {
                    ForEach(frågor) { q in Text("Fråga \(p.nummer(q.id) ?? 1)").tag(q.id) }
                }
                .labelsHidden()
                .frame(maxWidth: 140)
                .help("Svaren på en fråga i taget")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("\(bedömda) av \(svar.count) svar bedömda").font(Tema.sm).foregroundStyle(Tema.textDämpad)
                ProgressView(value: Double(bedömda), total: Double(max(1, svar.count)))
                    .frame(width: 160)
            }
            Spacer()
            Toggle(isOn: $visaModeller) { Label("Visa modellerna", systemImage: visaModeller ? "eye" : "eye.slash") }
                .toggleStyle(.button)
                .buttonStyle(.sekundär)
                .help("Visa vilken modell som skrev vilket svar, med mätvärden")
        }
    }

    private func svaren(_ p: Prov, dokument d: Dokument, fråga f: Fråga) -> some View {
        let svar = blinda(p, d, f)
        let spärrade = p.modeller.filter { p.körning(dokument: d.id, modell: $0, fråga: f.id)?.läge == .spärrad }
        let utan = p.modeller.filter { m in
            guard let k = p.körning(dokument: d.id, modell: m, fråga: f.id) else { return false }
            return k.läge == .fel || k.läge == .avböjd || k.läge == .avbruten
        }
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Tema.a4) {
                ForEach(Array(svar.enumerated()), id: \.element.id) { i, k in
                    Svarskort(körning: k, bokstav: Blindordning.bokstav(i), visaModell: visaModeller)
                }
                if !spärrade.isEmpty || !utan.isEmpty {
                    VStack(alignment: .leading, spacing: Tema.a3) {
                        if !spärrade.isEmpty {
                            Kort {
                                Label("Spärrade", systemImage: "lock.fill").font(Tema.sm.weight(.semibold)).foregroundStyle(Tema.varning)
                                Text(spärrade.count == 1
                                     ? "En molnmodell fick inte läsa dokumentet, eftersom det är märkt som känsligt."
                                     : "\(spärrade.count) molnmodeller fick inte läsa dokumentet, eftersom det är märkt som känsligt.")
                                    .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                                if visaModeller { Text(spärrade.map(\.namn).joined(separator: ", ")).font(Tema.xs).foregroundStyle(Tema.textSvag) }
                            }
                        }
                        if !utan.isEmpty {
                            Kort {
                                Label("Utan svar", systemImage: "exclamationmark.triangle").font(Tema.sm.weight(.semibold)).foregroundStyle(Tema.fara)
                                Text(utan.count == 1 ? "En modell gav inget svar. Se Resultat för felet."
                                                     : "\(utan.count) modeller gav inget svar. Se Resultat för felen.")
                                    .font(Tema.sm).foregroundStyle(Tema.textDämpad)
                            }
                        }
                    }
                    .frame(width: 260)
                }
            }
            .padding(Tema.a5)
        }
    }
}

private struct Svarskort: View {
    let körning: Körning
    let bokstav: String
    let visaModell: Bool
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Svar \(bokstav)").font(Tema.lg.weight(.semibold))
                Spacer()
                if körning.bedömning.ärBedömd {
                    Bricka(text: "Bedömt", ikon: "checkmark", färg: Tema.lyckat, bakgrund: Tema.lyckatDämpad)
                }
            }
            if visaModell {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(körning.modell.namn).font(Tema.sm.weight(.medium)).lineLimit(1)
                        Platsbricka(plats: körning.modell.plats(ollamaAdress: arkiv.inställningar.ollamaAdress))
                    }
                    if let m = körning.mätning {
                        Text("\(Tal.sek(m.totalSek)), \(Tal.fart(m.tokensPerSek)), \(Tal.usd(m.kostnadUSD))")
                            .font(Tema.mono(11)).foregroundStyle(Tema.textSvag)
                    }
                }
                .transition(.opacity)
            }
            ScrollView {
                Markdowntext(text: körning.svar)
            }
            .frame(minHeight: 200, maxHeight: .infinity)
            Divider()
            Bedömningsform(körning: körning)
        }
        .padding(Tema.a4)
        .frame(width: 400)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
        .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(Tema.kant))
        .animation(.easeOut(duration: 0.2), value: visaModell)
    }
}
