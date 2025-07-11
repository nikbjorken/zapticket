//
//  KeychainService.swift
//  ZapTicket
//
//  Created by Nik on 2025-07-11.
//


// MARK: - KeychainService
import Foundation
import Security // Don't forget to import Security framework for Keychain access

class KeychainService {
    static let shared = KeychainService() // Singleton instance

    // A unique identifier for your app's items in the Keychain
    private let serviceIdentifier = "com.zapticket.jiraCredentials"

    private init() {} // Private initializer to enforce singleton usage

    /// Saves a value to the Keychain.
    /// - Parameters:
    ///   - key: The key to identify the stored item (e.g., "jiraEmail", "jiraApiToken").
    ///   - value: The string value to store.
    /// - Returns: OSStatus indicating success or failure.
    @discardableResult
    func save(key: String, value: String) -> OSStatus {
        let data = value.data(using: .utf8)!
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        // First, delete any existing item for this key to ensure it's updated cleanly
        SecItemDelete(query as CFDictionary)

        // Then, add the new item
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("KeychainService: Failed to save \(key) (status: \(status)): \(SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error")")
        }
        return status
    }

    /// Loads a value from the Keychain.
    /// - Parameter key: The key of the item to load.
    /// - Returns: The loaded string value, or nil if not found or an error occurred.
    func load(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key,
            kSecReturnData as String: kCFBooleanTrue!, // Request data back
            kSecMatchLimit as String: kSecMatchLimitOne // Request only one match
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        if status == errSecSuccess {
            if let data = item as? Data, let value = String(data: data, encoding: .utf8) {
                return value
            }
        } else if status != errSecItemNotFound {
            print("KeychainService: Failed to load \(key) (status: \(status)): \(SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error")")

        }
        return nil
    }
    
    /// Deletes a value from the Keychain.
    /// - Parameter key: The key of the item to delete.
    /// - Returns: OSStatus indicating success or failure.
    @discardableResult
    func delete(key: String) -> OSStatus {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            print("KeychainService: Failed to delete \(key) (status: \(status)): \(SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error")")

        }
        return status
    }
}
