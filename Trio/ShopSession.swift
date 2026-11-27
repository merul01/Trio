import Foundation
import Combine

@MainActor
final class ShopSession: ObservableObject {
    enum Operation {
        case signIn
        case checkout
    }

    struct Challenge: Identifiable {
        let id = UUID()
        let email: String
        let operation: Operation
        let sample: TrialSample?
        var code = ShopCode()
        let onVerified: () -> Void
    }

    @Published private(set) var signedInEmail: String?
    @Published private(set) var challenge: Challenge?
    @Published var operationError: String?
    @Published var showCalibrationConsent = false
    private let auth: ShopAuth

    init(auth: ShopAuth? = nil) {
        self.auth = auth ?? ShopAuth()
    }

    func register(email: String, password: String, sample: TrialSample?) throws {
        let address = ShopAuth.normalizedEmail(email)
        try auth.register(email: address, password: password, sample: sample)
        signedInEmail = address
    }

    func signIn(email: String, password: String, sample: TrialSample?) throws {
        guard challenge == nil, signedInEmail == nil else { return }
        let address = ShopAuth.normalizedEmail(email)
        try auth.checkPassword(email: address, password: password)
        do {
            try authorize(email: address, operation: .signIn, sample: sample) { [weak self] in
                self?.signedInEmail = address
            }
        } catch {
            auth.lock()
            throw error
        }
    }

    func placeOrder(sample: TrialSample?, completion: @escaping () -> Void) {
        guard let email = signedInEmail, challenge == nil else { return }
        do {
            try authorize(email: email, operation: .checkout, sample: sample, completion: completion)
        } catch {
            operationError = error.localizedDescription
        }
    }

    private func authorize(email: String, operation: Operation, sample: TrialSample?,
                           completion: @escaping () -> Void) throws {
        if try auth.matches(email: email, sample: sample) {
            try auth.learn(email: email, sample: sample, afterCode: false)
            completion()
        } else {
            challenge = Challenge(email: email, operation: operation, sample: sample, onVerified: completion)
        }
    }

    func verify(_ value: String) throws {
        guard var pending = challenge else { return }
        do {
            try pending.code.verify(value)
        } catch {
            challenge = pending
            throw error
        }
        challenge = nil
        do {
            try auth.learn(email: pending.email, sample: pending.sample, afterCode: true)
            pending.onVerified()
        } catch {
            if pending.operation == .signIn { auth.lock() }
            operationError = error.localizedDescription
        }
    }

    func resendCode() {
        guard var pending = challenge else { return }
        let previous = pending.code.value
        repeat { pending.code = ShopCode() } while pending.code.value == previous
        challenge = pending
    }

    func cancelVerification() {
        if challenge?.operation == .signIn { auth.lock() }
        challenge = nil
    }

    func signOut() {
        challenge = nil
        auth.lock()
        showCalibrationConsent = false
        signedInEmail = nil
    }

    func calibrationSummary() throws -> Data? {
        guard let email = signedInEmail, challenge == nil else { return nil }
        return try auth.calibrationSummary(email: email)
    }

}
