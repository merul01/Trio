import AppKit
import SwiftUI

struct TrialSample: Codable, Equatable {
    let trackpadX: Double
    let trackpadY: Double
    let buttonX: Double
    let buttonY: Double
    let pressure: Double
    let duration: Double
}

struct TrialClickButton: NSViewRepresentable {
    let title: String
    let enabled: Bool
    let action: (TrialSample?) -> Void

    func makeNSView(context: Context) -> ReleaseButton {
        let button = ReleaseButton(frame: .zero)
        button.setButtonType(.momentaryPushIn)
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.keyEquivalent = "\r"
        button.keyEquivalentModifierMask = []
        button.target = button
        button.action = #selector(ReleaseButton.activateWithoutPointer)
        button.wantsRestingTouches = true
        // A single, wide stage measures the whole press without crossing pressure curves.
        button.pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryGeneric)
        return button
    }

    func updateNSView(_ button: ReleaseButton, context: Context) {
        button.title = title
        button.isEnabled = enabled && context.environment.isEnabled
        button.bezelColor = button.isEnabled ? .controlAccentColor : nil
        button.onRelease = action
        button.updateTouchObservation()
    }

    static func dismantleNSView(_ button: ReleaseButton, coordinator: ()) {
        button.stopTouchObservation()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ReleaseButton, context: Context) -> CGSize? {
        let nativeSize = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? nativeSize.width, height: proposal.height ?? nativeSize.height)
    }

    final class ReleaseButton: NSButton {
        var onRelease: ((TrialSample?) -> Void)?
        private var contacts: [NSTouch] = []
        private var press: Press?
        private var touchMonitor: Any?
        private var hoverArea: NSTrackingArea?

        private struct Press {
            let began: TimeInterval
            let buttonSpot: CGPoint
            let contact: NSTouch?
            var ambiguous = false
            var peakPressure: Double?
            var released: TimeInterval?
            var waitForFingerLift = false
            var fingerLifted = false
        }

        // NSButton routes keyboard equivalents, Space and accessibility presses here.
        @objc func activateWithoutPointer() {
            guard isEnabled, press == nil else { return }
            onRelease?(nil)
        }

        override func mouseDown(with event: NSEvent) {
            cancelPress()
            let point = convert(event.locationInWindow, from: nil)
            guard isEnabled, bounds.contains(point), bounds.width > 0, bounds.height > 0 else { return }
            let spot = CGPoint(x: (point.x - bounds.minX) / bounds.width,
                               y: (point.y - bounds.minY) / bounds.height)
            press = Press(began: event.timestamp, buttonSpot: spot,
                          contact: contacts.count == 1 ? contacts[0] : nil)
            highlight(true)
        }

        override func mouseDragged(with event: NSEvent) {
            guard press != nil else { return }
            highlight(bounds.contains(convert(event.locationInWindow, from: nil)))
        }

        override func pressureChange(with event: NSEvent) {
            guard let current = press, current.released == nil,
                  event.type == .pressure, event.timestamp >= current.began, event.stage == 1 else { return }
            // Mouse event pressure can have a fixed placeholder even on an ordinary mouse.
            // Use only AppKit pressure-change events from the dedicated pressure stream.
            let value = Double(event.pressure)
            guard value > 0, value <= 1 else { return }
            press?.peakPressure = max(current.peakPressure ?? 0, value)
        }

        override func mouseUp(with event: NSEvent) {
            guard let current = press, current.released == nil else { return }
            guard isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else {
                cancelPress()
                return
            }
            press?.released = event.timestamp
            press?.waitForFingerLift = current.peakPressure != nil || event.subtype == .touch
            highlight(false)
            finishIfReleased()
        }

        override func touchesBegan(with event: NSEvent) { readButtonTouches(event) }
        override func touchesMoved(with event: NSEvent) { readButtonTouches(event) }
        override func touchesEnded(with event: NSEvent) { readButtonTouches(event) }

        private func readButtonTouches(_ event: NSEvent) {
            if shouldReadTouches(from: event) {
                updateContacts(event.touches(matching: .any, in: self))
            } else {
                contacts.removeAll()
            }
        }

        private func shouldReadTouches(from event: NSEvent) -> Bool {
            guard isEnabled, !isHiddenOrHasHiddenAncestor, let window, event.window === window,
                  window.isKeyWindow else { return false }
            return press != nil || visibleRect.contains(convert(event.locationInWindow, from: nil))
        }

        func updateTouchObservation() {
            allowedTouchTypes = isEnabled ? [.indirect] : []
            guard isEnabled, window != nil else {
                stopTouchObservation()
                return
            }
            guard touchMonitor == nil else { return }
            // AppKit keeps sending a touch to the view where it began, even after
            // the pointer moves over this button. Read the raw touch events that
            // reach this window while the pointer is on the button or a press is active.
            touchMonitor = NSEvent.addLocalMonitorForEvents(matching: .gesture) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                if self.shouldReadTouches(from: event) {
                    self.updateContacts(event.allTouches())
                } else {
                    self.contacts.removeAll()
                }
                return event
            }
        }

        func stopTouchObservation() {
            if let touchMonitor {
                NSEvent.removeMonitor(touchMonitor)
                self.touchMonitor = nil
            }
            discardInput()
        }

        override func updateTrackingAreas() {
            if let hoverArea { removeTrackingArea(hoverArea) }
            let area = NSTrackingArea(rect: .zero,
                                      options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil)
            addTrackingArea(area)
            hoverArea = area
            super.updateTrackingAreas()
        }

        override func mouseExited(with event: NSEvent) {
            if press == nil { contacts.removeAll() }
            super.mouseExited(with: event)
        }

        private func updateContacts(_ touches: Set<NSTouch>) {
            let indirect = touches.filter { $0.type == .indirect }
            guard !indirect.isEmpty else { return }
            if indirect.contains(where: { $0.phase == .cancelled }) {
                discardInput()
                return
            }
            contacts = indirect.filter { NSTouch.Phase.touching.contains($0.phase) }
            if let original = press?.contact {
                if contacts.contains(where: { !$0.identity.isEqual(original.identity) }) {
                    press?.ambiguous = true
                }
                if indirect.contains(where: { $0.identity.isEqual(original.identity) && $0.phase == .ended }) {
                    press?.fingerLifted = true
                }
            }
            finishIfReleased()
        }

        private func finishIfReleased() {
            guard let current = press, let released = current.released else { return }
            if current.waitForFingerLift, current.contact != nil, !current.fingerLifted {
                return
            }
            cancelPress()
            let duration = released - current.began
            if !current.ambiguous, let point = current.contact?.normalizedPosition,
               let pressure = current.peakPressure, duration > 0,
               (0...1).contains(point.x), (0...1).contains(point.y) {
                onRelease?(TrialSample(trackpadX: point.x, trackpadY: point.y,
                                       buttonX: current.buttonSpot.x, buttonY: current.buttonSpot.y,
                                       pressure: pressure, duration: duration))
            } else {
                onRelease?(nil)
            }
        }

        override func touchesCancelled(with event: NSEvent) {
            discardInput()
        }

        override func cancelOperation(_ sender: Any?) { cancelPress() }

        @available(macOS 26.0, *)
        override func mouseCancelled(with event: NSEvent) { discardInput() }

        func cancelPress() {
            press = nil
            highlight(false)
        }

        private func discardInput() {
            contacts.removeAll()
            cancelPress()
        }

        @objc private func windowResigned(_ notification: Notification) {
            discardInput()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let oldWindow = window {
                NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification,
                                                          object: oldWindow)
            }
            stopTouchObservation()
            super.viewWillMove(toWindow: newWindow)
            if let newWindow {
                NotificationCenter.default.addObserver(self, selector: #selector(windowResigned(_:)),
                                                       name: NSWindow.didResignKeyNotification, object: newWindow)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateTouchObservation()
        }
    }
}
