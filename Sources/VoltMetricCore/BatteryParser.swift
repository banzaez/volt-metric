import Foundation

/// Parses raw `AppleSmartBattery` IORegistry property dictionaries into `BatterySnapshot`.
public enum BatteryParser {
    public static func parse(properties: [String: Any], now: Date = Date()) -> BatterySnapshot? {
        let batteryData = properties["BatteryData"] as? [String: Any]
        let telemetry = properties["PowerTelemetryData"] as? [String: Any]
        let adapterDetails = properties["AdapterDetails"] as? [String: Any]

        let rawPercent = intValue(properties["CurrentCapacity"])
            ?? intValue(batteryData?["CurrentCapacity"])
        let rawMaxPercent = intValue(properties["MaxCapacity"])
            ?? intValue(batteryData?["MaxCapacity"])
            ?? 100

        let percentage: Int
        if let rawPercent {
            if rawMaxPercent > 0 && rawMaxPercent != 100 {
                percentage = max(0, min(100, Int((Double(rawPercent) / Double(rawMaxPercent) * 100.0).rounded())))
            } else {
                percentage = max(0, min(100, rawPercent))
            }
        } else {
            return nil
        }

        let isCharging = boolValue(properties["IsCharging"]) ?? false
        let externalConnected = boolValue(properties["ExternalConnected"]) ?? false
        let fullyCharged = boolValue(properties["FullyCharged"]) ?? false

        let voltageMV = intValue(properties["Voltage"])
            ?? intValue(properties["AppleRawBatteryVoltage"])
            ?? 0

        let instantAmperageMA = signedInt64Value(properties["InstantAmperage"]).map { Int($0) }
            ?? signedInt64Value(properties["Amperage"]).map { Int($0) }
            ?? 0

        let averageAmperageMA = signedInt64Value(properties["Amperage"]).map { Int($0) }
            ?? instantAmperageMA

        // PowerTelemetryData.BatteryPower is in mW, stored as two's-complement UInt64 when negative.
        let telemetryBatteryPowerMW = signedInt64Value(telemetry?["BatteryPower"])
            ?? signedInt64Value(batteryData?["BatteryPower"])

        let batteryPowerWatts: Double
        if let mw = telemetryBatteryPowerMW, (mw != 0 || instantAmperageMA == 0) {
            batteryPowerWatts = Double(mw) / 1000.0
        } else {
            batteryPowerWatts = Double(voltageMV) * Double(instantAmperageMA) / 1_000_000.0
        }

        let systemLoadWatts = signedInt64Value(telemetry?["SystemLoad"]).map { Double($0) / 1000.0 }
        let adapterInputWatts = signedInt64Value(telemetry?["SystemPowerIn"])
            .flatMap { $0 > 0 ? Double($0) / 1000.0 : nil }

        let rawTimeToEmpty = intValue(properties["AvgTimeToEmpty"])
            ?? intValue(properties["TimeRemaining"])
            ?? intValue(batteryData?["AvgTimeToEmpty"])
        let timeToEmptyMinutes = validMinutes(rawTimeToEmpty)

        let rawTimeToFull = intValue(properties["AvgTimeToFull"])
        let timeToFullMinutes = validMinutes(rawTimeToFull)

        let currentCapacityMAh = intValue(properties["AppleRawCurrentCapacity"])
            ?? intValue(batteryData?["AppleRawCurrentCapacity"])
            ?? intValue(batteryData?["RemainingCapacity"])
            ?? 0

        let maxCapacityMAh = intValue(properties["AppleRawMaxCapacity"])
            ?? intValue(batteryData?["AppleRawMaxCapacity"])
            ?? intValue(batteryData?["FullChargeCapacity"])
            ?? 0

        let designCapacityMAh = intValue(properties["DesignCapacity"])
            ?? intValue(batteryData?["DesignCapacity"])
            ?? 0

        let nominalCapacityMAh = intValue(properties["NominalChargeCapacity"])
            ?? intValue(batteryData?["NominalChargeCapacity"])

        let cycleCount = intValue(properties["CycleCount"]) ?? 0
        let designCycleCount = intValue(properties["DesignCycleCount9C"])

        let temperatureCelsius = parseTemperature(properties["Temperature"])

        let adapter: AdapterInfo?
        let adapterWatts = intValue(adapterDetails?["Watts"])
        if externalConnected || (adapterWatts ?? 0) > 0 {
            let adapterVoltage = intValue(adapterDetails?["AdapterVoltage"]) ?? intValue(adapterDetails?["Voltage"])
            let adapterCurrent = intValue(adapterDetails?["Current"])
            let adapterName = (adapterDetails?["Description"] as? String)
                ?? (adapterDetails?["Name"] as? String)
            adapter = AdapterInfo(
                watts: adapterWatts,
                voltageMV: adapterVoltage,
                currentMA: adapterCurrent,
                name: adapterName
            )
        } else {
            adapter = nil
        }

        let deviceName = properties["DeviceName"] as? String
        let serial = properties["Serial"] as? String

        return BatterySnapshot(
            timestamp: now,
            percentage: percentage,
            isCharging: isCharging,
            externalConnected: externalConnected,
            fullyCharged: fullyCharged,
            voltageMV: voltageMV,
            instantAmperageMA: instantAmperageMA,
            averageAmperageMA: averageAmperageMA,
            batteryPowerWatts: batteryPowerWatts,
            systemLoadWatts: systemLoadWatts,
            adapterInputWatts: adapterInputWatts,
            timeToEmptyMinutes: timeToEmptyMinutes,
            timeToFullMinutes: timeToFullMinutes,
            currentCapacityMAh: currentCapacityMAh,
            maxCapacityMAh: maxCapacityMAh,
            designCapacityMAh: designCapacityMAh,
            nominalCapacityMAh: nominalCapacityMAh,
            cycleCount: cycleCount,
            designCycleCount: designCycleCount,
            temperatureCelsius: temperatureCelsius,
            adapter: adapter,
            deviceName: deviceName,
            serial: serial
        )
    }

    // MARK: - Private Helpers

    private static func validMinutes(_ value: Int?) -> Int? {
        guard let value, value > 0, value < 65535 else { return nil }
        return value
    }

    private static func parseTemperature(_ raw: Any?) -> Double? {
        guard let value = intValue(raw), value > 0 else { return nil }
        if (20_000...40_000).contains(value) {
            return Double(value) / 100.0 - 273.15
        } else if (100...10_000).contains(value) {
            return Double(value) / 100.0
        }
        return nil
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let bool = raw as? Bool { return bool }
        if let number = raw as? NSNumber { return number.boolValue }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let int = raw as? Int { return int }
        if let number = raw as? NSNumber { return number.intValue }
        if let uint = raw as? UInt64 { return Int(exactly: uint) }
        if let int64 = raw as? Int64 { return Int(exactly: int64) }
        return nil
    }

    /// Converts IORegistry unsigned 64-bit two's-complement integers into signed `Int64`.
    private static func signedInt64Value(_ raw: Any?) -> Int64? {
        guard let raw else { return nil }
        if let uint = raw as? UInt64 {
            return Int64(bitPattern: uint)
        }
        if let int64 = raw as? Int64 {
            return int64
        }
        if let int = raw as? Int {
            return Int64(int)
        }
        if let number = raw as? NSNumber {
            return Int64(bitPattern: number.uint64Value)
        }
        return nil
    }
}
