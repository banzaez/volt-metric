import SwiftUI
import AppKit
import VoltMetricCore

struct MainPopoverView: View {
    @ObservedObject var store: TelemetryStore

    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    var body: some View {
        let settings = store.settings

        VStack(alignment: .leading, spacing: 0) {
            // MARK: - 1. Header Summary
            headerSummarySection
                .padding(.horizontal, 14)
                .padding(.top, 16)
                .padding(.bottom, 14)

            if let snapshot = store.snapshot {
                let hasSparkline = settings.showPowerChartInMenu && store.recentSamples.count >= 2
                let showPowerBlock = settings.showPowerFlowInMenu || settings.showPowerDetailsInMenu || hasSparkline

                if showPowerBlock {
                    menuDivider

                    // MARK: - 2. Power Distribution & Telemetry
                    powerDistributionSection(snapshot: snapshot, hasSparkline: hasSparkline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                }

                if settings.showTopConsumersInMenu {
                    menuDivider

                    // MARK: - 3. Top Consumers
                    topConsumersSection
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                }
            }

            menuDivider

            // MARK: - 4. Footer Actions
            VStack(spacing: 3) {
                NativeMenuItem(
                    title: "Обновить сейчас",
                    shortcut: "⌘R",
                    keyEquivalent: KeyEquivalent("r"),
                    action: {
                        store.refreshNow()
                    }
                )

                NativeMenuItem(
                    title: "Настройки...",
                    shortcut: "⌘,",
                    keyEquivalent: KeyEquivalent(","),
                    action: {
                        onOpenSettings()
                    }
                )

                menuDivider
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)

                NativeMenuItem(
                    title: "Завершить VoltMetric",
                    shortcut: "⌘Q",
                    keyEquivalent: KeyEquivalent("q"),
                    action: {
                        onQuit()
                    }
                )
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .frame(width: 304)
        .background(VisualEffectBlur(material: .popover, blendingMode: .behindWindow))
    }

    // MARK: - 1. Header Summary

    @ViewBuilder
    private var headerSummarySection: some View {
        if let snapshot = store.snapshot {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Аккумулятор")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Text("\(snapshot.percentage)%")
                        .font(.system(size: 13, weight: .bold))
                        .monospacedDigit()
                }

                summaryRow(
                    label: "Состояние",
                    value: BatteryFormatting.formatStateTitle(snapshot.powerState)
                )

                if let minutes = snapshot.activeTimeRemainingMinutes {
                    let timeLabel = snapshot.powerState == .charging
                        ? "До полного заряда"
                        : "Осталось времени"
                    summaryRow(
                        label: timeLabel,
                        value: BatteryFormatting.formatDuration(minutes: minutes)
                    )
                }

                if store.settings.showBatteryHealthInMenu {
                    let parts = compactTelemetryParts(for: snapshot)
                    if !parts.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(Array(parts.enumerated()), id: \.offset) { idx, part in
                                if idx > 0 {
                                    Text("•")
                                }
                                Text(part)
                            }
                        }
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                        .padding(.top, 4)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Аккумулятор не обнаружен")
                    .font(.system(size: 13, weight: .bold))
                Text("Ожидание данных IOKit AppleSmartBattery...")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func compactTelemetryParts(for snapshot: BatterySnapshot) -> [String] {
        var parts: [String] = []
        if let health = snapshot.healthPercent {
            parts.append(String(format: "Здоровье %.1f%%", health))
        }
        if let temp = snapshot.temperatureCelsius {
            parts.append(String(format: "%.1f °C", temp))
        }
        if snapshot.cycleCount > 0 || snapshot.maxCapacityMAh > 0 {
            parts.append("\(snapshot.cycleCount) цикл.")
        }
        return parts
    }

    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    // MARK: - 2. Power Distribution

    private func powerDistributionSection(snapshot: BatterySnapshot, hasSparkline: Bool) -> some View {
        let model = PowerFlowModel(snapshot: snapshot)
        let settings = store.settings
        let isAC = snapshot.externalConnected

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Распределение питания")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(statusBadgeText(for: model.topology))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isAC ? Color.blue : Color.secondary)
            }

            if settings.showPowerFlowInMenu {
                powerFlowPills(topology: model.topology, percentage: snapshot.percentage)

                if isAC {
                    powerSplitBar(topology: model.topology)
                }
            }

            if settings.showPowerDetailsInMenu {
                powerDetailsLines(snapshot: snapshot)
            }

            if hasSparkline {
                PowerSparklineCard(
                    samples: store.recentSamples,
                    isChargingOrAC: snapshot.batteryPowerWatts >= 0
                )
            }
        }
    }

    private func statusBadgeText(for topology: PowerFlowTopology) -> String {
        switch topology {
        case .batteryToMac:
            return "От батареи"
        case .adapterToMacAndBattery:
            return "От сети • Зарядка"
        case .adapterToMacOnly:
            return "От сети • Питание"
        case .adapterAndBatteryToMac:
            return "Сеть + Батарея"
        }
    }

    @ViewBuilder
    private func powerFlowPills(topology: PowerFlowTopology, percentage: Int) -> some View {
        switch topology {
        case .batteryToMac(let watts):
            HStack(spacing: 8) {
                powerPill(
                    icon: batterySymbolName(percentage: percentage, charging: false),
                    watts: BatteryFormatting.formatWatts(watts, signed: false),
                    caption: "Из батареи"
                )

                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "laptopcomputer",
                    watts: BatteryFormatting.formatWatts(watts, signed: false),
                    caption: "Расход Mac"
                )
            }

        case .adapterToMacAndBattery(let adapterIn, _, let toMac, let toBattery):
            HStack(spacing: 5) {
                powerPill(
                    icon: "powerplug.fill",
                    watts: BatteryFormatting.formatWatts(adapterIn, signed: false),
                    caption: "Адаптер"
                )

                Image(systemName: "arrow.right")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "laptopcomputer",
                    watts: BatteryFormatting.formatWatts(toMac, signed: false),
                    caption: "На Mac"
                )

                Text("+")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "bolt.fill",
                    watts: BatteryFormatting.formatWatts(toBattery, signed: false),
                    caption: "В батарею"
                )
            }

        case .adapterToMacOnly(let adapterIn, _, let toMac):
            HStack(spacing: 5) {
                powerPill(
                    icon: "powerplug.fill",
                    watts: BatteryFormatting.formatWatts(adapterIn, signed: false),
                    caption: "Адаптер"
                )

                Image(systemName: "arrow.right")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "laptopcomputer",
                    watts: BatteryFormatting.formatWatts(toMac, signed: false),
                    caption: "На Mac"
                )

                Text("+")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "pause.fill",
                    watts: BatteryFormatting.formatWatts(0, signed: false),
                    caption: "Пауза"
                )
            }

        case .adapterAndBatteryToMac(let adapterIn, _, let fromBattery, let toMac):
            HStack(spacing: 5) {
                powerPill(
                    icon: "powerplug.fill",
                    watts: BatteryFormatting.formatWatts(adapterIn, signed: false),
                    caption: "Адаптер"
                )

                Text("+")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: batterySymbolName(percentage: percentage, charging: false),
                    watts: BatteryFormatting.formatWatts(fromBattery, signed: false),
                    caption: "Из батареи"
                )

                Image(systemName: "arrow.right")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)

                powerPill(
                    icon: "laptopcomputer",
                    watts: BatteryFormatting.formatWatts(toMac, signed: false),
                    caption: "На Mac"
                )
            }
        }
    }

    @ViewBuilder
    private func powerSplitBar(topology: PowerFlowTopology) -> some View {
        switch topology {
        case .adapterToMacAndBattery(_, _, let toMac, let toBattery):
            let total = max(0.5, toMac + toBattery)
            let macShare = min(max(0.12, toMac / total), 0.88)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Capsule()
                        .fill(Color.primary.opacity(0.45))
                        .frame(width: geo.size.width * CGFloat(macShare), height: 3)
                    Capsule()
                        .fill(Color.blue.opacity(0.65))
                        .frame(maxWidth: .infinity)
                        .frame(height: 3)
                }
            }
            .frame(height: 3)

        case .adapterToMacOnly:
            Capsule()
                .fill(Color.primary.opacity(0.45))
                .frame(maxWidth: .infinity)
                .frame(height: 3)

        case .adapterAndBatteryToMac(let adapterIn, _, let fromBattery, _):
            let total = max(0.5, adapterIn + fromBattery)
            let adapterShare = min(max(0.12, adapterIn / total), 0.88)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Capsule()
                        .fill(Color.blue.opacity(0.65))
                        .frame(width: geo.size.width * CGFloat(adapterShare), height: 3)
                    Capsule()
                        .fill(Color.orange.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .frame(height: 3)
                }
            }
            .frame(height: 3)

        case .batteryToMac:
            EmptyView()
        }
    }

    private func powerPill(icon: String, watts: String, caption: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(watts)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 5)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )

            Text(caption)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }

    private func powerDetailsLines(snapshot: BatterySnapshot) -> some View {
        let voltageText = String(format: "%.2f В", snapshot.voltageVolts)
        let amperageText = "\(BatteryFormatting.formatIntWithSpaces(snapshot.instantAmperageMA)) мА"

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text("\(voltageText) • \(amperageText)")
                if let rated = snapshot.adapter?.watts, rated > 0, snapshot.externalConnected {
                    Text("•")
                    Text("БП \(rated) Вт")
                }
                Spacer()
                if let avg5m = store.average5mWatts {
                    Text("Сред. 5м: \(BatteryFormatting.formatWatts(avg5m, signed: true, compact: true))")
                }
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
        }
    }

    // MARK: - 3. Top Consumers

    private var topConsumersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Топ \(store.settings.topConsumersLimit.rawValue) расхода")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            if !store.topConsumers.isEmpty {
                VStack(spacing: 5) {
                    ForEach(store.topConsumers) { consumer in
                        consumerRow(consumer)
                            .frame(height: 24)
                    }
                }
            } else {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.blue.opacity(0.12))
                            .frame(width: 28, height: 28)

                        Image(systemName: store.isLoadingConsumers ? "clock.arrow.circlepath" : "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.blue)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isLoadingConsumers ? "Сбор данных..." : "Нет энергоёмких приложений")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)

                        Text(store.isLoadingConsumers ? "Сканирование активных процессов" : "Нагрузка всех процессов в норме")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
            }
        }
    }

    private func consumerRow(_ consumer: PowerConsumer) -> some View {
        HStack(spacing: 8) {
            if let icon = store.consumerIcon(for: consumer) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 17, height: 17)
            } else {
                Image(systemName: "gearshape")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 17, height: 17)
            }

            Text(consumer.name)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .lineLimit(1)

            if consumer.processCount > 1 {
                Text("×\(consumer.processCount)")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }

            Spacer(minLength: 4)

            Text(String(format: "%.1f%%", consumer.cpuPercent))
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .monospacedDigit()

            if store.settings.showEstimatedWattsForConsumers, let watts = consumer.estimatedWatts {
                Text("~\(BatteryFormatting.formatWatts(watts, signed: false, compact: true))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Helpers

    private var menuDivider: some View {
        Divider()
            .opacity(0.4)
    }

    private func batterySymbolName(percentage: Int, charging: Bool) -> String {
        if charging {
            return "battery.100percent.bolt"
        }
        switch percentage {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

// MARK: - SwiftUI Power Sparkline Card

private struct PowerSparklineCard: View {
    let samples: [PowerSample]
    let isChargingOrAC: Bool

    var body: some View {
        let values = samples.map(\.batteryPowerWatts)
        let minWatts = values.min() ?? 0
        let maxWatts = values.max() ?? 0
        let avgWatts = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let strokeColor: Color = isChargingOrAC ? .green : .orange

        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let padX: CGFloat = 6
                let padY: CGFloat = 6
                let innerW = max(1, width - padX * 2)
                let innerH = max(1, height - padY * 2)
                let range = max(0.5, maxWatts - minWatts)

                let firstTime = samples.first?.timestamp.timeIntervalSince1970 ?? 0
                let lastTime = samples.last?.timestamp.timeIntervalSince1970 ?? 0
                let timeSpan = lastTime - firstTime

                let points: [CGPoint] = samples.enumerated().map { idx, sample in
                    let xRatio: CGFloat
                    if timeSpan >= 0.001 {
                        xRatio = CGFloat((sample.timestamp.timeIntervalSince1970 - firstTime) / timeSpan)
                    } else {
                        xRatio = samples.count > 1 ? CGFloat(idx) / CGFloat(samples.count - 1) : 0
                    }
                    let yRatio = CGFloat((sample.batteryPowerWatts - minWatts) / range)
                    return CGPoint(
                        x: padX + xRatio * innerW,
                        y: height - padY - yRatio * innerH
                    )
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.04))

                    if minWatts < 0 && maxWatts > 0 {
                        let zeroY = height - padY - CGFloat((0 - minWatts) / range) * innerH
                        Path { path in
                            path.move(to: CGPoint(x: padX, y: zeroY))
                            path.addLine(to: CGPoint(x: width - padX, y: zeroY))
                        }
                        .stroke(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                    }

                    if points.count >= 2 {
                        Path { path in
                            guard let first = points.first, let last = points.last else { return }
                            path.move(to: CGPoint(x: first.x, y: height))
                            for pt in points {
                                path.addLine(to: pt)
                            }
                            path.addLine(to: CGPoint(x: last.x, y: height))
                            path.closeSubpath()
                        }
                        .fill(strokeColor.opacity(0.16))

                        Path { path in
                            guard let first = points.first else { return }
                            path.move(to: first)
                            for pt in points.dropFirst() {
                                path.addLine(to: pt)
                            }
                        }
                        .stroke(
                            strokeColor,
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .frame(height: 44)

            HStack {
                Text("Мин \(BatteryFormatting.formatWatts(minWatts, signed: true, compact: true))")
                Spacer()
                Text("Сред \(BatteryFormatting.formatWatts(avgWatts, signed: true, compact: true))")
                Spacer()
                Text("Макс \(BatteryFormatting.formatWatts(maxWatts, signed: true, compact: true))")
            }
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
            .monospacedDigit()
        }
    }
}
