import SwiftUI
import VagKarna

/// Väg: du bestämmer vad som väger tyngst, och vågen rangordnar modellerna.
struct VägVy: View {
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        if let p = arkiv.valt {
            HStack(alignment: .top, spacing: 0) {
                ScrollView { Reglage(vikter: p.vikter).padding(Tema.a5) }
                    .frame(width: 340)
                    .background(Tema.yta)
                Divider()
                ScrollView { Rangordning(prov: p).padding(Tema.a5) }
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct Reglage: View {
    let vikter: Vikter
    @Environment(Arkiv.self) private var arkiv

    private static let profiler: [(namn: String, vikter: Vikter, hjälp: String)] = [
        ("Säkerhet först", .säkerhetFörst, "Var dokumenten behandlas väger tyngst, sedan kvaliteten"),
        ("Kvalitet först", .kvalitetFörst, "Dina betyg väger tyngst"),
        ("Prestanda", .prestanda, "Bara tid, tillgänglighet och kostnad, utan betyg och säkerhet"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a5) {
            VStack(alignment: .leading, spacing: Tema.a2) {
                Gruppnamn(text: "Färdiga profiler")
                FlödesLayout(mellanrum: Tema.a2) {
                    ForEach(Self.profiler, id: \.namn) { profil in
                        let vald = samma(profil.vikter)
                        Button(profil.namn) {
                            arkiv.ändra { p in
                                let känsligt = p.vikter.känsligtUppdrag
                                p.vikter = profil.vikter
                                p.vikter.känsligtUppdrag = känsligt
                            }
                        }
                        .buttonStyle(Knapp(sort: vald ? .primär : .sekundär, storlek: .liten))
                        .help(profil.hjälp)
                    }
                }
            }

            VStack(alignment: .leading, spacing: Tema.a3) {
                Gruppnamn(text: "Vad väger tyngst för dig?")
                ForEach(Egenskap.allCases) { e in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(e.namn).font(Tema.sm.weight(.medium))
                            Text(e.förklaring).font(Tema.xs).foregroundStyle(Tema.textSvag)
                            Spacer()
                            Text("\(Int(vikter.vikt(för: e)))").font(Tema.mono(12)).foregroundStyle(Tema.textDämpad)
                        }
                        Slider(value: Binding(get: { vikter.vikt(för: e) }, set: { v in arkiv.ändra { $0.vikter.sätt(e, v.rounded()) } }),
                               in: 0...100)
                            .controlSize(.small)
                            .accessibilityLabel("Vikt för \(e.namn.lowercased())")
                    }
                }
            }

            VStack(alignment: .leading, spacing: Tema.a2) {
                Toggle(isOn: Binding(get: { vikter.känsligtUppdrag }, set: { v in arkiv.ändra { $0.vikter.känsligtUppdrag = v } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Uppdraget gäller känsliga dokument").font(Tema.sm.weight(.medium))
                        Text("Då räknas bara modeller som körs på datorn, oavsett hur bra molnet är.")
                            .font(Tema.xs).foregroundStyle(Tema.textSvag)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(Tema.a3)
            .background(vikter.känsligtUppdrag ? Tema.varningDämpad : Tema.ytaUpphöjd, in: .rect(cornerRadius: Tema.radieLg))
        }
    }

    private func samma(_ v: Vikter) -> Bool {
        Egenskap.allCases.allSatisfy { vikter.vikt(för: $0) == v.vikt(för: $0) }
    }
}

private struct Rangordning: View {
    let prov: Prov
    @Environment(Arkiv.self) private var arkiv

    var body: some View {
        let vägning = Vågen.väg(prov, ollamaAdress: arkiv.inställningar.ollamaAdress)
        VStack(alignment: .leading, spacing: Tema.a4) {
            if vägning.isEmpty {
                Tomt(ikon: "scalemass", rubrik: "Inga modeller att väga",
                     text: "Lägg till modeller och kör provet. Sätt gärna betyg också, annars väger bara mätvärdena.")
            } else {
                if !vägning.contains(where: { $0.bedömda > 0 }) && (prov.vikter.kvalitet > 0 || prov.vikter.språk > 0) {
                    Label("Inga svar är bedömda än, så kvalitet och språk räknas inte. Sätt betyg under Resultat eller Granska blint.",
                          systemImage: "info.circle")
                        .font(Tema.sm).foregroundStyle(Tema.info)
                }
                ForEach(Array(vägning.enumerated()), id: \.element.id) { i, v in
                    Vägningsrad(plats: v.total == nil ? nil : i + 1, vägning: v, vikter: prov.vikter)
                }
                SåRäknas()
            }
        }
        .frame(maxWidth: 820, alignment: .leading)
    }
}

private struct Vägningsrad: View {
    let plats: Int?
    let vägning: Vägning
    let vikter: Vikter

    var body: some View {
        HStack(alignment: .top, spacing: Tema.a4) {
            Text(plats.map { "\($0)" } ?? "–")
                .font(Tema.mono(18, .semibold))
                .foregroundStyle(plats == 1 ? Tema.primär : Tema.textSvag)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: Tema.a2) {
                HStack {
                    Text(vägning.modell.namn).font(Tema.md.weight(.semibold)).lineLimit(1)
                    Platsbricka(plats: vägning.plats)
                    Spacer()
                    if let t = vägning.total {
                        Text("\(Int(t.rounded()))").font(Tema.mono(22, .semibold))
                        Text("av 100").font(Tema.xs).foregroundStyle(Tema.textSvag)
                    }
                }
                if let u = vägning.utesluten {
                    Label(u, systemImage: vägning.plats == .datorn ? "minus.circle" : "lock.fill")
                        .font(Tema.sm).foregroundStyle(Tema.varning)
                }
                Grid(alignment: .leading, horizontalSpacing: Tema.a2, verticalSpacing: 4) {
                    ForEach(Egenskap.allCases) { e in
                        let vikt = vikter.vikt(för: e)
                        GridRow {
                            Text(e.namn).font(Tema.xs).foregroundStyle(vikt == 0 ? Tema.textSvag : Tema.textDämpad)
                            Delstapel(värde: vägning.delar[e], dämpad: vikt == 0 || vägning.utesluten != nil)
                            Text(vägning.delar[e].map { "\(Int($0.rounded()))" } ?? "–")
                                .font(Tema.mono(11)).foregroundStyle(Tema.textSvag)
                                .frame(width: 26, alignment: .trailing)
                        }
                    }
                }
                Text("\(vägning.klara) lyckade svar, \(vägning.bedömda) bedömda")
                    .font(Tema.xs).foregroundStyle(Tema.textSvag)
            }
        }
        .padding(Tema.a4)
        .background(Tema.yta, in: .rect(cornerRadius: Tema.radieXl))
        .overlay(RoundedRectangle(cornerRadius: Tema.radieXl).strokeBorder(plats == 1 ? Tema.primär : Tema.kant))
        .opacity(vägning.utesluten == nil ? 1 : 0.75)
    }
}

private struct Delstapel: View {
    let värde: Double?
    let dämpad: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Tema.ytaUpphöjd)
                if let v = värde {
                    Capsule()
                        .fill(dämpad ? Tema.textSvag.opacity(0.5) : Tema.primär)
                        .frame(width: max(4, g.size.width * v / 100))
                }
            }
        }
        .frame(height: 6)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

private struct SåRäknas: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            Gruppnamn(text: "Så räknas poängen")
            Group {
                Text("Varje egenskap ger 0–100, och totalen är snittet viktat efter dina reglage. En egenskap utan underlag, som betyg du inte satt, räknas inte alls.")
                Text("**Säkerhet**: datorn 100, EU 50, USA och okänt 20. **Kvalitet**: dina betyg för träffsäkerhet och struktur, minus 15 för lite påhittat och 40 för mycket. **Språk**: ditt språkbetyg.")
                Text("**Tid**: den snabbaste modellen får 100 och de andra i proportion, för total tid och första ordet. **Tillgänglighet**: på datorn efter hur stor del av minnet modellen tar, i molnet 70, gånger andelen lyckade körningar. **Kostnad**: datorn 100, i molnet från 100 vid en tiondels cent till 0 vid en dollar per körning.")
            }
            .font(Tema.xs)
            .foregroundStyle(Tema.textDämpad)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
