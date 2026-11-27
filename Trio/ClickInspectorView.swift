#if DEBUG || TRIO_LOCAL_TRIAL
import Charts
import SwiftUI

struct ClickInspectorView: View {
    @Bindable var inspector: ClickInspector
    var initialEmail: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Click Inspector").font(.largeTitle.bold())
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trial account").font(.headline)
                    HStack(spacing: 10) {
                        TextField("Account email", text: $inspector.address)
                            .textFieldStyle(.roundedBorder)
                            .disabled(inspector.recording)
                            .accessibilityLabel("Trial account email")
                        if inspector.recording {
                            Button("Stop Recording", action: inspector.stop)
                        } else {
                            Button("Start Recording", action: inspector.start)
                                .buttonStyle(.borderedProminent)
                                .disabled(inspector.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        Button("Clear", action: inspector.clear)
                            .disabled(inspector.records.isEmpty && inspector.reference == nil)
                    }
                    Text(inspector.recording
                         ? "Recording signup, sign-in and checkout submissions for this account."
                         : "Start recording to inspect signup, sign-in and checkout submissions for this account.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Divider()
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
                        .fixedSize()
                        Spacer()
                        Button("Use as Reference", action: inspector.useSelectedAsReference)
                            .disabled(inspector.reference?.id == selected.id)
                    }
                    labels(selected: selected, reference: inspector.reference)
                    ForceChart(selected: selected, reference: inspector.reference)
                    HStack(spacing: 18) {
                        PositionPlot(title: "Physical trackpad", selected: selected.trace.trackpad,
                                     reference: inspector.reference?.trace.trackpad)
                        PositionPlot(title: "Submit button", selected: selected.trace.button,
                                     reference: inspector.reference?.trace.button)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Capture details").font(.headline)
                        captureDetails(selected, name: "Selected")
                        if let reference = inspector.reference, reference.id != selected.id {
                            captureDetails(reference, name: "Reference")
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label("No recorded clicks", systemImage: "cursorarrow.click")
                    } description: {
                        Text(inspector.recording ? "Submit a form in the shopping window to see its capture here."
                             : "Record a trial to compare force, timing and click position.")
                    }
                    .frame(maxWidth: .infinity, minHeight: 215)
                }
            }
            .padding(24)
            .frame(maxWidth: 930, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 570, minHeight: 420)
        .onAppear {
            if inspector.address.isEmpty, !inspector.recording, let initialEmail {
                inspector.address = initialEmail
            }
        }
    }

    private func labels(selected: InspectedClick, reference: InspectedClick?) -> some View {
        HStack(spacing: 20) {
            Label("Selected #\(selected.number)", systemImage: "circle.fill").foregroundStyle(.blue)
            if let reference {
                if reference.id == selected.id {
                    Text("Also the reference").foregroundStyle(.secondary)
                } else {
                    Label("Reference #\(reference.number)", systemImage: "diamond").foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(selected.outcome).foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    private func captureDetails(_ click: InspectedClick, name: String) -> some View {
        let trace = click.trace
        var details: [String] = []
        if trace.keyboard {
            details.append("Keyboard or accessibility activation.")
        } else {
            if trace.ambiguous { details.append("Ambiguous trackpad contact.") }
            if trace.readings.isEmpty {
                details.append("No pressure event was recorded.")
            } else if trace.readings.allSatisfy({ $0.pressure == 0 }) {
                details.append("All measured pressure values were zero. Verification requires a positive reading.")
            }
            if trace.trackpad == nil { details.append("Physical trackpad position unavailable.") }
            if trace.button == nil { details.append("Button position unavailable.") }
            if trace.duration == nil { details.append("Hold duration unavailable.") }
            if details.isEmpty { details.append("Pressure, duration and both positions captured.") }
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
    let selected: InspectedClick
    let reference: InspectedClick?

    private var other: InspectedClick? { reference?.id == selected.id ? nil : reference }
    private var lastMillisecond: Double {
        let end = [selected.trace, other?.trace].compactMap { $0 }.map { trace in
            max(trace.duration ?? 0, trace.readings.map(\.seconds).max() ?? 0)
        }.max() ?? 0
        return max(1, end * 1000)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Force over time").font(.headline)
            if !selected.trace.readings.isEmpty || !(other?.trace.readings.isEmpty ?? true) {
                Chart {
                    marks(selected.trace.readings, reference: false)
                    if let other {
                        marks(other.trace.readings, reference: true)
                    }
                }
                .chartXScale(domain: 0...lastMillisecond)
                .chartYScale(domain: 0...1)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0.0, 0.25, 0.50, 0.75, 1.0]) { _ in
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .chartXAxisLabel("Elapsed time (ms)")
                .chartYAxisLabel("Normalized pressure")
                .frame(height: 170)
            } else {
                Text("No measured pressure points in this selection.")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.vertical, 15)
            }
        }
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
