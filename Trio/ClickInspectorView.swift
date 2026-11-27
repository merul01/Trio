#if DEBUG || TRIO_LOCAL_TRIAL
import Charts
import SwiftUI

struct DeveloperGraphBar: View {
    let inspector: ClickInspector
    let onShowDetails: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Click force").font(.headline)
                ForceChart(selected: inspector.selected, reference: nil, compact: true)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                if let click = inspector.selected {
                    Text("#\(click.number) · \(click.operation)").font(.headline)
                    Text(click.outcome).font(.callout).lineLimit(3).help(click.outcome)
                    Text(click.explanation ?? captureSummary(click.trace))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                } else {
                    Text("No clicks yet").font(.headline)
                    Text("Try a click or submit a form to see the pressure your Mac reports.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    PracticeButton(inspector: inspector)
                    Button("See Details", action: onShowDetails)
                        .buttonStyle(.link)
                        .accessibilityIdentifier("dev.details")
                }
            }
            .frame(width: 315, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 22)
        .frame(height: 160)
        .background(.bar)
        .accessibilityElement(children: .contain)
    }
}

private struct PracticeButton: View {
    let inspector: ClickInspector

    var body: some View {
        TrialClickButton(title: "Try a click", enabled: true, isDefaultAction: false, onTrace: inspector.practice) { _ in }
            .frame(width: 145, height: 32)
            .accessibilityIdentifier("dev.practice")
            .help("Record a practice click for the graph. Your authentication profile stays unchanged.")
    }
}

private func captureSummary(_ trace: ClickTrace) -> String {
    if trace.keyboard { return "Keyboard or accessibility activation. No trackpad measurement." }
    if trace.readings.isEmpty { return "No pressure events were recorded." }
    if trace.readings.allSatisfy({ $0.pressure == 0 }) { return "The trackpad reported zero pressure." }
    if trace.ambiguous { return "More than one possible trackpad contact." }
    if trace.trackpad == nil { return "Pressure measured. Finger position unavailable." }
    if trace.button == nil { return "Pressure measured. Button position unavailable." }
    if trace.duration == nil { return "Pressure measured. Hold duration unavailable." }
    let peak = trace.readings.map(\.pressure).max() ?? 0
    let milliseconds = (trace.duration ?? 0) * 1000
    return "Peak \(peak.formatted(.number.precision(.fractionLength(2)))) · \(milliseconds.formatted(.number.precision(.fractionLength(0)))) ms hold"
}

struct ClickInspectorView: View {
    @Bindable var inspector: ClickInspector
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Click details").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        PracticeButton(inspector: inspector)
                        Text("Practice clicks are demos and never update your authentication profile.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear", action: inspector.clear)
                            .disabled(inspector.records.isEmpty && inspector.reference == nil)
                    }
                    if let selected = inspector.selected {
                        HStack(spacing: 12) {
                            Picker("Recorded click", selection: Binding(
                                get: { inspector.selected?.id },
                                set: { inspector.selectedID = $0 }
                            )) {
                                ForEach(inspector.records.reversed(), id: \.id) { click in
                                    Text("#\(click.number) · \(click.operation)").tag(Optional(click.id))
                                }
                            }
                            Spacer()
                            Button("Use as Reference", action: inspector.useSelectedAsReference)
                                .disabled(inspector.reference?.id == selected.id)
                        }
                        HStack(spacing: 20) {
                            Label("Selected #\(selected.number)", systemImage: "circle.fill").foregroundStyle(.blue)
                            if let reference = inspector.reference {
                                Label("Reference #\(reference.number)", systemImage: "diamond").foregroundStyle(.orange)
                            }
                            Spacer()
                        }
                        .font(.callout)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Force over time").font(.headline)
                        ForceChart(selected: inspector.selected, reference: inspector.reference)
                        Text(inspector.records.isEmpty
                             ? "No pressure points yet. Press and release Try a click to make a demo recording."
                             : "The reference is a recorded click from this session. The learned account profile is stored separately.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 18) {
                        PositionPlot(title: "Physical trackpad", selected: inspector.selected?.trace.trackpad,
                                     reference: inspector.reference?.trace.trackpad)
                        PositionPlot(title: "Submit button", selected: inspector.selected?.trace.button,
                                     reference: inspector.reference?.trace.button)
                    }
                    if let selected = inspector.selected {
                        Divider()
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Capture details").font(.headline)
                            Text("#\(selected.number) · \(selected.operation) · \(selected.outcome)")
                            if let explanation = selected.explanation {
                                Text(explanation).font(.callout)
                            }
                            captureDetails(selected, name: "Selected")
                            if let reference = inspector.reference, reference.id != selected.id {
                                captureDetails(reference, name: "Reference")
                            }
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: 930, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minWidth: 570, idealWidth: 730, minHeight: 440, idealHeight: 660)
    }

    private func captureDetails(_ click: InspectedClick, name: String) -> some View {
        let trace = click.trace
        var details: [String] = []
        if trace.keyboard {
            details.append("Activated with a keyboard or accessibility control.")
        } else {
            if trace.ambiguous { details.append("Multiple possible trackpad contacts made the finger position uncertain.") }
            if trace.readings.isEmpty {
                details.append("The Mac provided no pressure measurements for this click.")
            } else if trace.readings.allSatisfy({ $0.pressure == 0 }) {
                details.append("All measured pressure values were zero. A positive reading is needed for verification.")
            }
            if trace.trackpad == nil { details.append("Physical trackpad position unavailable.") }
            if trace.button == nil { details.append("Button position unavailable.") }
            if trace.duration == nil { details.append("Hold duration unavailable.") }
            if details.isEmpty { details.append("Pressure, hold duration and both positions were measured.") }
        }
        if let duration = trace.duration {
            details.append("Hold \((duration * 1000).formatted(.number.precision(.fractionLength(0...1)))) ms.")
        }
        if !trace.readings.isEmpty {
            details.append("\(trace.readings.count) recorded pressure \(trace.readings.count == 1 ? "point" : "points").")
        }
        return Text("\(name) #\(click.number) · " + details.joined(separator: " "))
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ForceChart: View {
    let selected: InspectedClick?
    let reference: InspectedClick?
    var compact = false

    private var other: InspectedClick? { reference?.id == selected?.id ? nil : reference }
    private var timeDomain: ClosedRange<Double> {
        let traces = [selected?.trace, other?.trace].compactMap { $0 }
        let times = traces.flatMap { $0.readings.map(\.seconds) }
        let first = min(0, times.min() ?? 0) * 1000
        let last = max(0, times.max() ?? 0, traces.compactMap(\.duration).max() ?? 0) * 1000
        return last > first ? first...last : 0...1000
    }

    var body: some View {
        Chart {
            if let selected {
                marks(selected.trace.readings, reference: false)
            }
            if let other {
                marks(other.trace.readings, reference: true)
            }
        }
        .chartXScale(domain: timeDomain)
        .chartYScale(domain: 0...1)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 4 : 6)) {
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: compact ? [0.0, 0.5, 1.0] : [0.0, 0.25, 0.50, 0.75, 1.0]) {
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartXAxisLabel("Time from button-down (ms)")
        .chartYAxisLabel("Normalized pressure")
        .frame(height: compact ? 111 : 170)
    }

    @ChartContentBuilder
    private func marks(_ points: [ForceReading], reference: Bool) -> some ChartContent {
        let label = reference ? "Reference" : "Selected"
        let color: Color = reference ? .orange : .blue
        ForEach(Array(points.enumerated()), id: \.offset) { entry in
            let elapsed = entry.element.seconds * 1000
            let pressure = entry.element.pressure
            if points.count == 1 {
                if reference {
                    PointMark(x: .value("Elapsed milliseconds", elapsed), y: .value("Pressure", pressure))
                        .symbol { Image(systemName: "diamond").font(.system(size: 13, weight: .semibold)) }
                        .foregroundStyle(color).accessibilityLabel(label)
                } else {
                    PointMark(x: .value("Elapsed milliseconds", elapsed), y: .value("Pressure", pressure))
                        .symbol(.circle).foregroundStyle(color).symbolSize(45).accessibilityLabel(label)
                }
            } else {
                LineMark(x: .value("Elapsed milliseconds", elapsed), y: .value("Pressure", pressure),
                         series: .value("Capture", label))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: reference ? [5, 3] : []))
                    .foregroundStyle(color)
                    .accessibilityLabel(label)
            }
        }
    }
}

private struct PositionPlot: View {
    let title: String
    let selected: CGPoint?
    let reference: CGPoint?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            GeometryReader { geometry in
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(nsColor: .controlBackgroundColor))
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(.quaternary)
                    Path { path in
                        let bounds = CGRect(origin: .zero, size: geometry.size)
                        path.move(to: CGPoint(x: bounds.midX, y: 0))
                        path.addLine(to: CGPoint(x: bounds.midX, y: bounds.maxY))
                        path.move(to: CGPoint(x: 0, y: bounds.midY))
                        path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.midY))
                    }
                    .stroke(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    if let reference {
                        Image(systemName: "diamond")
                            .font(.system(size: 17, weight: .bold)).foregroundStyle(.orange)
                            .position(position(reference, size: geometry.size))
                    }
                    if let selected {
                        Circle().fill(.blue).frame(width: 8, height: 8)
                            .position(position(selected, size: geometry.size))
                    }
                }
            }
            .frame(height: 90)
            .accessibilityHidden(true)
            Text("Selected  " + coordinates(selected))
            Text("Reference  " + coordinates(reference))
        }
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func position(_ point: CGPoint, size: CGSize) -> CGPoint {
        let inset: CGFloat = 10
        return CGPoint(x: inset + point.x * (size.width - 2 * inset),
                       y: inset + (1 - point.y) * (size.height - 2 * inset))
    }

    private func coordinates(_ point: CGPoint?) -> String {
        guard let point else { return "—" }
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))
        return "x \(Double(point.x).formatted(style))   y \(Double(point.y).formatted(style))"
    }
}
#endif
