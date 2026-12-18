import Foundation

/// Var en modells svar räknas fram, och därmed vart dokumenten skickas.
public enum Plats: String, Codable, CaseIterable, Sendable {
    case datorn, eu, usa, globalt

    public var namn: String {
        switch self {
        case .datorn: "Datorn"
        case .eu: "EU"
        case .usa: "USA"
        case .globalt: "Varierar"
        }
    }

    /// Delpoängen för säkerhet i vågen. Bara datorn håller dokumentet helt
    /// inom er egen kontroll; EU-placering ger stöd av GDPR men lämnar ändå datorn.
    public var säkerhetspoäng: Double {
        switch self {
        case .datorn: 100
        case .eu: 50
        case .usa, .globalt: 20
        }
    }
}

/// Tjänsterna som Modellvågen kan fråga. Alla utom Ollama nås med en
/// API-nyckel som användaren själv lägger in.
public enum Leverantör: String, Codable, CaseIterable, Identifiable, Sendable {
    case anthropic, openai, gemini, mistral, openrouter, ollama

    public var id: String { rawValue }

    public var namn: String {
        switch self {
        case .anthropic: "Anthropic (Claude)"
        case .openai: "OpenAI"
        case .gemini: "Google Gemini"
        case .mistral: "Mistral"
        case .openrouter: "OpenRouter"
        case .ollama: "Ollama på datorn"
        }
    }

    public var kortnamn: String {
        switch self {
        case .anthropic: "Claude"
        case .openai: "OpenAI"
        case .gemini: "Gemini"
        case .mistral: "Mistral"
        case .openrouter: "OpenRouter"
        case .ollama: "Ollama"
        }
    }

    public var ärLokal: Bool { self == .ollama }
    public var behöverNyckel: Bool { !ärLokal }

    /// Var tjänsten i sitt standardläge behandlar det som skickas.
    /// OpenRouter skickar vidare till den leverantör som har modellen.
    public var plats: Plats {
        switch self {
        case .anthropic, .openai: .usa
        case .gemini, .openrouter: .globalt
        case .mistral: .eu
        case .ollama: .datorn
        }
    }

    public var standardadress: URL {
        switch self {
        case .anthropic: URL(string: "https://api.anthropic.com")!
        case .openai: URL(string: "https://api.openai.com/v1")!
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")!
        case .mistral: URL(string: "https://api.mistral.ai/v1")!
        case .openrouter: URL(string: "https://openrouter.ai/api/v1")!
        case .ollama: URL(string: "http://127.0.0.1:11434")!
        }
    }

    /// Sidan där man skapar en nyckel hos tjänsten.
    public var nyckelsida: URL? {
        switch self {
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .openai: URL(string: "https://platform.openai.com/api-keys")
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .mistral: URL(string: "https://console.mistral.ai/api-keys")
        case .openrouter: URL(string: "https://openrouter.ai/keys")
        case .ollama: nil
        }
    }

    /// Kontot i nyckelringen där nyckeln ligger.
    public var nyckelkonto: String { "modellvagen-\(rawValue)" }
}

/// En modell hos en leverantör, så som den valts till ett prov.
public struct ModellRef: Codable, Hashable, Identifiable, Sendable {
    public var leverantör: Leverantör
    public var modell: String
    public var visningsnamn: String?

    public init(leverantör: Leverantör, modell: String, visningsnamn: String? = nil) {
        self.leverantör = leverantör
        self.modell = modell
        self.visningsnamn = visningsnamn
    }

    public var id: String { "\(leverantör.rawValue)/\(modell)" }
    public var namn: String { visningsnamn ?? modell }

    /// Ollama kan också köra modeller i sitt eget moln (taggar med «cloud»),
    /// och en Ollama-adress kan peka mot en annan dator. Inget av det räknas
    /// som lokalt.
    public func körsLokalt(ollamaAdress: URL) -> Bool {
        guard leverantör.ärLokal else { return false }
        guard !modell.lowercased().contains("cloud") else { return false }
        return Adress.ärDatorn(ollamaAdress)
    }

    public func plats(ollamaAdress: URL) -> Plats {
        if leverantör.ärLokal { return körsLokalt(ollamaAdress: ollamaAdress) ? .datorn : .globalt }
        return leverantör.plats
    }
}

public enum Adress {
    /// Sant för adresser som bara når den egna datorn.
    public static func ärDatorn(_ url: URL) -> Bool {
        guard let värd = url.host(percentEncoded: false)?.lowercased() else { return false }
        return ["localhost", "127.0.0.1", "::1", "[::1]"].contains(värd)
    }
}
