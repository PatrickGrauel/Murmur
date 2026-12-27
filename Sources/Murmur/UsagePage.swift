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
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Model").font(.callout)
                Text(settings.model == .haiku ? "Fastest and cheapest" : "More careful, slower, about 20× the price")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Model", selection: $settings.model) {
                ForEach(ClaudeModel.allCases, id: \.self) { Text($0.name) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }
}

struct UsagePage: View {
    @Bindable var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Usage", detail: "Murmur saves these counts on your Mac, never what you said.") {}
            WordTiles(usage: settings.usage)
            WordChart(usage: settings.usage)
            costs
            CapCard(settings: settings)
            ModelPicker(settings: settings).padding(16).modifier(Card())
        }
    }

    private var costs: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Claude").font(.headline)
            Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 9) {
                GridRow {
                    Text("").gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Text("Tokens in")
                    Text("Tokens out")
                    Text("Cost").frame(minWidth: 70, alignment: .trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                row("Today", settings.usage.totals(.day))
                row("This week", settings.usage.totals(.week))
                row("This month", settings.usage.totals(.month))
                Divider()
                row("Total", settings.usage.total).fontWeight(.semibold)
            }
            .monospacedDigit()
            Text("Calculated from the tokens Claude reports and list prices. Requests that time out may be billed without being counted. Your Console account has the exact bill.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .modifier(Card())
    }

    private func row(_ title: String, _ totals: UsageLog.Totals) -> some View {
        GridRow {
            Text(title)
            Text(totals.inputTokens.formatted())
            Text(totals.outputTokens.formatted())
            Text(totals.cost.dollars)
        }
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
    @Environment(\.colorScheme) private var colorScheme

    private struct Column: Identifiable { let id: String, title: String, words: Int }

    /// Teal steps checked for contrast against the light and dark window background.
    private var barColor: Color {
        colorScheme == .dark ? Color(red: 0.071, green: 0.659, blue: 0.612) : Color(red: 0, green: 0.549, blue: 0.494)
    }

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
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Chart(columns) { column in
                BarMark(x: .value("Period", column.id), y: .value("Words", column.words), width: .ratio(0.6))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(barColor.opacity(selection == nil || selection == column.id ? 1 : 0.45))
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
                    Text("At the cap, Murmur stops calling Claude and pastes your words unpolished until next month.")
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
                    .toggleStyle(.switch).labelsHidden().tint(.brandTeal)
            }
            if settings.hasCap {
                let spent = settings.usage.totals(.month).cost
                ProgressView(value: min(spent, settings.cap), total: max(settings.cap, 0.0001))
                    .tint(settings.isCapReached ? .brandCoral : .brandTeal)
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
