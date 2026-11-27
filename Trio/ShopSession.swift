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
    #if DEBUG || TRIO_LOCAL_TRIAL
    let inspector = ClickInspector()
    #endif
    private let auth: ShopAuth

    init(auth: ShopAuth? = nil) {
        self.auth = auth ?? ShopAuth()
    }

    func traceHook(_ operation: ShopPress, email: String) -> ((ClickTrace) -> Void)? {
        #if DEBUG || TRIO_LOCAL_TRIAL
        return inspector.capture(operation, email: email)
        #else
        return nil
        #endif
    }

    private func finishTrace(_ operation: ShopPress, email: String, outcome: String, explanation: String? = nil) {
        #if DEBUG || TRIO_LOCAL_TRIAL
        inspector.complete(operation, email: email, outcome: outcome, explanation: explanation)
        #endif
    }

    private func discardPendingTrace() {
        #if DEBUG || TRIO_LOCAL_TRIAL
        inspector.discardPending()
        #endif
    }

    private func enterAccount(_ address: String) {
        #if DEBUG || TRIO_LOCAL_TRIAL
        inspector.enteredAccount(address)
        #endif
        signedInEmail = address
    }

    func register(email: String, password: String, sample: TrialSample?) throws {
        defer { discardPendingTrace() }
        let address = ShopAuth.normalizedEmail(email)
        try auth.register(email: address, password: password, sample: sample)
        finishTrace(.signup, email: address, outcome: "Account created")
        enterAccount(address)
    }

    func signIn(email: String, password: String, sample: TrialSample?) throws {
        defer { discardPendingTrace() }
        guard challenge == nil, signedInEmail == nil else { return }
        let address = ShopAuth.normalizedEmail(email)
        try auth.checkPassword(email: address, password: password)
        do {
            try authorize(email: address, operation: .signIn, sample: sample) { [weak self] in
                self?.enterAccount(address)
            }
        } catch {
            auth.lock()
            throw error
        }
    }

    func placeOrder(sample: TrialSample?, completion: @escaping () -> Void) {
        defer { discardPendingTrace() }
        guard let email = signedInEmail, challenge == nil else { return }
        do {
            try authorize(email: email, operation: .checkout, sample: sample, completion: completion)
        } catch {
            operationError = error.localizedDescription
        }
    }

    private func authorize(email: String, operation: Operation, sample: TrialSample?,
                           completion: @escaping () -> Void) throws {
        let press: ShopPress = operation == .signIn ? .signIn : .checkout
        if try auth.matches(email: email, sample: sample) {
            try auth.learn(email: email, sample: sample, afterCode: false)
            finishTrace(press, email: email, outcome: "Click accepted")
            completion()
        } else {
            #if DEBUG || TRIO_LOCAL_TRIAL
            var explanation: String?
            if inspector.isEnabled, let sample {
                let detail = try? auth.developerComparison(email: email, sample: sample)
                explanation = detail.flatMap { $0.isEmpty ? nil : $0 }
            }
            finishTrace(press, email: email, outcome: "Code requested", explanation: explanation)
            #endif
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
        repeat {
            pending.code = ShopCode()
        } while !ShopCode.usesDevelopmentCode && pending.code.value == previous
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

    func loadDeliveryAddress() throws -> DeliveryAddress? {
        guard let email = signedInEmail, challenge == nil else { throw ShopAuthError.signedOut }
        return try auth.savedDeliveryAddress(email: email)
    }

    func saveDeliveryAddress(_ address: DeliveryAddress) throws {
        guard let email = signedInEmail, challenge == nil else { throw ShopAuthError.signedOut }
        try auth.saveDeliveryAddress(address, email: email)
    }

    func calibrationSummary() throws -> Data? {
        guard let email = signedInEmail, challenge == nil else { return nil }
        return try auth.calibrationSummary(email: email)
    }

}
