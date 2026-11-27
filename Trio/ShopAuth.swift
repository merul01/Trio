import CommonCrypto
import CryptoKit
import Darwin
import Foundation
#if canImport(TrioMatcher)
import TrioMatcher
#endif
#if (DEBUG || TRIO_LOCAL_TRIAL) && canImport(TrioMatcherDiagnostics)
import TrioMatcherDiagnostics
#endif

enum ShopAuthError: LocalizedError {
    case invalidEmail, shortPassword, duplicate, invalidCredentials, signedOut, storage
    case invalidAddress, wrongCode, expiredCode, usedCode, tooManyAttempts

    var errorDescription: String? {
        switch self {
        case .invalidEmail: return "Enter a valid email address."
        case .shortPassword: return "Use a password with at least eight characters."
        case .duplicate: return "An account already exists for this email. Sign in instead."
        case .invalidCredentials: return "Check your email address and password."
        case .signedOut: return "Sign in again to continue."
        case .invalidAddress: return "Complete the delivery address before saving it."
        case .storage: return "Your local account could not be opened or saved. Please try again."
        case .wrongCode: return "That code didn’t match. Try again."
        case .expiredCode: return "This code has expired. Request a new code."
        case .usedCode: return "This code has already been used. Request a new code."
        case .tooManyAttempts: return "This code has reached its attempt limit. Request a new code."
        }
    }
}

private struct AccountProfile: Codable {
    let termsVersion: Int
    let termsAcceptedAt: Date
    var deliveryAddress: DeliveryAddress?
    var matcherState: Data?
    var studyID: UUID?
    // Older encrypted records stored their enrollment directly in this field.
    var baseline: TrialSample?
}

#if canImport(TrioMatcher)
private extension TrialSample {
    var signal: trio_signal {
        trio_signal(trackpad_x: trackpadX, trackpad_y: trackpadY, button_x: buttonX,
                    button_y: buttonY, pressure: pressure, duration: duration)
    }
}

private extension AccountProfile {
    func state() throws -> Data {
        if let matcherState { return matcherState }
        var bytes = Data(count: trio_model_size())
        let result = bytes.withUnsafeMutableBytes { buffer in
            if var signal = baseline?.signal {
                return trio_model_init(buffer.baseAddress, buffer.count, &signal)
            }
            return trio_model_init(buffer.baseAddress, buffer.count, nil)
        }
        guard result == 1 else { throw ShopAuthError.storage }
        return bytes
    }

    func matches(_ sample: TrialSample) throws -> Bool {
        var input = sample.signal
        let result = try state().withUnsafeBytes { buffer in
            trio_model_matches(buffer.baseAddress, buffer.count, &input)
        }
        guard result >= 0 else { throw ShopAuthError.storage }
        return result == 1
    }

    mutating func learn(_ sample: TrialSample, afterCode: Bool) throws -> Bool {
        var input = sample.signal
        var bytes = try state()
        let result = bytes.withUnsafeMutableBytes { buffer in
            trio_model_learn(buffer.baseAddress, buffer.count, &input, afterCode ? 1 : 0)
        }
        guard result >= 0 else { throw ShopAuthError.storage }
        guard result == 1 else { return false }
        matcherState = bytes
        baseline = nil
        studyID = studyID ?? UUID()
        return true
    }

    func summary() throws -> Data? {
        guard let studyID else { return nil }
        var count: UInt64 = 0
        var meanError = 0.0
        let result = try state().withUnsafeBytes { buffer in
            trio_model_calibration(buffer.baseAddress, buffer.count, &count, &meanError)
        }
        guard result >= 0 else { throw ShopAuthError.storage }
        guard result == 1 else { return nil }
        struct Summary: Encodable {
            let format = 1
            let participant: UUID
            let authenticatedPresses: UInt64
            let meanAbsolutePressureError: Double
        }
        let summary = Summary(participant: studyID, authenticatedPresses: count, meanAbsolutePressureError: meanError)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(summary)
    }
}
#endif

private struct SealedAccount: Codable {
    let version: Int
    let salt: Data
    let ciphertext: Data
}

@MainActor
final class ShopAuth {
    private let directory: URL
    private var session: (email: String, key: SymmetricKey)?

    init(directory: URL? = nil) {
        self.directory = directory ?? URL.applicationSupportDirectory
            .appending(path: "TrioShop/Accounts", directoryHint: .isDirectory)
    }

    static func normalizedEmail(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func lock() {
        session = nil
    }

    func register(email input: String, password: String, sample: TrialSample?) throws {
        let email = Self.normalizedEmail(input)
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
              !parts[1].hasPrefix("."), !parts[1].hasSuffix("."),
              !email.contains(where: \.isWhitespace) else { throw ShopAuthError.invalidEmail }
        guard password.count >= 8 else { throw ShopAuthError.shortPassword }

        let url = accountURL(email)
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        let key = try deriveKey(password: password, salt: salt)
        var profile = AccountProfile(termsVersion: 1, termsAcceptedAt: Date())
        #if canImport(TrioMatcher)
        profile.studyID = UUID()
        profile.baseline = sample
        profile.matcherState = try profile.state()
        profile.baseline = nil
        #endif
        try whileWritingAccounts {
            guard !FileManager.default.fileExists(atPath: url.path) else { throw ShopAuthError.duplicate }
            try save(profile, email: email, key: key, salt: salt)
        }
        session = (email, key)
    }

    func checkPassword(email input: String, password: String) throws {
        session = nil
        let email = Self.normalizedEmail(input)
        let record = try read(email)
        let key = try deriveKey(password: password, salt: record.salt)
        _ = try decrypt(record, email: email, key: key)
        session = (email, key)
    }

    func matches(email input: String, sample: TrialSample?) throws -> Bool {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        #if canImport(TrioMatcher)
        guard let sample else { return false }
        return try decrypt(read(email), email: email, key: key).matches(sample)
        #else
        _ = key
        return false
        #endif
    }

    func developerComparison(email input: String, sample: TrialSample) throws -> String {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        #if (DEBUG || TRIO_LOCAL_TRIAL) && canImport(TrioMatcher) && canImport(TrioMatcherDiagnostics)
        let profile = try decrypt(read(email), email: email, key: key)
        var signal = sample.signal
        let reasons = try profile.state().withUnsafeBytes { buffer in
            trio_model_differences(buffer.baseAddress, buffer.count, &signal)
        }
        guard reasons >= 0 else { throw ShopAuthError.storage }
        if reasons == 0 { return "" }
        if reasons == TRIO_DIAG_NO_ENROLLMENT { return "This account has no enrolled trackpad click yet." }
        if reasons == TRIO_DIAG_INVALID_SAMPLE { return "The click did not contain a usable measurement." }
        var measures: [String] = []
        if reasons & TRIO_DIAG_PRESSURE != 0 { measures.append("force") }
        if reasons & TRIO_DIAG_TRACKPAD != 0 { measures.append("physical trackpad position") }
        if reasons & TRIO_DIAG_BUTTON != 0 { measures.append("click position within the button") }
        if reasons & TRIO_DIAG_DURATION != 0 { measures.append("hold duration") }
        guard !measures.isEmpty else { return "" }
        return "Outside the enrolled range for " + measures.formatted(.list(type: .and)) + "."
        #else
        _ = key
        return ""
        #endif
    }

    func learn(email input: String, sample: TrialSample?, afterCode: Bool) throws {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        #if canImport(TrioMatcher)
        guard let sample else { return }
        try whileWritingAccounts {
            let record = try read(email)
            var profile = try decrypt(record, email: email, key: key)
            if try profile.learn(sample, afterCode: afterCode) {
                try save(profile, email: email, key: key, salt: record.salt)
            }
        }
        #else
        _ = key
        #endif
    }

    func savedDeliveryAddress(email input: String) throws -> DeliveryAddress? {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        return try decrypt(read(email), email: email, key: key).deliveryAddress
    }

    func saveDeliveryAddress(_ address: DeliveryAddress, email input: String) throws {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        let normalized = address.normalized
        guard normalized.isComplete else { throw ShopAuthError.invalidAddress }
        try whileWritingAccounts {
            let record = try read(email)
            // Patch only the address. Older accounts can still carry fields from an earlier matcher.
            let clear = try decryptedData(record, email: email, key: key)
            guard var fields = try JSONSerialization.jsonObject(with: clear) as? [String: Any] else {
                throw ShopAuthError.storage
            }
            fields["deliveryAddress"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(normalized))
            let updated = try JSONSerialization.data(withJSONObject: fields)
            try savePayload(updated, email: email, key: key, salt: record.salt)
        }
    }

    func calibrationSummary(email input: String) throws -> Data? {
        let email = Self.normalizedEmail(input)
        let key = try sessionKey(email)
        #if canImport(TrioMatcher)
        return try decrypt(read(email), email: email, key: key).summary()
        #else
        _ = key
        return nil
        #endif
    }

    private func sessionKey(_ email: String) throws -> SymmetricKey {
        guard let session, session.email == email else { throw ShopAuthError.signedOut }
        return session.key
    }

    private func accountURL(_ email: String) -> URL {
        let digest = SHA256.hash(data: Data(email.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: name + ".account")
    }

    private func read(_ email: String) throws -> SealedAccount {
        let url = accountURL(email)
        guard FileManager.default.fileExists(atPath: url.path) else { throw ShopAuthError.invalidCredentials }
        guard let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(SealedAccount.self, from: data),
              record.version == 1, record.salt.count == 16 else { throw ShopAuthError.storage }
        return record
    }

    // The authenticated ciphertext doubles as the password verifier. Bind it to the
    // account identity, and retain the derived key only for the current session.
    private func decrypt(_ record: SealedAccount, email: String, key: SymmetricKey) throws -> AccountProfile {
        try JSONDecoder().decode(AccountProfile.self, from: decryptedData(record, email: email, key: key))
    }

    private func decryptedData(_ record: SealedAccount, email: String, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: record.ciphertext)
        guard let clear = try? AES.GCM.open(box, using: key, authenticating: Data(email.utf8)) else {
            throw ShopAuthError.invalidCredentials
        }
        return clear
    }

    private func save(_ profile: AccountProfile, email: String, key: SymmetricKey, salt: Data) throws {
        try savePayload(JSONEncoder().encode(profile), email: email, key: key, salt: salt)
    }

    private func savePayload(_ clear: Data, email: String, key: SymmetricKey, salt: Data) throws {
        let box = try AES.GCM.seal(clear, using: key, authenticating: Data(email.utf8))
        guard let ciphertext = box.combined else { throw ShopAuthError.storage }
        let record = SealedAccount(version: 1, salt: salt, ciphertext: ciphertext)
        try JSONEncoder().encode(record).write(to: accountURL(email), options: .atomic)
    }

    private func deriveKey(password: String, salt: Data) throws -> SymmetricKey {
        let bytes = Data(password.utf8)
        var derived = Data(count: 32)
        let status = derived.withUnsafeMutableBytes { output in
            bytes.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                         passwordBytes.bindMemory(to: Int8.self).baseAddress, bytes.count,
                                         saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                                         output.bindMemory(to: UInt8.self).baseAddress, output.count)
                }
            }
        }
        guard status == kCCSuccess else { throw ShopAuthError.storage }
        return SymmetricKey(data: derived)
    }

    // Serialize read-modify-write operations even if two copies of the app are running.
    private func whileWritingAccounts(_ perform: () throws -> Void) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let fd = open(directory.appending(path: ".lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw ShopAuthError.storage }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw ShopAuthError.storage }
        try perform()
    }
}

struct ShopCode {
    #if DEBUG || TRIO_LOCAL_TRIAL
    static let usesDevelopmentCode = true
    #else
    static let usesDevelopmentCode = false
    #endif

    let value: String
    private let expiry: ContinuousClock.Instant
    private var attempts = 0
    private var used = false

    init() {
        #if DEBUG || TRIO_LOCAL_TRIAL
        value = "123456"
        #else
        value = String(format: "%06d", Int.random(in: 0...999_999))
        #endif
        expiry = .now.advanced(by: .seconds(300))
    }

    mutating func verify(_ candidate: String) throws {
        guard !used else { throw ShopAuthError.usedCode }
        guard ContinuousClock.now < expiry else { throw ShopAuthError.expiredCode }
        guard attempts < 5 else { throw ShopAuthError.tooManyAttempts }
        attempts += 1
        let input = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input == value else {
            throw attempts == 5 ? ShopAuthError.tooManyAttempts : ShopAuthError.wrongCode
        }
        used = true
    }
}
