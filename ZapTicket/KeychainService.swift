import Foundation
import Security
import LocalAuthentication

struct Credentials: Codable {
    let email: String
    let apiToken: String
}

class KeychainService {
    static let shared = KeychainService()
    
    private let serviceIdentifier = "com.zapticket.jiraCredentials"
    private let keychainAccountKey = "jiraCredentials" // Single key for the credential blob
    
    private var cachedCredentials : Credentials? = nil
    
    private let authContext: LAContext = {
        let context = LAContext()
        context.localizedReason = "To access your Jira credentials"
        context.localizedFallbackTitle = "Use Password"
        return context
    }()
    
    private init() {}
    
    @discardableResult
    func save(credentials: Credentials) -> OSStatus {
        self.cachedCredentials = credentials
        
        guard let data = try? JSONEncoder().encode(credentials) else {
            print("KeychainService: Failed to encode credentials")
            return errSecParam
        }

        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.biometryCurrentSet],
            &error
        ) else {
            print("KeychainService: Failed to create access control: \(error?.takeRetainedValue().localizedDescription ?? "unknown error")")
            return errSecParam
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: keychainAccountKey,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: access
        ]

        let updateQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: keychainAccountKey
        ]
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessControl as String: access
        ]

        let status = SecItemUpdate(updateQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if status == errSecSuccess {
            print("KeychainService: Successfully updated credentials.")
            return status
        } else if status == errSecItemNotFound {
            let addStatus = SecItemAdd(query as CFDictionary, nil)
            if addStatus != errSecSuccess {
                print("KeychainService: Failed to add credentials: \(SecCopyErrorMessageString(addStatus, nil) ?? "Unknown error" as CFString)")
            } else {
                print("KeychainService: Successfully added credentials.")
            }
            return addStatus
        } else {
            print("KeychainService: Failed to save/update credentials: \(SecCopyErrorMessageString(status, nil) ?? "Unknown error" as CFString)")
            return status
        }
    }
    
    func loadCredentials() -> Credentials? {
        if cachedCredentials != nil {
            return cachedCredentials
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: keychainAccountKey,
            kSecReturnData as String: kCFBooleanTrue!,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: authContext
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        if status == errSecSuccess {
            if let data = item as? Data {
                do {
                    let credentials = try JSONDecoder().decode(Credentials.self, from: data)
                    print("KeychainService: Successfully loaded credentials.")
                    self.cachedCredentials = credentials
                    return credentials
                } catch {
                    print("KeychainService: Failed to decode credentials: \(error)")
                    return nil
                }
            }
        } else if status == errSecUserCanceled {
            print("KeychainService: User cancelled authentication.")
        } else if status == errSecAuthFailed {
            print("KeychainService: Authentication failed.")
        } else if status == errSecItemNotFound {
            print("KeychainService: Credentials not found.")
        } else {
            print("KeychainService: Failed to load credentials: \(SecCopyErrorMessageString(status, nil) ?? "Unknown error" as CFString)")
        }

        return nil
    }

    @discardableResult
    func deleteCredentials() -> OSStatus {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: keychainAccountKey
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status == errSecSuccess {
            print("KeychainService: Successfully deleted credentials.")
        } else if status == errSecItemNotFound {
            print("KeychainService: Credentials not found for deletion.")
        } else {
            print("KeychainService: Failed to delete credentials: \(SecCopyErrorMessageString(status, nil) ?? "Unknown error" as CFString)")
        }
        return status
    }
}
