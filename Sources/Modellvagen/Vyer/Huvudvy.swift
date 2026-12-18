import SwiftUI
import VagKarna

/// Flikarna: Resultat, Granska blint och Väg. Samtalet med vågen finns under alla tre.
enum Flik: String, CaseIterable, Identifiable {
    case resultat, granska, väg

    var id: String { rawValue }

    var namn: String {
        switch self {
        case .resultat: "Resultat"
        case .granska: "Granska blint"
        case .väg: "Väg"
        }
    }
}

struct Huvudvy: View {
    @State private var flik: Flik = .resultat

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Segmentval(val: $flik, alternativ: Flik.allCases.map { ($0, $0.namn) })
                Spacer()
            }
            .padding(Tema.a4)
            Divider()
            Spacer()
            Text("Modellvågen")
                .font(Tema.sans(28, .bold))
            Text("Lägg till dokument och modeller för att börja.")
                .foregroundStyle(Tema.textDämpad)
            Spacer()
        }
        .background(Tema.bg)
    }
}
