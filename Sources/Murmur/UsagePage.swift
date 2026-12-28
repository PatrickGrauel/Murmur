import Charts
import MurmurCore
import SwiftUI

extension Double {
    /// Dictations cost fractions of a cent, so small amounts keep more digits.
    var dollars: String {
        formatted(.currency(code: "USD").precision(.fractionLength(self == 0 || self >= 1 ? 2...2 : 2...4)))
    }
}

struct ModelPicker: View {
    @Bindable var settings: Settings

    var body: some View {
        // Side by side in the window, stacked in the narrow panel.
        ViewThatFits(in: .horizontal) {
            HStack {
                VStack(alignment: .leading, spacing: 1) { labels }
                Spacer()
                picker.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    labels
                    Spacer(minLength: 0)
                }
                picker.buttonSizing(.flexible)
            }
        }
    }

    @ViewBuilder private var labels: some View {
        Text("Model").font(.callout)
        Text(detail).font(.caption).foregroundStyle(.secondary)
    }

    private var picker: some View {
        Picker("Model", selection: $settings.model) {
            ForEach(TextModel.allCases, id: \.self) { Text($0.name) }
        }
        .pickerStyle(.segmented).tint(.selection)
        .labelsHidden()
    }

    private var detail: String {
        switch settings.model {
        case .haiku: "Fast and cheap"
        case .sonnet: "Careful, slower, about 20× the price"
        case .luna: "By OpenAI, priced like Haiku"
        }
    }
}

struct UsagePage: View {
    @Bindable var settings: Settings
    @State private var isResetting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Usage", detail: "Murmur saves these counts on your Mac, never what you said.") {
                Button("Reset…") { isResetting = true }
                    .disabled(settings.usage == UsageLog())
                    .confirmationDialog("Reset all usage statistics?", isPresented: $isResetting) {
                        Button("Reset", role: .destructive, action: settings.resetUsage)
                    } message: {
                        Text("Words, dictations, tokens and costs go back to zero for every day. This can't be undone."
                             + (settings.hasCap ? " Your monthly spending cap also starts counting from zero again." : ""))
                    }
            }
            WordTiles(usage: settings.usage)
            ModelChart(usage: settings.usage)
            CostCard(usage: settings.usage)
            CapCard(settings: settings)
            ModelPicker(settings: settings).padding(16).modifier(Card())
        }
    }
}

/// What each model did and cost. Speech and text are separate jobs with separate units, so each has its own part.
private struct CostCard: View {
    let usage: UsageLog
    @State private var period: UsageLog.Period? = .month

    var body: some View {
        let speech = usage.speech(period), text = usage.models(period).filter { !$0.isSpeech }
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Models and costs").font(.headline)
                Spacer()
                Picker("Period", selection: $period) {
                    Text("Today").tag(UsageLog.Period?.some(.day))
                    Text("Week").tag(UsageLog.Period?.some(.week))
                    Text("Month").tag(UsageLog.Period?.some(.month))
                    Text("Total").tag(UsageLog.Period?.none)
                }
                .pickerStyle(.segmented).tint(.selection)
                .labelsHidden()
                .fixedSize()
            }
            Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 9) {
                header("waveform", "Speech to text", "Turns your voice into words", ["Dictations", "Words", "Length"])
                ForEach(speech) { use in
                    row(use, [use.totals.requests.formatted(), use.totals.words.formatted(), use.isFree ? "–" : length(use.totals.seconds)])
                }
                if speech.isEmpty { empty("No dictations yet") }

                Divider().padding(.vertical, 4)

                header("sparkles", "Cleanup and rewriting", "Improves the text afterwards", ["Requests", "Tokens in", "Tokens out"])
                ForEach(text) { use in
                    row(use, [use.totals.requests, use.totals.inputTokens, use.totals.outputTokens].map { $0.formatted() })
                }
                if text.isEmpty { empty("Not used yet") }

                Divider().padding(.vertical, 4)

                GridRow {
                    Text("Total cost").gridCellColumns(4).gridCellAnchor(.leading)
                    Text((UsageLog.sum(speech).cost + UsageLog.sum(text).cost).dollars)
                }
                .fontWeight(.semibold)
            }
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            Text("gpt-transcribe is billed by length, the others by tokens. Costs are calculated from list prices, and requests that time out may be billed without being counted. Your Anthropic or OpenAI account has the exact bill.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .modifier(Card())
    }

    @ViewBuilder private func header(_ symbol: String, _ title: String, _ detail: String, _ columns: [String]) -> some View {
        // Outside a GridRow, so it spans the whole width.
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .frame(width: 26, height: 26)
                .background(.primary.opacity(0.07), in: .rect(cornerRadius: 7))
                .accessibilityHidden(true)
            Text(title).font(.callout.weight(.semibold))
            Text(detail).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        GridRow {
            Text("Model").gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(columns, id: \.self) { Text($0) }
            Text("Cost").frame(minWidth: 70, alignment: .trailing)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func row(_ use: UsageLog.ModelUse, _ values: [String]) -> some View {
        GridRow {
            ModelLabel(name: use.name, id: use.id)
            ForEach(Array(values.enumerated()), id: \.offset) { Text($0.element) }
            if use.isFree { Text("Free").foregroundStyle(.secondary) } else { Text(use.totals.cost.dollars) }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "1:22", or "1:02:03" from an hour on.
    private func length(_ seconds: Double) -> String {
        let duration = Duration.seconds(seconds.rounded())
        return seconds < 3600 ? duration.formatted(.time(pattern: .minuteSecond)) : duration.formatted(.time(pattern: .hourMinuteSecond))
    }
}

/// A model's name next to its colour.
private struct ModelLabel: View {
    let name: String, id: String

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(Color.model(id)).frame(width: 10, height: 10)
            Text(name).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WordTiles: View {
    let usage: UsageLog

    var body: some View {
        HStack(spacing: 14) {
            tile("Today", usage.totals(.day))
            tile("This week", usage.totals(.week))
            tile("This month", usage.totals(.month))
            tile("Total", usage.total)
        }
    }

    private func tile(_ title: String, _ totals: UsageLog.Totals) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(totals.words.formatted())
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("words in \(totals.dictations.formatted()) \(totals.dictations == 1 ? "dictation" : "dictations")")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .modifier(Card())
        .accessibilityElement(children: .combine)
    }
}

/// Words or cost over time, stacked by model. Speech and cleanup handle the same words, so they're never added up.
private struct ModelChart: View {
    let usage: UsageLog
    @State private var measure = Measure.transcribed
    @State private var period = UsageLog.Period.day
    @State private var selection: String?

    private enum Measure {
        case transcribed, cleaned, cost

        var caption: String {
            switch self {
            case .transcribed: "Every word you dictated, colored by what turned your speech into text."
            case .cleaned: "Words that were cleaned up afterwards, colored by the model that did it."
            case .cost: "What each model cost. Apple's speech recognition is free."
            }
        }
    }

    /// A model's part of a column.
    private struct Part: Identifiable { let id: String, name: String, start: Double, end: Double }

    private struct Column: Identifiable {
        let id: String, title: String, parts: [Part]
        var total: Double { parts.last?.end ?? 0 }
    }

    var body: some View {
        let columns = columns
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("Show", selection: $measure) {
                    Text("Transcribed").tag(Measure.transcribed)
                    Text("Cleaned up").tag(Measure.cleaned)
                    Text("Cost").tag(Measure.cost)
                }
                Spacer()
                Picker("Group by", selection: $period) {
                    Text("Days").tag(UsageLog.Period.day)
                    Text("Weeks").tag(UsageLog.Period.week)
                    Text("Months").tag(UsageLog.Period.month)
                }
            }
            .pickerStyle(.segmented).tint(.selection)
            .labelsHidden()
            .fixedSize(horizontal: false, vertical: true)
            legend(columns)
            chart(columns)
            Text(measure.caption).font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .modifier(Card())
        .onChange(of: period) { selection = nil }
    }

    private func legend(_ columns: [Column]) -> some View {
        let used = Set(columns.flatMap(\.parts).map(\.id))
        return HStack(spacing: 16) {
            ForEach(UsageLog.modelIDs.filter(used.contains), id: \.self) { ModelLabel(name: UsageLog.modelName($0), id: $0) }
            if used.isEmpty { Text("Nothing yet").foregroundStyle(.secondary) }
        }
        .font(.caption)
    }

    private func chart(_ columns: [Column]) -> some View {
        Chart(columns) { column in
            ForEach(column.parts) { part in
                BarMark(x: .value("Period", column.id), yStart: .value("From", part.start), yEnd: .value("To", part.end), width: .ratio(0.6))
                    .clipShape(Segment(isTop: part.id == column.parts.last?.id, isBottom: part.start == 0))
                    .foregroundStyle(Color.model(part.id).opacity(selection == nil || selection == column.id ? 1 : 0.45))
                    .accessibilityLabel("\(column.title), \(part.name)")
                    .accessibilityValue(format(part.end - part.start))
            }
            if selection == column.id {
                RuleMark(x: .value("Period", column.id))
                    .foregroundStyle(.clear)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) { details(column) }
            }
        }
        // Keeps columns without any use on the axis.
        .chartXScale(domain: columns.map(\.id))
        .chartXSelection(value: $selection)
        .chartYScale(domain: 0...max(measure == .cost ? 0.001 : 10, (columns.map(\.total).max() ?? 0) * 1.1))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { if let number = value.as(Double.self) { Text(measure == .cost ? number.dollars : number.formatted()) } }
            }
        }
        .chartXAxis {
            AxisMarks { value in
                // Every other label, always including the latest.
                if (columns.count - 1 - value.index).isMultiple(of: 2) { AxisValueLabel() }
            }
        }
        .frame(height: 170)
    }

    private func details(_ column: Column) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(column.title).font(.caption).foregroundStyle(.secondary)
            Text(format(column.total)).font(.callout.weight(.semibold))
            ForEach(column.parts.reversed()) { part in
                HStack(spacing: 12) {
                    ModelLabel(name: part.name, id: part.id)
                    Spacer(minLength: 0)
                    Text(format(part.end - part.start)).monospacedDigit()
                }
                .font(.caption)
            }
        }
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: .rect(cornerRadius: 8))
    }

    private func format(_ value: Double) -> String {
        measure == .cost ? value.dollars : "\(Int(value.rounded()).formatted()) words"
    }

    private var columns: [Column] {
        usage.history(period, count: period == .day ? 14 : 12).map { start, _ in
            let style = Date.FormatStyle.dateTime
            let label = period == .month ? start.formatted(style.month(.abbreviated)) : start.formatted(style.day().month(.abbreviated))
            let title = switch period {
            case .day: start.formatted(style.weekday(.wide).day().month())
            case .week: "Week of \(label)"
            case .month: start.formatted(style.month(.wide).year())
            }
            var values: [String: Double] = [:]
            switch measure {
            case .transcribed: for use in usage.speech(period, containing: start) { values[use.id] = Double(use.totals.words) }
            case .cleaned: for use in usage.models(period, containing: start) where !use.isSpeech { values[use.id] = Double(use.totals.words) }
            case .cost: for use in usage.models(period, containing: start) { values[use.id] = use.totals.cost }
            }
            var parts: [Part] = [], top = 0.0
            for id in UsageLog.modelIDs {
                guard let value = values[id], value > 0 else { continue }
                parts.append(Part(id: id, name: UsageLog.modelName(id), start: top, end: top + value))
                top += value
            }
            return Column(id: label, title: title, parts: parts)
        }
    }
}

/// One colour of a column: rounded at the top end, with a thin gap to the colour below.
private struct Segment: Shape {
    let isTop: Bool, isBottom: Bool

    func path(in rect: CGRect) -> Path {
        var rect = rect
        if !isBottom { rect.size.height -= min(1.5, rect.height / 2) }
        let radius = isTop ? min(4, rect.height) : 0
        return UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).path(in: rect)
    }
}

private struct CapCard: View {
    @Bindable var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monthly spending cap").font(.headline)
                    Text("At the cap, Murmur stops using paid services until next month: Apple recognizes your speech and your words are pasted unpolished.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                TextField("Cap", value: $settings.cap, format: .currency(code: "USD"))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 84)
                    .disabled(!settings.hasCap)
                    .onChange(of: settings.cap) { if settings.cap < 0 { settings.cap = 0 } }
                Toggle("Monthly spending cap", isOn: $settings.hasCap)
                    .toggleStyle(.switch).labelsHidden().tint(.brandCoral)
            }
            if settings.hasCap {
                let spent = settings.usage.totals(.month).cost
                ProgressView(value: min(spent, settings.cap), total: max(settings.cap, 0.0001))
                    .tint(settings.isCapReached ? .brandCoral : .selection)
                HStack(spacing: 6) {
                    if settings.isCapReached {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.brandCoral)
                    }
                    Text(settings.isCapReached ? "Cap reached: \(spent.dollars) spent this month"
                                               : "\(spent.dollars) of \(settings.cap.dollars) spent this month")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .modifier(Card())
    }
}
