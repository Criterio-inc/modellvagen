import SwiftUI
import VagKarna

/// Frågorna till modellerna. Varje modell får varje fråga om varje dokument,
/// i ett eget anrop, så att svaren kan bedömas var för sig.
struct Frågelista: View {
    @Environment(Arkiv.self) private var arkiv
    @FocusState private var fokus: UUID?
    @State private var attTaBort: Fråga?

    var body: some View {
        VStack(alignment: .leading, spacing: Tema.a2) {
            HStack {
                Gruppnamn(text: "Frågor till modellerna")
                Spacer()
                Button { fokus = arkiv.läggTillFråga() } label: { Image(systemName: "plus") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Tema.textDämpad)
                    .disabled(arkiv.körs)
                    .help("Lägg till en fråga")
            }
            if let p = arkiv.valt {
                ForEach(Array(p.frågor.enumerated()), id: \.element.id) { i, f in
                    rad(f, nummer: i + 1, ensam: p.frågor.count == 1)
                }
                Text(p.frågor.count > 1
                     ? "Varje modell svarar på varje fråga om varje dokument, i ett eget anrop."
                     : "Skriv vad modellerna ska göra eller svara på. Fler frågor lägger du till med plustecknet.")
                    .font(Tema.xs)
                    .foregroundStyle(Tema.textSvag)
            }
        }
        .confirmationDialog(attTaBort.map { "Ta bort fråga \(arkiv.valt?.nummer($0.id) ?? 0)?" } ?? "",
                            isPresented: Binding(get: { attTaBort != nil }, set: { if !$0 { attTaBort = nil } }),
                            titleVisibility: .visible, presenting: attTaBort) { f in
            Button("Ta bort frågan och svaren", role: .destructive) { arkiv.taBortFråga(f.id) }
        } message: { f in
            let n = arkiv.svar(på: f.id)
            Text(n == 1 ? "Svaret på frågan och ditt betyg på det försvinner också."
                        : "De \(n) svaren på frågan och dina betyg på dem försvinner också.")
        }
    }

    private func rad(_ f: Fråga, nummer: Int, ensam: Bool) -> some View {
        HStack(alignment: .top, spacing: Tema.a2) {
            Text("\(nummer)")
                .font(Tema.mono(11, .semibold))
                .foregroundStyle(Tema.textDämpad)
                .frame(width: 20, height: 20)
                .background(Tema.yta, in: .circle)
                .overlay(Circle().strokeBorder(Tema.kant))
                .padding(.top, 6)
            TextField(nummer == 1 ? "Vad ska modellerna göra med dokumenten?" : "Skriv en fråga om dokumenten",
                      text: Binding(get: { f.text }, set: { arkiv.ändraFråga(f.id, $0) }),
                      axis: .vertical)
                .lineLimit(1...7)
                .textFieldStyle(.plain)
                .font(Tema.sm)
                .focused($fokus, equals: f.id)
                .padding(Tema.a2)
                .background(Tema.yta, in: .rect(cornerRadius: Tema.radieMd))
                .overlay(RoundedRectangle(cornerRadius: Tema.radieMd)
                    .strokeBorder(fokus == f.id ? Tema.primär : Tema.kant))
                .disabled(arkiv.körs)
                .accessibilityLabel("Fråga \(nummer)")
            if !ensam {
                Button { taBort(f) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Tema.textSvag)
                .padding(.top, 9)
                .disabled(arkiv.körs)
                .help("Ta bort frågan")
                .accessibilityLabel("Ta bort fråga \(nummer)")
            }
        }
        .contextMenu {
            Button("Kör bara den här frågan") { arkiv.kör(frågor: [f.id]) }.disabled(arkiv.körs)
            if !ensam {
                Divider()
                Button("Ta bort frågan", role: .destructive) { taBort(f) }.disabled(arkiv.körs)
            }
        }
    }

    /// Frågor utan svar tas bort direkt, andra efter en fråga.
    private func taBort(_ f: Fråga) {
        if arkiv.svar(på: f.id) == 0 { arkiv.taBortFråga(f.id) } else { attTaBort = f }
    }
}
