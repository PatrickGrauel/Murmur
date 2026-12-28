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
            WordChart(usage: settings.usage)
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
                            Text(use.name)
                            if use.isSpeech {
                                Text("OpenAI speech, \((use.totals.seconds / 60).formatted(.number.precision(.fractionLength(1)))) minutes")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Text(use.isEarlier ? "–" : use.totals.requests.formatted())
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
                    Text("")
                    Text(sum.inputTokens.formatted())
                    Text(sum.outputTokens.formatted())
                    Text(sum.cost.dollars)
                }
                .fontWeight(.semibold)
            }
            .monospacedDigit()
            Text(note(models)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .modifier(Card())
    }

    private var sum: UsageLog.Totals { period.map { usage.totals($0) } ?? usage.total }

    private func note(_ models: [UsageLog.ModelUse]) -> String {
        (models.contains(where: \.isEarlier) ? "“Earlier” is from before Murmur counted each model. " : "")
            + "Apple's speech recognition is free and not listed. Costs are calculated from list prices. Requests that time out may be billed without being counted. Your Anthropic or OpenAI account has the exact bill."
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

private struct WordChart: View {
    let usage: UsageLog
    @State private var period = UsageLog.Period.day
    @State private var selection: String?

    private struct Column: Identifiable { let id: String, title: String, words: Int }

    var body: some View {
        let columns = columns
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Words dictated").font(.headline)
                Spacer()
                Picker("Group by", selection: $period) {
                    Text("Days").tag(UsageLog.Period.day)
                    Text("Weeks").tag(UsageLog.Period.week)
                    Text("Months").tag(UsageLog.Period.month)
                }
                .pickerStyle(.segmented).tint(.selection)
                .labelsHidden()
                .fixedSize()
            }
            Chart(columns) { column in
                BarMark(x: .value("Period", column.id), y: .value("Words", column.words), width: .ratio(0.6))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(Color.chartBar.opacity(selection == nil || selection == column.id ? 1 : 0.45))
                if selection == column.id {
                    RuleMark(x: .value("Period", column.id))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(column.title).font(.caption).foregroundStyle(.secondary)
                                Text("\(column.words.formatted()) words").font(.callout.weight(.semibold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.regularMaterial, in: .rect(cornerRadius: 8))
                        }
                }
            }
            .chartXSelection(value: $selection)
            .chartYScale(domain: 0...max(10, (columns.map(\.words).max() ?? 0) * 11 / 10))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) {
                    AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                    AxisValueLabel()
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
        .padding(16)
        .modifier(Card())
        .onChange(of: period) { selection = nil }
    }

    private var columns: [Column] {
        usage.history(period, count: period == .day ? 14 : 12).map { start, totals in
            let style = Date.FormatStyle.dateTime
            let label = period == .month ? start.formatted(style.month(.abbreviated)) : start.formatted(style.day().month(.abbreviated))
            let title = switch period {
            case .day: start.formatted(style.weekday(.wide).day().month())
            case .week: "Week of \(label)"
            case .month: start.formatted(style.month(.wide).year())
            }
            return Column(id: label, title: title, words: totals.words)
        }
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
