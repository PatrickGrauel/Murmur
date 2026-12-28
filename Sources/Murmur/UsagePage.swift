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

/// What each model used and cost.
private struct CostCard: View {
    let usage: UsageLog
    @State private var period: UsageLog.Period? = .month

    var body: some View {
        let models = usage.models(period)
        let sum = UsageLog.sum(models)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("AI costs").font(.headline)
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
            Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 9) {
                GridRow {
                    Text("Model").gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Text("Requests")
                    Text("Tokens in")
                    Text("Tokens out")
                    Text("Cost").frame(minWidth: 70, alignment: .trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(models) { use in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            ModelLabel(name: use.name, id: use.id)
                            if use.isSpeech {
                                Text("\(Duration.seconds(use.totals.seconds.rounded()).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))) of speech")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Text(use.totals.requests.formatted())
                        Text(use.isSpeech ? "–" : use.totals.inputTokens.formatted())
                        Text(use.isSpeech ? "–" : use.totals.outputTokens.formatted())
                        Text(use.totals.cost.dollars)
                    }
                }
                if models.isEmpty {
                    GridRow { Text("Nothing used yet").foregroundStyle(.secondary).gridCellColumns(5).gridCellAnchor(.leading) }
                }
                Divider()
                GridRow {
                    Text("All")
                    Text(sum.requests.formatted())
                    Text(sum.inputTokens.formatted())
                    Text(sum.outputTokens.formatted())
                    Text(sum.cost.dollars)
                }
                .fontWeight(.semibold)
            }
            .monospacedDigit()
            Text("gpt-transcribe is billed by the length of your recordings, not by tokens. Murmur counts the seconds. Apple's speech recognition is free and not listed. Costs are calculated from list prices. Requests that time out may be billed without being counted. Your Anthropic or OpenAI account has the exact bill.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .modifier(Card())
    }
}

/// A model's name next to its colour.
private struct ModelLabel: View {
    let name: String, id: String

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(Color.model(id)).frame(width: 10, height: 10)
            Text(name)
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

/// Words or cost over time, stacked by model.
private struct ModelChart: View {
    let usage: UsageLog
    @State private var measure = Measure.words
    @State private var period = UsageLog.Period.day
    @State private var selection: String?

    private enum Measure { case words, cost }

    /// A model's part of a column.
    private struct Part: Identifiable { let id: String, name: String, start: Double, end: Double }

    private struct Column: Identifiable {
        let id: String, title: String, parts: [Part]
        var total: Double { parts.last?.end ?? 0 }
    }

    /// Words that no model cleaned up, or that are from before Murmur counted models.
    private static let noModel = "none"

    var body: some View {
        let columns = columns
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("Show", selection: $measure) {
                    Text("Words").tag(Measure.words)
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
            if measure == .words {
                Text("Colored by the model that cleaned up the words.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .modifier(Card())
        .onChange(of: period) { selection = nil }
    }

    private func legend(_ columns: [Column]) -> some View {
        let used = Set(columns.flatMap(\.parts).map(\.id))
        return HStack(spacing: 16) {
            ForEach((UsageLog.modelIDs + [Self.noModel]).filter(used.contains), id: \.self) { ModelLabel(name: Self.name($0), id: $0) }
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
        .chartYScale(domain: 0...max(measure == .words ? 10 : 0.001, (columns.map(\.total).max() ?? 0) * 1.1))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { if let number = value.as(Double.self) { Text(measure == .words ? number.formatted() : number.dollars) } }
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
        measure == .words ? "\(Int(value.rounded()).formatted()) words" : value.dollars
    }

    private static func name(_ id: String) -> String { id == noModel ? "Without a model" : UsageLog.modelName(id) }

    private var columns: [Column] {
        usage.history(period, count: period == .day ? 14 : 12).map { start, totals in
            let style = Date.FormatStyle.dateTime
            let label = period == .month ? start.formatted(style.month(.abbreviated)) : start.formatted(style.day().month(.abbreviated))
            let title = switch period {
            case .day: start.formatted(style.weekday(.wide).day().month())
            case .week: "Week of \(label)"
            case .month: start.formatted(style.month(.wide).year())
            }
            var values: [String: Double] = [:]
            for use in usage.models(period, containing: start) {
                values[use.id] = measure == .words ? Double(use.totals.words) : use.totals.cost
            }
            if measure == .words { values[Self.noModel] = Double(totals.words) - values.values.reduce(0, +) }
            var parts: [Part] = [], top = 0.0
            for id in UsageLog.modelIDs + [Self.noModel] {
                guard let value = values[id], value > 0 else { continue }
                parts.append(Part(id: id, name: Self.name(id), start: top, end: top + value))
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
