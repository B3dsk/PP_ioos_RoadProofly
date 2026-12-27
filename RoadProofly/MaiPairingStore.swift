import Foundation
import Security

enum MaiPairingStore {
    private static func query(_ host: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "sk.b3d.roadproofly.70mai",
         kSecAttrAccount as String: host]
    }

    static func read(_ host: String) throws -> String? {
        var request = query(host)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = item as? Data, let token = String(data: bytes, encoding: .utf8) else {
            throw MaiCamera.Failure("Uložené párovanie sa nepodarilo načítať z Kľúčenky.")
        }
        return token
    }

    static func save(_ token: String, host: String) throws {
        let key = query(host)
        let attributes: [String: Any] = [kSecValueData as String: Data(token.utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let result = SecItemUpdate(key as CFDictionary, attributes as CFDictionary)
        if result == errSecSuccess { return }
        guard result == errSecItemNotFound,
              SecItemAdd(key.merging(attributes) { _, value in value } as CFDictionary, nil) == errSecSuccess else {
            throw MaiCamera.Failure("Párovanie sa nepodarilo uložiť do Kľúčenky.")
        }
    }
}
