import SwiftUI
import AppKit
import ServiceManagement
import VoltMetricCore

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "Основные"
    case menu = "Меню"
    case icon = "Значок"
    case topConsumers = "Топ расхода"
    case diagnostics = "Диагностика"
    case about = "О программе"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .general: return "Автозапуск и опрос датчиков"
        case .menu: return "Отображаемые строки и блоки"
        case .icon: return "Вид иконки в строке меню"
        case .topConsumers: return "Мониторинг нагрузки процессов"
        case .diagnostics: return "Здоровье, циклы и датчики"
        case .about: return "Информация о приложении"
        }
    }

    var iconName: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .menu: return "menubar.dock.rectangle"
        case .icon: return "battery.100percent.bolt"
        case .topConsumers: return "flame.fill"
        case .diagnostics: return "waveform.path.ecg"
        case .about: return "cube.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: TelemetryStore
    @ObservedObject var settings: AppSettings

    @State private var selectedSection: SettingsSection = .general
    @State private var launchAtLogin: Bool = false
    @State private var launchAtLoginNeedsApproval: Bool = false
    @State private var launchAtLoginError: String?

    init(store: TelemetryStore) {
        self.store = store
        self.settings = store.settings
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebarView
                .frame(width: 220)

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 16) {
                    sectionHeader(selectedSection)

                    switch selectedSection {
                    case .general:
                        generalSectionContent
                    case .menu:
                        menuSectionContent
                    case .icon:
                        iconSectionContent
                    case .topConsumers:
                        topConsumersSectionContent
                    case .diagnostics:
                        diagnosticsSectionContent
                    case .about:
                        aboutSectionContent
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 680, idealWidth: 700, minHeight: 520, idealHeight: 600)
        .onAppear {
            syncLaunchAtLoginState()
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                AppIconView(size: 32)

                VStack(alignment: .leading, spacing: 1) {
                    Text("VoltMetric")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(sidebarStatusText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(SettingsSection.allCases) { section in
                        sidebarButton(for: section)
                    }
                }
                .padding(.horizontal, 8)
            }

            Spacer()
        }
        .background(VisualEffectBlur(material: .sidebar, blendingMode: .behindWindow))
    }

    private var sidebarStatusText: String {
        guard let snap = store.snapshot else {
            return "Нет данных"
        }
        let load = snap.systemLoadWatts ?? abs(snap.batteryPowerWatts)
        return "\(snap.percentage)% • \(BatteryFormatting.formatWatts(load, signed: false))"
    }

    private func sidebarButton(for section: SettingsSection) -> some View {
        let isSelected = selectedSection == section
        return Button(action: {
            selectedSection = section
        }) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? Color.blue : Color.blue.opacity(0.12))
                        .frame(width: 24, height: 24)

                    Image(systemName: section.iconName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : Color.blue)
                }

                Text(section.rawValue)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ section: SettingsSection) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.blue.opacity(0.14))
                    .frame(width: 32, height: 32)

                Image(systemName: section.iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.blue)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(section.rawValue)
                    .font(.system(size: 16, weight: .semibold))
                Text(section.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 2)
    }

    // MARK: - 1. Основные (General)

    private var generalSectionContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                GlassToggleRow(
                    icon: "power",
                    title: "Запускать при входе в систему",
                    subtitle: "Автоматически открывать VoltMetric в строке меню при старте macOS",
                    isOn: Binding(
                        get: { launchAtLogin },
                        set: { updateLaunchAtLogin($0) }
                    )
                )

                if launchAtLoginNeedsApproval {
                    HStack(spacing: 8) {
                        Text("Требуется подтверждение в «Объектах входа»")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Открыть настройки") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .controlSize(.small)
                    }
                    .padding(.leading, 34)
                }

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 34)
                }
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Интервал опроса датчиков питания")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Text(settings.updateInterval.title)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.blue)
                        .monospacedDigit()
                }

                Text("Частота чтения телеметрии AppleSmartBattery (меньше — быстрее отклик ваттметра).")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(UpdateInterval.allCases) { interval in
                        let isSelected = settings.updateInterval == interval
                        Button(action: {
                            settings.updateInterval = interval
                        }) {
                            Text(interval.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .rounded))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? Color.blue.opacity(0.16) : Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(isSelected ? Color.blue.opacity(0.45) : Color.clear, lineWidth: 0.8)
                                )
                                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                    Spacer()
                }
            }
            .glassCard()
        }
    }

    // MARK: - 2. Меню (Menu)

    private var menuSectionContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Блоки в поповере")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                GlassToggleRow(
                    icon: "bolt.horizontal.fill",
                    title: "Схема потоков мощности",
                    subtitle: "Поток мощности в ваттах: Адаптер → На Mac + В батарею",
                    isOn: $settings.showPowerFlowInMenu
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "info.circle.fill",
                    title: "Подробности мощности (В, мА, адаптер)",
                    subtitle: "Напряжение, сила тока, номинал блока питания и средняя за 5 мин",
                    isOn: $settings.showPowerDetailsInMenu
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "chart.xyaxis.line",
                    title: "Мини-график мощности",
                    subtitle: "Спарклайн динамики мощности за последние 10 минут",
                    isOn: $settings.showPowerChartInMenu
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "flame.fill",
                    title: "Топ расхода приложений",
                    subtitle: "Список приложений с наибольшей нагрузкой CPU и оценкой в Ваттах",
                    isOn: $settings.showTopConsumersInMenu
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "heart.text.square.fill",
                    title: "Строка телеметрии (Здоровье • Температура • Циклы)",
                    subtitle: "Компактная сводка параметров аккумулятора под основным блоком",
                    isOn: $settings.showBatteryHealthInMenu
                )
            }
            .glassCard()
        }
    }

    // MARK: - 3. Значок (Menu Bar Icon)

    private var iconSectionContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Предпросмотр в строке меню")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Текущий вид значка в статус-баре macOS")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                previewPill
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Стиль иконки")
                    .font(.system(size: 12.5, weight: .medium))

                ForEach(BatteryIconStyle.allCases) { style in
                    let isSelected = settings.iconStyle == style
                    Button(action: {
                        settings.iconStyle = style
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                            Text(style.title)
                                .font(.system(size: 12))
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                Divider().opacity(0.35)

                Text("Цвет иконки")
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.top, 2)

                ForEach(IconColorMode.allCases) { mode in
                    let isSelected = settings.colorMode == mode
                    Button(action: {
                        settings.colorMode = mode
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                            Text(mode.title)
                                .font(.system(size: 12))
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(settings.iconStyle == .textOnly)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "bolt.fill",
                    title: "Значок зарядки (молния)",
                    subtitle: "Показывать индикатор питания от сети поверх иконки",
                    isOn: $settings.showChargingGlyph
                )
                .disabled(settings.iconStyle == .textOnly || settings.iconStyle == .pillWithPercent)
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                Text("Текст в строке меню")
                    .font(.system(size: 12.5, weight: .medium))

                GlassToggleRow(
                    icon: "percent",
                    title: "Показывать проценты рядом с иконкой",
                    isOn: $settings.showPercentageNextToIcon
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "bolt.circle.fill",
                    title: "Показывать мощность (Вт) в строке меню",
                    isOn: $settings.showPowerNextToIcon
                )

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "clock.fill",
                    title: "Показывать оставшееся время",
                    isOn: $settings.showTimeNextToIcon
                )
            }
            .glassCard()
        }
    }

    @ViewBuilder
    private var previewPill: some View {
        let iconImage = BatteryIconRenderer.renderIcon(
            snapshot: store.snapshot,
            style: settings.iconStyle,
            colorMode: settings.colorMode,
            showChargingGlyph: settings.showChargingGlyph
        )
        let titleString = BatteryIconRenderer.statusBarAttributedTitle(
            snapshot: store.snapshot,
            settings: settings
        ).string

        HStack(spacing: 3) {
            if let iconImage {
                Image(nsImage: iconImage)
                    .renderingMode(settings.colorMode == .monochrome ? .template : .original)
            }
            if !titleString.isEmpty {
                Text(titleString.trimmingCharacters(in: .whitespaces))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    // MARK: - 4. Топ расхода (Top Consumers)

    private var topConsumersSectionContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                GlassToggleRow(
                    icon: "flame.fill",
                    title: "Показывать топ расхода в меню",
                    subtitle: "Отображать процессы с наибольшей нагрузкой CPU",
                    isOn: $settings.showTopConsumersInMenu
                )

                Divider().opacity(0.35)

                HStack {
                    Text("Количество позиций")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Button("Обновить сейчас") {
                        store.refreshNow()
                    }
                    .controlSize(.small)
                }

                HStack(spacing: 6) {
                    ForEach(TopConsumersLimit.allCases) { limit in
                        let isSelected = settings.topConsumersLimit == limit
                        Button(action: {
                            settings.topConsumersLimit = limit
                        }) {
                            Text(limit.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .rounded))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? Color.blue.opacity(0.16) : Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(isSelected ? Color.blue.opacity(0.45) : Color.clear, lineWidth: 0.8)
                                )
                                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                    Spacer()
                }
                .disabled(!settings.showTopConsumersInMenu)
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Какие процессы учитывать")
                    .font(.system(size: 12.5, weight: .medium))

                ForEach(TopConsumersMode.allCases) { mode in
                    let isSelected = settings.topConsumersMode == mode
                    Button(action: {
                        settings.topConsumersMode = mode
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                            Text(mode.title)
                                .font(.system(size: 12))
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .disabled(!settings.showTopConsumersInMenu)
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                GlassToggleRow(
                    icon: "square.stack.3d.up.fill",
                    title: "Объединять фоновые процессы приложения",
                    subtitle: "Группировать вкладки и хелперы (например, Chrome Helper) в одну строку с иконкой приложения",
                    isOn: $settings.groupAppHelpers
                )
                .disabled(!settings.showTopConsumersInMenu)

                Divider().opacity(0.35)

                GlassToggleRow(
                    icon: "bolt.fill",
                    title: "Показывать примерный расход в Ваттах (~Вт)",
                    subtitle: "Распределяет текущую нагрузку системы пропорционально загрузке CPU",
                    isOn: $settings.showEstimatedWattsForConsumers
                )
                .disabled(!settings.showTopConsumersInMenu)
            }
            .glassCard()
        }
    }

    // MARK: - 5. Диагностика (Diagnostics)

    @ViewBuilder
    private var diagnosticsSectionContent: some View {
        if let snap = store.snapshot {
            let health = snap.healthPercent ?? 0
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Здоровье аккумулятора")
                                .font(.system(size: 13, weight: .medium))
                            Text("Отношение текущей максимальной ёмкости к заводской проектной")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(snap.healthPercent.map { String(format: "%.1f%%", $0) } ?? "—")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.blue)
                            .monospacedDigit()
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.10))
                                .frame(height: 6)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.blue.opacity(0.8), Color.blue],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(6, geo.size.width * CGFloat(min(100, max(0, health)) / 100.0)), height: 6)
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        let curMax = BatteryFormatting.formatIntWithSpaces(snap.maxCapacityMAh)
                        let design = BatteryFormatting.formatIntWithSpaces(snap.designCapacityMAh)
                        Text("Текущая макс.: \(curMax) мА·ч (\(String(format: "%.1f Вт·ч", snap.maxWh)))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Проектная: \(design) мА·ч")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .glassCard()

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    diagMetricCard(
                        title: "Циклы перезарядки",
                        value: "\(snap.cycleCount)",
                        subtitle: snap.designCycleCount.map { "Из \($0) расчётных" } ?? "Количество циклов",
                        icon: "arrow.triangle.2.circlepath"
                    )

                    diagMetricCard(
                        title: "Температура",
                        value: snap.temperatureCelsius.map { String(format: "%.1f °C", $0) } ?? "Нет данных",
                        subtitle: snap.temperatureCelsius == nil ? "Не передаётся контроллером" : "Датчик аккумулятора",
                        icon: "thermometer.medium"
                    )

                    diagMetricCard(
                        title: "Напряжение",
                        value: String(format: "%.2f В", snap.voltageVolts),
                        subtitle: "Текущий вольтаж",
                        icon: "bolt.fill"
                    )

                    diagMetricCard(
                        title: "Сила тока",
                        value: "\(BatteryFormatting.formatIntWithSpaces(snap.instantAmperageMA)) мА",
                        subtitle: snap.instantAmperageMA >= 0 ? "Ток заряда / сети" : "Ток разряда",
                        icon: "speedometer"
                    )

                    diagMetricCard(
                        title: "Мощность батареи",
                        value: BatteryFormatting.formatWatts(snap.batteryPowerWatts, signed: true),
                        subtitle: batteryPowerSubtitle(for: snap),
                        icon: "battery.100percent.bolt"
                    )

                    let macLoad = snap.systemLoadWatts ?? abs(snap.batteryPowerWatts)
                    diagMetricCard(
                        title: "Расход Mac",
                        value: BatteryFormatting.formatWatts(macLoad, signed: false),
                        subtitle: snap.externalConnected
                            ? "Адаптер: \(BatteryFormatting.formatWatts(snap.adapterInputWatts ?? macLoad, signed: false))"
                            : "От аккумулятора",
                        icon: "laptopcomputer"
                    )
                }

                if snap.currentCapacityMAh > 0 || snap.nominalCapacityMAh != nil || snap.deviceName != nil || snap.serial != nil {
                    VStack(spacing: 8) {
                        if snap.currentCapacityMAh > 0 {
                            let curCap = BatteryFormatting.formatIntWithSpaces(snap.currentCapacityMAh)
                            aboutInfoRow(
                                label: "Текущий остаток заряда",
                                value: "\(curCap) мА·ч (\(String(format: "%.1f Вт·ч", snap.currentWh)))"
                            )
                        }
                        if let nominal = snap.nominalCapacityMAh {
                            if snap.currentCapacityMAh > 0 { Divider().opacity(0.3) }
                            aboutInfoRow(
                                label: "Номинальная ёмкость",
                                value: "\(BatteryFormatting.formatIntWithSpaces(nominal)) мА·ч"
                            )
                        }
                        if let device = snap.deviceName, !device.isEmpty {
                            Divider().opacity(0.3)
                            aboutInfoRow(label: "Контроллер", value: device)
                        }
                        if let serial = snap.serial, !serial.isEmpty {
                            Divider().opacity(0.3)
                            aboutInfoRow(label: "Серийный номер", value: serial)
                        }
                    }
                    .glassCard()
                }

                if snap.externalConnected, let adapter = snap.adapter {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.blue.opacity(0.12))
                                .frame(width: 34, height: 34)

                            Image(systemName: "powerplug.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.blue)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(adapter.name ?? "Адаптер питания")
                                .font(.system(size: 12.5, weight: .medium))
                            Text(adapterDetailsText(for: adapter))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .glassCard()
                }
            }
        } else {
            Text("Аккумулятор не обнаружен")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .glassCard()
        }
    }

    private func diagMetricCard(title: String, value: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 34, height: 34)

                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.blue)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(value)
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54, alignment: .leading)
        .glassCard(cornerRadius: 9, padding: 12)
    }

    // MARK: - 6. О программе (About)

    private var aboutSectionContent: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

        return VStack(spacing: 14) {
            AppIconView(size: 80)
                .padding(.top, 8)

            VStack(spacing: 3) {
                Text("VoltMetric")
                    .font(.system(size: 18, weight: .semibold))
                Text("Версия \(version) (\(build))")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Text("Лёгкая утилита для мониторинга потоков мощности в ваттах, анализа нагрузки процессов и диагностики аккумулятора MacBook.")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)

            VStack(spacing: 8) {
                aboutInfoRow(label: "Телеметрия питания", value: "IOKit AppleSmartBattery")
                Divider().opacity(0.3)
                aboutInfoRow(label: "Уведомления питания", value: "IOPSNotificationRunLoopSource")
                Divider().opacity(0.3)
                aboutInfoRow(label: "Платформа", value: "macOS 14+")
            }
            .glassCard()
        }
        .frame(maxWidth: .infinity)
    }

    private func aboutInfoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
        }
    }

    // MARK: - Helpers

    private func batteryPowerSubtitle(for snapshot: BatterySnapshot) -> String {
        if snapshot.batteryPowerWatts >= 0.1 {
            return "Заряд в батарею"
        }
        if snapshot.batteryPowerWatts <= -0.1 {
            return "Разряд из батареи"
        }
        return snapshot.externalConnected ? "Пауза / Обход" : "Без нагрузки"
    }

    private func adapterDetailsText(for adapter: AdapterInfo) -> String {
        var details: [String] = []
        if let w = adapter.watts, w > 0 {
            details.append("Номинал \(w) Вт")
        }
        if let v = adapter.voltageMV, v > 0 {
            details.append(String(format: "%.1f В", Double(v) / 1000.0))
        }
        if let c = adapter.currentMA, c > 0 {
            details.append("\(c) мА")
        }
        return details.isEmpty ? "Подключён" : details.joined(separator: " • ")
    }

    private func syncLaunchAtLoginState() {
        let status = SMAppService.mainApp.status
        launchAtLogin = (status == .enabled)
        launchAtLoginNeedsApproval = (status == .requiresApproval)
    }

    private func updateLaunchAtLogin(_ enable: Bool) {
        launchAtLoginError = nil
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            syncLaunchAtLoginState()
        } catch {
            syncLaunchAtLoginState()
            if !Bundle.main.bundlePath.hasSuffix(".app") {
                launchAtLoginError = "Доступно при запуске из собранного VoltMetric.app"
            } else {
                launchAtLoginError = error.localizedDescription
            }
        }
    }
}
