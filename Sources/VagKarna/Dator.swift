import Foundation

/// Datorn som proven körs på. Visas med prestandan, eftersom samma modell
/// går olika fort på olika datorer.
public enum Dator {
    public static var processor: String {
        var storlek = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &storlek, nil, 0)
        guard storlek > 0 else { return "Okänd processor" }
        var buffert = [CChar](repeating: 0, count: storlek)
        sysctlbyname("machdep.cpu.brand_string", &buffert, &storlek, nil, 0)
        return String(cString: buffert)
    }

    /// Minnet i hela GB, som Apple anger det.
    public static var minneGB: Int { Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded()) }

    public static var beskrivning: String { "\(processor), \(minneGB) GB minne" }
}
