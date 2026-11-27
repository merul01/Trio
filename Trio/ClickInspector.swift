import Foundation
import Observation

enum ShopPress {
    case signup, signIn, checkout

    var title: String {
        switch self {
        case .signup: "Signup"
        case .signIn: "Sign-in"
        case .checkout: "Checkout"
        }
    }
}

#if DEBUG || TRIO_LOCAL_TRIAL
struct InspectedClick: Identifiable {
    let id = UUID()
    let number: Int
    let operation: String
    let outcome: String
    let trace: ClickTrace
    var explanation: String? = nil
}

@Observable @MainActor
final class ClickInspector {
    private(set) var isEnabled = false
    private(set) var records: [InspectedClick] = []
    private(set) var reference: InspectedClick?
    var selectedID: UUID?
    var selected: InspectedClick? { records.first { $0.id == selectedID } }

    private var owner = ""
    private var nextNumber = 1
    private var generation = UUID()
    @ObservationIgnored private var pending: (operation: ShopPress, email: String, trace: ClickTrace)?

    func setEnabled(_ value: Bool) {
        guard isEnabled != value else { return }
        clear()
        isEnabled = value
    }

    func clear() {
        generation = UUID()
        pending = nil
        owner = ""
        records.removeAll()
        reference = nil
        selectedID = nil
        nextNumber = 1
    }

    func useSelectedAsReference() {
        if let selected { reference = selected }
    }

    func practice(_ trace: ClickTrace) {
        guard isEnabled else { return }
        append(operation: "Practice", outcome: "Practice only", trace: trace,
               explanation: "This click demonstrates the input sensor. It does not change the account profile.")
    }

    func capture(_ operation: ShopPress, email: String) -> ((ClickTrace) -> Void)? {
        guard isEnabled else { return nil }
        let account = ShopAuth.normalizedEmail(email)
        guard !account.isEmpty else { return nil }
        let generation = self.generation
        return { [weak self] trace in
            guard let self, self.isEnabled, self.generation == generation else { return }
            self.pending = (operation, account, trace)
        }
    }

    func complete(_ operation: ShopPress, email: String, outcome: String, explanation: String? = nil) {
        defer { pending = nil }
        guard isEnabled, let pending, pending.operation == operation,
              pending.email == ShopAuth.normalizedEmail(email) else { return }
        enteredAccount(pending.email)
        append(operation: operation.title, outcome: outcome, trace: pending.trace,
               explanation: explanation ?? captureExplanation(pending.trace, operation: operation))
    }

    private func append(operation: String, outcome: String, trace: ClickTrace, explanation: String?) {
        let click = InspectedClick(number: nextNumber, operation: operation, outcome: outcome,
                                   trace: trace, explanation: explanation)
        nextNumber += 1
        records.append(click)
        if records.count > 12 { records.removeFirst() }
        if reference == nil { reference = click }
        selectedID = click.id
    }

    private func captureExplanation(_ trace: ClickTrace, operation: ShopPress) -> String? {
        if trace.keyboard { return "Keyboard or accessibility activation supplied no physical press." }
        var missing: [String] = []
        if trace.readings.isEmpty {
            missing.append("a pressure reading")
        } else if !trace.readings.contains(where: { $0.pressure > 0 }) {
            missing.append("positive pressure")
        }
        if trace.ambiguous || trace.trackpad == nil { missing.append("one identifiable trackpad position") }
        if trace.button == nil { missing.append("button position") }
        if (trace.duration ?? 0) <= 0 { missing.append("a measurable hold duration") }
        if missing.isEmpty {
            return operation == .signup ? "This press supplied the account’s initial click profile." : nil
        }
        let suffix = operation == .signup ? " A later complete, code-verified press can enroll the account." : ""
        return "The click was missing " + missing.formatted(.list(type: .and)) + "." + suffix
    }

    func discardPending() { pending = nil }

    func enteredAccount(_ email: String) {
        guard isEnabled else { return }
        let account = ShopAuth.normalizedEmail(email)
        if owner != account {
            clear()
            owner = account
        }
    }
}
#endif
