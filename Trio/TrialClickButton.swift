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

struct ForceReading: Equatable {
    let seconds: Double
    let pressure: Double
}

struct ClickTrace {
    let readings: [ForceReading]
    let duration: Double?
    let trackpad: CGPoint?
    let button: CGPoint?
    let ambiguous: Bool
    let keyboard: Bool
}

#if DEBUG || TRIO_LOCAL_TRIAL
final class ForceTraceBuffer {
    private(set) var readings: [ForceReading] = []

    func record(seconds: Double, pressure: Double) {
        // Paired stage-one onset can slightly precede its mouse-down timestamp.
        guard seconds.isFinite, (0...1).contains(pressure) else { return }
        let reading = ForceReading(seconds: seconds, pressure: pressure)
        if let last = readings.last, seconds <= last.seconds {
            // Preserve order when AppKit delivers an older timestamp. At identical
            // timestamps display the strongest observed force once.
            let index = readings.firstIndex { $0.seconds >= seconds }!
            if readings[index].seconds == seconds {
                if pressure > readings[index].pressure { readings[index] = reading }
                return
            }
            readings.insert(reading, at: index)
        } else {
            readings.append(reading)
        }
        if readings.count > 256 { compact() }
    }

    private func compact() {
        // Retain actual endpoints and the minimum/maximum in successive groups.
        // Repeated compaction still retains the peak of the whole hold.
        var kept = [readings[0]]
        for start in stride(from: 1, to: readings.count - 1, by: 4) {
            let end = min(start + 4, readings.count - 1)
            var low = start
            var high = start
            for index in start..<end {
                if readings[index].pressure < readings[low].pressure { low = index }
                if readings[index].pressure >= readings[high].pressure { high = index }
            }
            kept.append(readings[min(low, high)])
            if low != high { kept.append(readings[max(low, high)]) }
        }
        kept.append(readings[readings.count - 1])
        readings = kept
    }
}
#endif

struct TrialClickButton: NSViewRepresentable {
    let title: String
    let enabled: Bool
    var isDefaultAction: Bool = true
    var onTrace: ((ClickTrace) -> Void)? = nil
    let action: (TrialSample?) -> Void

    func makeNSView(context: Context) -> ReleaseButton {
        let button = ReleaseButton(frame: .zero)
        button.setButtonType(.momentaryPushIn)
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.keyEquivalent = isDefaultAction ? "\r" : ""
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
        button.keyEquivalent = isDefaultAction ? "\r" : ""
        button.isEnabled = enabled && context.environment.isEnabled
        button.bezelColor = button.isEnabled ? .controlAccentColor : nil
        button.onRelease = action
        #if DEBUG || TRIO_LOCAL_TRIAL
        button.onTrace = onTrace
        #endif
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
        #if DEBUG || TRIO_LOCAL_TRIAL
        var onTrace: ((ClickTrace) -> Void)? {
            didSet { if onTrace == nil { press?.trace = nil } }
        }
        #endif
        private var contacts: [NSTouch] = []
        private var press: Press?
        // Separate AppKit streams can deliver the click onset in either order.
        // This limit only pairs contemporaneous event evidence; it is not a force threshold.
        private let onsetInterval: TimeInterval = 0.032
        private var earlyPressure: OnsetPressure?
        private var touchMonitor: Any?
        private var hoverArea: NSTrackingArea?

        private struct OnsetPressure {
            let timestamp: TimeInterval
            let force: Double
            let windowPoint: CGPoint
            let contact: NSTouch?
        }

        private struct Press {
            let began: TimeInterval
            let buttonSpot: CGPoint
            var contact: NSTouch?
            let associatedPressure: Bool
            var canAdoptContact: Bool
            var ambiguous = false
            var peakPressure: Double?
            var released: TimeInterval?
            var settlingStreams = false
            var waitForFingerLift = false
            var fingerLifted = false
            #if DEBUG || TRIO_LOCAL_TRIAL
            var trace: ForceTraceBuffer?
            #endif
        }

        // NSButton routes keyboard equivalents, Space and accessibility presses here.
        @objc func activateWithoutPointer() {
            guard isEnabled, press == nil else { return }
            #if DEBUG || TRIO_LOCAL_TRIAL
            onTrace?(ClickTrace(readings: [], duration: nil, trackpad: nil, button: nil,
                                ambiguous: false, keyboard: true))
            #endif
            onRelease?(nil)
        }

        override func mouseDown(with event: NSEvent) {
            guard press?.settlingStreams != true else { return }
            let onset = earlyPressure
            cancelPress()
            let point = convert(event.locationInWindow, from: nil)
            guard isEnabled, bounds.contains(point), bounds.width > 0, bounds.height > 0 else { return }
            let spot = CGPoint(x: (point.x - bounds.minX) / bounds.width,
                               y: (point.y - bounds.minY) / bounds.height)
            let associatedPressure = event.associatedEventsMask.contains(.pressure)
            let contact = contacts.count == 1 ? contacts[0] : nil
            press = Press(began: event.timestamp, buttonSpot: spot, contact: contact,
                          associatedPressure: associatedPressure,
                          canAdoptContact: associatedPressure || event.subtype == .touch,
                          ambiguous: contacts.count > 1)
            #if DEBUG || TRIO_LOCAL_TRIAL
            if onTrace != nil { press?.trace = ForceTraceBuffer() }
            #endif
            if associatedPressure, let onset, contacts.count <= 1,
               abs(onset.timestamp - event.timestamp) <= onsetInterval,
               hypot(onset.windowPoint.x - event.locationInWindow.x,
                     onset.windowPoint.y - event.locationInWindow.y) <= 1 {
                let sameContact = contact.map { onset.contact?.identity.isEqual($0.identity) == true } ?? false
                if sameContact || (onset.timestamp == event.timestamp && onset.contact == nil) {
                    recordPressure(onset.force, timestamp: onset.timestamp)
                }
            }
            highlight(true)
        }

        override func mouseDragged(with event: NSEvent) {
            guard press != nil else { return }
            highlight(bounds.contains(convert(event.locationInWindow, from: nil)))
        }

        override func pressureChange(with event: NSEvent) {
            guard event.type == .pressure else { return }
            guard event.stage == 1 else {
                earlyPressure = nil
                return
            }
            let value = Double(event.pressure)
            guard (0...1).contains(value) else { return }
            guard let current = press else {
                guard shouldReadTouches(from: event), contacts.count <= 1 else { return }
                earlyPressure = OnsetPressure(timestamp: event.timestamp, force: value,
                                              windowPoint: event.locationInWindow, contact: contacts.first)
                return
            }
            if let released = current.released, event.timestamp > released { return }
            if event.timestamp < current.began {
                guard current.associatedPressure, current.began - event.timestamp <= onsetInterval,
                      let contact = current.contact, contacts.count == 1,
                      contacts[0].identity.isEqual(contact.identity) else { return }
            }
            recordPressure(value, timestamp: event.timestamp)
            if current.released != nil { finishIfReleased() }
        }

        private func recordPressure(_ value: Double, timestamp: TimeInterval) {
            guard let current = press else { return }
            #if DEBUG || TRIO_LOCAL_TRIAL
            current.trace?.record(seconds: timestamp - current.began, pressure: value)
            #endif
            guard value > 0 else { return }
            press?.peakPressure = max(current.peakPressure ?? 0, value)
        }

        override func mouseUp(with event: NSEvent) {
            guard let current = press, current.released == nil else { return }
            guard isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else {
                cancelPress()
                return
            }
            press?.released = event.timestamp
            press?.waitForFingerLift = current.associatedPressure || current.peakPressure != nil || event.subtype == .touch
            highlight(false)
            if current.associatedPressure && (current.peakPressure == nil || current.contact == nil) {
                // The final pressure/touch callback can arrive after mouseUp on a brief
                // press. Accept only events timestamped within the original interaction.
                press?.settlingStreams = true
                let began = current.began
                DispatchQueue.main.asyncAfter(deadline: .now() + onsetInterval) { [weak self] in
                    guard let self, self.press?.began == began else { return }
                    self.press?.settlingStreams = false
                    self.finishIfReleased()
                }
            }
            finishIfReleased()
        }

        override func touchesBegan(with event: NSEvent) { readButtonTouches(event) }
        override func touchesMoved(with event: NSEvent) { readButtonTouches(event) }
        override func touchesEnded(with event: NSEvent) { readButtonTouches(event) }

        private func readButtonTouches(_ event: NSEvent) {
            if shouldReadTouches(from: event) {
                updateContacts(event.touches(matching: .any, in: self), timestamp: event.timestamp)
            } else {
                contacts.removeAll()
                earlyPressure = nil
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
                    self.updateContacts(event.allTouches(), timestamp: event.timestamp)
                } else {
                    self.contacts.removeAll()
                    self.earlyPressure = nil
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
            if press == nil { discardInput() }
            super.mouseExited(with: event)
        }

        private func updateContacts(_ touches: Set<NSTouch>, timestamp: TimeInterval) {
            let indirect = touches.filter { $0.type == .indirect }
            guard !indirect.isEmpty else { return }
            if indirect.contains(where: { $0.phase == .cancelled }) {
                discardInput()
                return
            }
            contacts = indirect.filter { NSTouch.Phase.touching.contains($0.phase) }
            if let onset = earlyPressure, let original = onset.contact,
               contacts.count != 1 || !contacts[0].identity.isEqual(original.identity) {
                earlyPressure = nil
            }
            if indirect.count > 1 {
                press?.ambiguous = true
                earlyPressure = nil
            }
            if let current = press, current.contact == nil, current.canAdoptContact, !current.ambiguous,
               timestamp <= (current.released ?? .infinity), indirect.count == 1, let sole = contacts.first {
                // A newly beginning contact after down may be an unrelated finger.
                // An overlapping, already-active contact can arrive one input frame late.
                if sole.phase == .began && timestamp > current.began {
                    press?.canAdoptContact = false
                } else if abs(timestamp - current.began) <= onsetInterval {
                    press?.contact = sole
                }
            }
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
            if current.settlingStreams && (current.peakPressure == nil || current.contact == nil) { return }
            if current.waitForFingerLift, current.contact != nil, !current.fingerLifted {
                return
            }
            cancelPress()
            let duration = released - current.began
            #if DEBUG || TRIO_LOCAL_TRIAL
            if let trace = current.trace, let onTrace {
                let measuredDuration = duration.isFinite && duration >= 0 ? duration : nil
                let pad = current.contact?.normalizedPosition
                let usablePad = pad.flatMap { (0...1).contains($0.x) && (0...1).contains($0.y) ? $0 : nil }
                onTrace(ClickTrace(readings: trace.readings, duration: measuredDuration,
                                   trackpad: current.ambiguous ? nil : usablePad,
                                   button: current.buttonSpot, ambiguous: current.ambiguous, keyboard: false))
            }
            #endif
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
            earlyPressure = nil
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
