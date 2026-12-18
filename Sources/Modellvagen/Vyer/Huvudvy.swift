import SwiftUI
import VagKarna

/// Flikarna. Samtalet med vågen ligger under alla fyra.
enum Flik: String, CaseIterable, Identifiable {
    case resultat, prestanda, granska, väg

    var id: String { rawValue }

    var namn: String {
        switch self {
        case .resultat: "Resultat"
        case .prestanda: "Prestanda"
        case .granska: "Granska blint"
        case .väg: "Väg"
        }
    }
}

struct Huvudvy: View {
    @Environment(Arkiv.self) private var arkiv
    @SceneStorage("modellvagen.flik") private var flik: Flik = .resultat

    var body: some View {
        HStack(spacing: 0) {
            Sidopanel()
                .frame(width: 290)
            Divider()
            VStack(spacing: 0) {
                verktygsrad
                Divider()
                Group {
                    switch flik {
                    case .resultat: ResultatVy()
                    case .prestanda: PrestandaVy()
                    case .granska: GranskaVy()
                    case .väg: VägVy()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                SamtalVy()
            }
        }
        .background(Tema.bg)
        .sheet(isPresented: Binding(get: { arkiv.visaIntroduktion }, set: { arkiv.visaIntroduktion = $0 }),
               onDismiss: { arkiv.introduktionStängd() }) {
            IntroduktionVy().environment(arkiv).temaRot()
        }
        .alert("Modellvågen", isPresented: Binding(get: { arkiv.meddelande != nil }, set: { if !$0 { arkiv.meddelande = nil } })) {
            Button("OK") { arkiv.meddelande = nil }
        } message: {
            Text(arkiv.meddelande ?? "")
        }
    }

    private var verktygsrad: some View {
        HStack(spacing: Tema.a3) {
            Segmentval(val: $flik, alternativ: Flik.allCases.map { ($0, $0.namn) })
            Spacer()
            if let p = arkiv.valt {
                let känsliga = p.dokument.filter(\.känsligt).count
                if känsliga > 0 {
                    Bricka(text: känsliga == 1 ? "1 känsligt dokument" : "\(känsliga) känsliga dokument", ikon: "lock.fill",
                           färg: Tema.varning, bakgrund: Tema.varningDämpad)
                        .help("Känsliga dokument läses bara av modeller på datorn. Molnmodellerna spärras för dem.")
                }
            }
        }
        .padding(.horizontal, Tema.a4)
        .padding(.vertical, Tema.a3)
    }
}
