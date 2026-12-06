import Foundation
import Combine

/// Visual style of the menu bar battery icon.
public enum BatteryIconStyle: String, CaseIterable, Identifiable, Sendable {
    case capsule
    case pillWithPercent
    case ring
    case minimalBar
    case textOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .capsule:
            return "Классическая"
        case .pillWithPercent:
            return "Процент внутри"
        case .ring:
            return "Кольцо"
        case .minimalBar:
            return "Минимал"
        case .textOnly:
            return "Только текст"
        }
    }
}

/// Color mode for the menu bar battery icon.
public enum IconColorMode: String, CaseIterable, Identifiable, Sendable {
    case monochrome
    case dynamic

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .monochrome:
            return "Монохромная"
        case .dynamic:
            return "Цветная по уровню"
        }
    }
}

/// Telemetry polling interval in seconds.
public enum UpdateInterval: Int, CaseIterable, Identifiable, Sendable {
    case two = 2
    case five = 5
    case ten = 10
    case thirty = 30

    public var id: Int { rawValue }

    public var title: String {
        "\(rawValue) сек"
    }

    public var timeInterval: TimeInterval {
        TimeInterval(rawValue)
    }
}

/// Persistent user preferences for the menu bar icon, menu sections, and top consumers.
@MainActor
public final class AppSettings: ObservableObject {
    private enum Keys {
        static let iconStyle = "voltmetric.iconStyle"
        static let colorMode = "voltmetric.colorMode"
        static let showPercentageNextToIcon = "voltmetric.showPercentageNextToIcon"
        static let showPowerNextToIcon = "voltmetric.showPowerNextToIcon"
        static let showTimeNextToIcon = "voltmetric.showTimeNextToIcon"
        static let showChargingGlyph = "voltmetric.showChargingGlyph"
        static let updateInterval = "voltmetric.updateInterval"

        // Menu sections visibility
        static let showPowerFlowInMenu = "voltmetric.showPowerFlowInMenu"
        static let showPowerDetailsInMenu = "voltmetric.showPowerDetailsInMenu"
        static let showPowerChartInMenu = "voltmetric.showPowerChartInMenu"
        static let showBatteryHealthInMenu = "voltmetric.showBatteryHealthInMenu"
        static let showTopConsumersInMenu = "voltmetric.showTopConsumersInMenu"

        // Top consumers configuration
        static let topConsumersLimit = "voltmetric.topConsumersLimit"
        static let topConsumersMode = "voltmetric.topConsumersMode"
        static let groupAppHelpers = "voltmetric.groupAppHelpers"
        static let showEstimatedWattsForConsumers = "voltmetric.showEstimatedWattsForConsumers"
    }

    private let defaults: UserDefaults

    @Published public var iconStyle: BatteryIconStyle {
        didSet { defaults.set(iconStyle.rawValue, forKey: Keys.iconStyle) }
    }

    @Published public var colorMode: IconColorMode {
        didSet { defaults.set(colorMode.rawValue, forKey: Keys.colorMode) }
    }

    @Published public var showPercentageNextToIcon: Bool {
        didSet { defaults.set(showPercentageNextToIcon, forKey: Keys.showPercentageNextToIcon) }
    }

    @Published public var showPowerNextToIcon: Bool {
        didSet { defaults.set(showPowerNextToIcon, forKey: Keys.showPowerNextToIcon) }
    }

    @Published public var showTimeNextToIcon: Bool {
        didSet { defaults.set(showTimeNextToIcon, forKey: Keys.showTimeNextToIcon) }
    }

    @Published public var showChargingGlyph: Bool {
        didSet { defaults.set(showChargingGlyph, forKey: Keys.showChargingGlyph) }
    }

    @Published public var updateInterval: UpdateInterval {
        didSet { defaults.set(updateInterval.rawValue, forKey: Keys.updateInterval) }
    }

    // MARK: - Menu Sections

    @Published public var showPowerFlowInMenu: Bool {
        didSet { defaults.set(showPowerFlowInMenu, forKey: Keys.showPowerFlowInMenu) }
    }

    @Published public var showPowerDetailsInMenu: Bool {
        didSet { defaults.set(showPowerDetailsInMenu, forKey: Keys.showPowerDetailsInMenu) }
    }

    @Published public var showPowerChartInMenu: Bool {
        didSet { defaults.set(showPowerChartInMenu, forKey: Keys.showPowerChartInMenu) }
    }

    @Published public var showBatteryHealthInMenu: Bool {
        didSet { defaults.set(showBatteryHealthInMenu, forKey: Keys.showBatteryHealthInMenu) }
    }

    @Published public var showTopConsumersInMenu: Bool {
        didSet { defaults.set(showTopConsumersInMenu, forKey: Keys.showTopConsumersInMenu) }
    }

    // MARK: - Top Consumers Settings

    @Published public var topConsumersLimit: TopConsumersLimit {
        didSet { defaults.set(topConsumersLimit.rawValue, forKey: Keys.topConsumersLimit) }
    }

    @Published public var topConsumersMode: TopConsumersMode {
        didSet { defaults.set(topConsumersMode.rawValue, forKey: Keys.topConsumersMode) }
    }

    @Published public var groupAppHelpers: Bool {
        didSet { defaults.set(groupAppHelpers, forKey: Keys.groupAppHelpers) }
    }

    @Published public var showEstimatedWattsForConsumers: Bool {
        didSet { defaults.set(showEstimatedWattsForConsumers, forKey: Keys.showEstimatedWattsForConsumers) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawStyle = defaults.string(forKey: Keys.iconStyle),
           let style = BatteryIconStyle(rawValue: rawStyle) {
            self.iconStyle = style
        } else {
            self.iconStyle = .capsule
        }

        if let rawColor = defaults.string(forKey: Keys.colorMode),
           let color = IconColorMode(rawValue: rawColor) {
            self.colorMode = color
        } else {
            self.colorMode = .dynamic
        }

        self.showPercentageNextToIcon = Self.bool(in: defaults, key: Keys.showPercentageNextToIcon, defaultValue: true)
        self.showPowerNextToIcon = Self.bool(in: defaults, key: Keys.showPowerNextToIcon, defaultValue: false)
        self.showTimeNextToIcon = Self.bool(in: defaults, key: Keys.showTimeNextToIcon, defaultValue: false)
        self.showChargingGlyph = Self.bool(in: defaults, key: Keys.showChargingGlyph, defaultValue: true)

        let rawInterval = defaults.integer(forKey: Keys.updateInterval)
        self.updateInterval = UpdateInterval(rawValue: rawInterval) ?? .five

        self.showPowerFlowInMenu = Self.bool(in: defaults, key: Keys.showPowerFlowInMenu, defaultValue: true)
        self.showPowerDetailsInMenu = Self.bool(in: defaults, key: Keys.showPowerDetailsInMenu, defaultValue: true)
        self.showPowerChartInMenu = Self.bool(in: defaults, key: Keys.showPowerChartInMenu, defaultValue: true)
        self.showBatteryHealthInMenu = Self.bool(in: defaults, key: Keys.showBatteryHealthInMenu, defaultValue: true)
        self.showTopConsumersInMenu = Self.bool(in: defaults, key: Keys.showTopConsumersInMenu, defaultValue: true)

        let rawLimit = defaults.integer(forKey: Keys.topConsumersLimit)
        self.topConsumersLimit = TopConsumersLimit(rawValue: rawLimit) ?? .five

        if let rawMode = defaults.string(forKey: Keys.topConsumersMode),
           let mode = TopConsumersMode(rawValue: rawMode) {
            self.topConsumersMode = mode
        } else {
            self.topConsumersMode = .appsOnly
        }

        self.groupAppHelpers = Self.bool(in: defaults, key: Keys.groupAppHelpers, defaultValue: true)
        self.showEstimatedWattsForConsumers = Self.bool(in: defaults, key: Keys.showEstimatedWattsForConsumers, defaultValue: true)
    }

    private static func bool(in defaults: UserDefaults, key: String, defaultValue: Bool) -> Bool {
        defaults.object(forKey: key) != nil ? defaults.bool(forKey: key) : defaultValue
    }
}
