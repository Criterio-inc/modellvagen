import Foundation

public enum Tokens {
    /// Svensk löptext ger ungefär 2,5 tecken per token i de modeller som
    /// mättes i modellprovet (22 300 tokens på 56 465 tecken). Används bara
    /// när tjänsten själv inte anger antalet.
    public static func uppskatta(_ text: String) -> Int {
        Int((Double(text.count) / 2.5).rounded(.up))
    }

    /// Kontextfönstret en modell på datorn behöver för ett dokument: texten,
    /// uppdraget, plats för svaret och lite marginal. Ollamas förval är 8 192
    /// tokens, och det som inte ryms klipps bort utan varning. Därför väljs
    /// fönstret efter dokumentet, i de steg Ollama hanterar bra.
    public static func fönster(tecken: Int, svar: Int = 4_096, tak: Int = 131_072) -> Int {
        let behov = Int((Double(tecken) / 2.4).rounded(.up)) + svar + 1_024
        for steg in [8_192, 16_384, 32_768, 65_536, 131_072] where steg >= behov {
            return min(steg, tak)
        }
        return tak
    }

    /// Sant när texten troligen inte ryms i fönstret.
    public static func rymsInte(tecken: Int, fönster: Int, svar: Int = 4_096) -> Bool {
        Int((Double(tecken) / 2.4).rounded(.up)) + svar > fönster
    }
}

/// Pris per miljon tokens, i amerikanska dollar.
public struct Pris: Codable, Hashable, Sendable {
    public var indata: Double
    public var utdata: Double

    public init(indata: Double, utdata: Double) {
        self.indata = indata
        self.utdata = utdata
    }

    public func kostnad(tokensIn: Int, tokensUt: Int) -> Double {
        (Double(tokensIn) * indata + Double(tokensUt) * utdata) / 1_000_000
    }
}

public enum Prislista {
    /// Anthropics listpriser enligt deras dokumentation, hämtade 2026-11-03.
    /// Priser ändras: användaren kan skriva in egna i inställningarna, och de
    /// går före de här. Övriga tjänster saknar inbyggda priser med flit,
    /// hellre inget pris än ett gammalt. OpenRouter anger kostnaden i svaret.
    public static let anthropic: [String: Pris] = [
        "claude-fable-5-2": Pris(indata: 8, utdata: 40),
        "claude-fable-5-1": Pris(indata: 10, utdata: 50),
        "claude-fable-5": Pris(indata: 10, utdata: 50),
        "claude-opus-5-5": Pris(indata: 4, utdata: 20),
        "claude-opus-5": Pris(indata: 5, utdata: 25),
        "claude-opus-4-8": Pris(indata: 5, utdata: 25),
        "claude-opus-4-7": Pris(indata: 5, utdata: 25),
        "claude-opus-4-6": Pris(indata: 5, utdata: 25),
        "claude-sonnet-5-5": Pris(indata: 2, utdata: 10),
        "claude-sonnet-5": Pris(indata: 2, utdata: 10),
        "claude-sonnet-4-6": Pris(indata: 3, utdata: 15),
        "claude-haiku-5-5": Pris(indata: 0.10, utdata: 0.50),
        "claude-haiku-4-5": Pris(indata: 1, utdata: 5),
    ]

    public static let prisdatum = "2026-11-03"

    /// Priset för en modell: först användarens eget, sedan det inbyggda.
    public static func pris(för modell: ModellRef, egna: [String: Pris]) -> Pris? {
        if let eget = egna[modell.id] { return eget }
        if modell.leverantör == .anthropic { return anthropic[modell.modell] }
        return nil
    }
}

/// En stabil blandning av svaren i den blinda granskningen. Samma prov och
/// samma dokument ger alltid samma ordning, så att «Svar B» är samma svar
/// när man kommer tillbaka. Swifts egen hashning byts vid varje start och
/// går därför inte att använda.
public enum Blindordning {
    public static func ordning<T>(_ saker: [T], frö: String) -> [T] {
        var tal = fnv1a(frö)
        var resultat = saker
        guard resultat.count > 1 else { return resultat }
        for i in stride(from: resultat.count - 1, to: 0, by: -1) {
            tal = tal &* 6364136223846793005 &+ 1442695040888963407
            let j = Int((tal >> 33) % UInt64(i + 1))
            resultat.swapAt(i, j)
        }
        return resultat
    }

    public static func bokstav(_ index: Int) -> String {
        let alfabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return index < alfabet.count ? String(alfabet[index]) : "\(index + 1)"
    }

    static func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100000001b3
        }
        return h
    }
}
