import SwiftUI
import VagKarna

@main
struct ModellvagenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegat.self) private var delegat

    var body: some Scene {
        WindowGroup("Modellvågen") {
            Huvudvy()
                .temaRot()
                .frame(minWidth: 1000, minHeight: 640)
        }
        .defaultSize(width: 1240, height: 800)
    }
}

final class AppDelegat: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Utseende.tillämpa()
        _ = Tema.harTypsnitt
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
