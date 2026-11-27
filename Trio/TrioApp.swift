import SwiftUI

@main
struct TrioAuthApp: App {
    @StateObject private var session = ShopSession()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Form & Field", id: "shop") {
            RootView()
                .environmentObject(session)
        }
        .defaultSize(width: 940, height: 730)
        .commands {
            CommandMenu("Development") {
                Button("Open Test Mailbox") {
                    openWindow(id: "test-mailbox")
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                #if canImport(TrioMatcher)
                Divider()
                Button("Save Calibration Summary…") { session.showCalibrationConsent = true }
                    .disabled(session.signedInEmail == nil || session.challenge != nil)
                #endif
            }
        }

        Window("Test Mailbox", id: "test-mailbox") {
            TestMailboxView()
                .environmentObject(session)
        }
        .defaultSize(width: 420, height: 220)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
