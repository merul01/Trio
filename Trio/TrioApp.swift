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
                #if DEBUG || TRIO_LOCAL_TRIAL
                Button("Click Inspector…") { openWindow(id: "click-inspector") }
                #endif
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

        #if DEBUG || TRIO_LOCAL_TRIAL
        Window("Click Inspector", id: "click-inspector") {
            ClickInspectorView(inspector: session.inspector, initialEmail: session.signedInEmail)
                .onDisappear {
                    session.inspector.clear()
                    session.inspector.address = ""
                }
        }
        .defaultSize(width: 760, height: 710)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        #endif

        Window("Test Mailbox", id: "test-mailbox") {
            TestMailboxView()
                .environmentObject(session)
        }
        .defaultSize(width: 420, height: 220)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
