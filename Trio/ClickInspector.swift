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
}

@Observable @MainActor
final class ClickInspector {
    var address = ""
    private(set) var recording = false
    private(set) var records: [InspectedClick] = []
    private(set) var reference: InspectedClick?
    var selectedID: UUID?
    var selected: InspectedClick? { records.first { $0.id == selectedID } }

    private var owner = ""
    private var nextNumber = 1
    private var generation = UUID()
    @ObservationIgnored private var pending: (ShopPress, ClickTrace)?

    func start() {
        let account = ShopAuth.normalizedEmail(address)
        guard !account.isEmpty, !recording else { return }
        if account != owner { clear() }
        address = account
        owner = account
        generation = UUID()
        recording = true
    }

    func stop() {
        recording = false
        generation = UUID()
        pending = nil
    }

    func clear() {
        stop()
        owner = ""
        records.removeAll()
        reference = nil
        selectedID = nil
        nextNumber = 1
    }

    func useSelectedAsReference() {
        if let selected { reference = selected }
    }

    func capture(_ operation: ShopPress, email: String) -> ((ClickTrace) -> Void)? {
        guard recording, owner == ShopAuth.normalizedEmail(email) else { return nil }
        let generation = self.generation
        return { [weak self] trace in
            guard let self, self.recording, self.generation == generation else { return }
            self.pending = (operation, trace)
        }
    }

    func complete(_ operation: ShopPress, email: String, outcome: String) {
        defer { pending = nil }
        guard recording, owner == ShopAuth.normalizedEmail(email),
              let (expected, trace) = pending, expected == operation else { return }
        let click = InspectedClick(number: nextNumber, operation: operation.title, outcome: outcome, trace: trace)
        nextNumber += 1
        records.append(click)
        if records.count > 12 { records.removeFirst() }
        if reference == nil { reference = click }
        selectedID = click.id
    }

    func discardPending() { pending = nil }

    func enteredAccount(_ email: String) {
        if !owner.isEmpty && owner != ShopAuth.normalizedEmail(email) {
            clear()
            address = ""
        }
    }
}
#endif
