import SwiftUI
import VagKarna

@main
struct ModellvagenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegat.self) private var delegat
    @State private var arkiv = Arkiv()

    var body: some Scene {
        Window("Modellvågen", id: "huvud") {
            Huvudvy()
                .environment(arkiv)
                .temaRot()
                .frame(minWidth: 1100, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nytt prov") { arkiv.nyttProv() }
                    .keyboardShortcut("n")
                    .disabled(arkiv.körs)
                Divider()
                Button("Lägg till dokument …") { arkiv.visaFilväljare = true }
                    .keyboardShortcut("o")
                    .disabled(arkiv.körs)
                Button("Lägg till provtexterna") { arkiv.läggTillProvtexter() }
                    .disabled(arkiv.körs)
                Button("Lägg till modell …") { arkiv.visaModellväljare = true }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                    .disabled(arkiv.körs)
            }
            CommandMenu("Prov") {
                Button("Kör provet") { arkiv.kör() }
                    .keyboardShortcut("r")
                    .disabled(arkiv.körs || (arkiv.valt?.dokument.isEmpty ?? true) || (arkiv.valt?.modeller.isEmpty ?? true))
                Button("Avbryt körningen") { arkiv.avbryt() }
                    .keyboardShortcut(".")
                    .disabled(!arkiv.körs)
            }
        }

        Settings {
            InställningarVy()
                .environment(arkiv)
                .temaRot()
        }
    }
}

final class AppDelegat: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Utseende.tillämpa()
        _ = Tema.harTypsnitt
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
