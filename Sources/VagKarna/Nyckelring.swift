import Foundation
import Security

/// API-nycklarna i macOS-nyckelringen. En nyckel läses bara när den ska
/// skickas till sin tjänst, och visas aldrig i gränssnittet.
public enum Nyckelring {
    static let tjänst = "se.critero.modellvagen"

    private static func fråga(_ l: Leverantör) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: tjänst,
         kSecAttrAccount as String: l.nyckelkonto]
    }

    public static func nyckel(för l: Leverantör) -> String? {
        var f = fråga(l)
        f[kSecReturnData as String] = true
        f[kSecMatchLimit as String] = kSecMatchLimitOne
        var resultat: AnyObject?
        guard SecItemCopyMatching(f as CFDictionary, &resultat) == errSecSuccess,
              let data = resultat as? Data else { return nil }
        let s = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }

    public static func harNyckel(_ l: Leverantör) -> Bool {
        var f = fråga(l)
        f[kSecReturnAttributes as String] = true
        return SecItemCopyMatching(f as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    public static func spara(_ nyckel: String, för l: Leverantör) -> Bool {
        let ren = nyckel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ren.isEmpty else { return false }
        SecItemDelete(fråga(l) as CFDictionary)
        var f = fråga(l)
        f[kSecValueData as String] = Data(ren.utf8)
        f[kSecAttrLabel as String] = "Modellvågen: \(l.kortnamn)"
        f[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        return SecItemAdd(f as CFDictionary, nil) == errSecSuccess
    }

    public static func taBort(_ l: Leverantör) {
        SecItemDelete(fråga(l) as CFDictionary)
    }
}
