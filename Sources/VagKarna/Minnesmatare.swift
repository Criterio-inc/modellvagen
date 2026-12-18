import Foundation

/// Mäter hur mycket minne en modell på datorn tar medan den svarar.
///
/// Två källor, och den högsta gäller: storleken Ollama själv anger i /api/ps,
/// och det faktiska minnet (RSS) i Ollamas körprocesser. I modellprovet låg
/// ibland den ena högst och ibland den andra.
public actor Minnesmätare {
    let klient: OllamaKlient
    let modell: String
    private var högst: Double = 0
    private var uppgift: Task<Void, Never>?

    public init(klient: OllamaKlient, modell: String) {
        self.klient = klient
        self.modell = modell
    }

    public func starta() {
        uppgift = Task { [weak self] in
            while !Task.isCancelled {
                await self?.mät()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Stoppar mätningen och ger det högsta värdet i GB, eller nil om inget mättes.
    public func stoppa() async -> Double? {
        await mät()
        uppgift?.cancel()
        uppgift = nil
        return högst > 0 ? högst / 1e9 : nil
    }

    private func mät() async {
        let enligtOllama = await klient.minnePerModell()[modell] ?? 0
        let rss = Self.körprocessernasMinne()
        högst = max(högst, enligtOllama, rss)
    }

    /// Summan av RSS för Ollamas körprocesser, i byte.
    static func körprocessernasMinne() -> Double {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-axo", "rss=,command="]
        let rör = Pipe()
        p.standardOutput = rör
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return 0 }
        let data = rör.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return summeraRSS(String(decoding: data, as: UTF8.self))
    }

    static func summeraRSS(_ utdata: String) -> Double {
        var summa = 0.0
        for rad in utdata.split(separator: "\n") {
            let delar = rad.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
            guard delar.count == 2, let kb = Double(delar[0]) else { continue }
            let kommando = delar[1].lowercased()
            if kommando.contains("ollama") && kommando.contains("runner") { summa += kb * 1024 }
        }
        return summa
    }

    /// Datorns hela arbetsminne i GB.
    public static var datornsMinneGB: Double { Double(ProcessInfo.processInfo.physicalMemory) / 1e9 }
}
