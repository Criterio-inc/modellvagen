import Foundation

/// Proven och inställningarna, som JSON-filer på datorn. Bara den inloggade
/// användaren kan läsa dem.
public struct Lagring: Sendable {
    public let mapp: URL

    public init(mapp: URL? = nil) {
        self.mapp = mapp ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Modellvagen")
    }

    var provmapp: URL { mapp.appending(path: "prov") }
    var inställningsfil: URL { mapp.appending(path: "installningar.json") }

    static let kodare: JSONEncoder = {
        let k = JSONEncoder()
        k.outputFormatting = [.prettyPrinted, .sortedKeys]
        return k
    }()

    static let avkodare: JSONDecoder = {
        JSONDecoder()
    }()

    func förbered() throws {
        let fm = FileManager.default
        for m in [mapp, provmapp] where !fm.fileExists(atPath: m.path) {
            try fm.createDirectory(at: m, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
    }

    func skriv(_ data: Data, till url: URL) throws {
        try förbered()
        try data.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func allaProv() -> [Prov] {
        let filer = (try? FileManager.default.contentsOfDirectory(at: provmapp, includingPropertiesForKeys: nil)) ?? []
        return filer.filter { $0.pathExtension == "json" }
            .compactMap { try? Self.avkodare.decode(Prov.self, from: Data(contentsOf: $0)) }
            .sorted { $0.skapad > $1.skapad }
    }

    public func spara(_ prov: Prov) throws {
        try skriv(try Self.kodare.encode(prov), till: provmapp.appending(path: "\(prov.id.uuidString).json"))
    }

    public func taBort(_ id: UUID) {
        try? FileManager.default.removeItem(at: provmapp.appending(path: "\(id.uuidString).json"))
    }

    public func inställningar() -> Inställningar {
        guard let data = try? Data(contentsOf: inställningsfil),
              let i = try? Self.avkodare.decode(Inställningar.self, from: data) else { return Inställningar() }
        return i
    }

    public func spara(_ i: Inställningar) throws {
        try skriv(try Self.kodare.encode(i), till: inställningsfil)
    }
}
