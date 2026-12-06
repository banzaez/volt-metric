import Foundation

/// Represents the current charging/discharging state of the battery.
public enum PowerState: Equatable, Sendable {
    case charging
    case discharging
    case charged
    case pluggedInNotCharging
}

/// Information about the connected power adapter, if available.
public struct AdapterInfo: Equatable, Sendable {
    public let watts: Int?
    public let voltageMV: Int?
    public let currentMA: Int?
    public let name: String?

    public init(watts: Int?, voltageMV: Int?, currentMA: Int?, name: String?) {
        self.watts = watts
        self.voltageMV = voltageMV
        self.currentMA = currentMA
        self.name = name
    }
}

/// Immutable snapshot of battery and power telemetry at a point in time.
public struct BatterySnapshot: Equatable, Sendable {
    public let timestamp: Date
    public let percentage: Int
    public let isCharging: Bool
    public let externalConnected: Bool
    public let fullyCharged: Bool

    public let voltageMV: Int
    public let instantAmperageMA: Int
    public let averageAmperageMA: Int

    /// Signed battery power in Watts (negative = discharging, positive = charging).
    public let batteryPowerWatts: Double
    public let systemLoadWatts: Double?
    public let adapterInputWatts: Double?

    public let timeToEmptyMinutes: Int?
    public let timeToFullMinutes: Int?

    public let currentCapacityMAh: Int
    public let maxCapacityMAh: Int
    public let designCapacityMAh: Int
    public let nominalCapacityMAh: Int?

    public let cycleCount: Int
    public let designCycleCount: Int?
    public let temperatureCelsius: Double?

    public let adapter: AdapterInfo?
    public let deviceName: String?
    public let serial: String?

    public init(
        timestamp: Date,
        percentage: Int,
        isCharging: Bool,
        externalConnected: Bool,
        fullyCharged: Bool,
        voltageMV: Int,
        instantAmperageMA: Int,
        averageAmperageMA: Int,
        batteryPowerWatts: Double,
        systemLoadWatts: Double?,
        adapterInputWatts: Double?,
        timeToEmptyMinutes: Int?,
        timeToFullMinutes: Int?,
        currentCapacityMAh: Int,
        maxCapacityMAh: Int,
        designCapacityMAh: Int,
        nominalCapacityMAh: Int?,
        cycleCount: Int,
        designCycleCount: Int?,
        temperatureCelsius: Double?,
        adapter: AdapterInfo?,
        deviceName: String?,
        serial: String?
    ) {
        self.timestamp = timestamp
        self.percentage = percentage
        self.isCharging = isCharging
        self.externalConnected = externalConnected
        self.fullyCharged = fullyCharged
        self.voltageMV = voltageMV
        self.instantAmperageMA = instantAmperageMA
        self.averageAmperageMA = averageAmperageMA
        self.batteryPowerWatts = batteryPowerWatts
        self.systemLoadWatts = systemLoadWatts
        self.adapterInputWatts = adapterInputWatts
        self.timeToEmptyMinutes = timeToEmptyMinutes
        self.timeToFullMinutes = timeToFullMinutes
        self.currentCapacityMAh = currentCapacityMAh
        self.maxCapacityMAh = maxCapacityMAh
        self.designCapacityMAh = designCapacityMAh
        self.nominalCapacityMAh = nominalCapacityMAh
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.temperatureCelsius = temperatureCelsius
        self.adapter = adapter
        self.deviceName = deviceName
        self.serial = serial
    }

    public var powerState: PowerState {
        if isCharging {
            return .charging
        }
        if externalConnected {
            if fullyCharged || percentage >= 100 {
                return .charged
            }
            return .pluggedInNotCharging
        }
        return .discharging
    }

    public var healthPercent: Double? {
        guard designCapacityMAh > 0, maxCapacityMAh > 0 else { return nil }
        return Double(maxCapacityMAh) / Double(designCapacityMAh) * 100.0
    }

    public var voltageVolts: Double {
        Double(voltageMV) / 1000.0
    }

    public var currentWh: Double {
        Double(currentCapacityMAh) * voltageVolts / 1000.0
    }

    public var maxWh: Double {
        Double(maxCapacityMAh) * voltageVolts / 1000.0
    }

    public var activeTimeRemainingMinutes: Int? {
        switch powerState {
        case .charging:
            return timeToFullMinutes
        case .discharging:
            return timeToEmptyMinutes
        case .charged, .pluggedInNotCharging:
            return nil
        }
    }
}
