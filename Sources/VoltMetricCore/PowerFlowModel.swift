import Foundation

/// Describes how electrical power is currently flowing between adapter, battery, and Mac.
public enum PowerFlowTopology: Equatable, Sendable {
    /// On battery: battery powers the Mac directly.
    case batteryToMac(watts: Double)
    /// Plugged in and charging: adapter powers both the Mac and the battery.
    case adapterToMacAndBattery(
        adapterInWatts: Double,
        adapterRatedWatts: Int?,
        toMacWatts: Double,
        toBatteryWatts: Double
    )
    /// Plugged in and idle/charged: adapter powers the Mac, battery is idle.
    case adapterToMacOnly(
        adapterInWatts: Double,
        adapterRatedWatts: Int?,
        toMacWatts: Double
    )
    /// Heavy load while plugged in: both adapter and battery supply power to the Mac.
    case adapterAndBatteryToMac(
        adapterInWatts: Double,
        adapterRatedWatts: Int?,
        fromBatteryWatts: Double,
        toMacWatts: Double
    )
}

/// View-ready power flow model derived from a `BatterySnapshot`.
public struct PowerFlowModel: Equatable, Sendable {
    public let topology: PowerFlowTopology
    public let batteryPercentage: Int
    public let powerState: PowerState

    public init(snapshot: BatterySnapshot) {
        self.batteryPercentage = snapshot.percentage
        self.powerState = snapshot.powerState

        if !snapshot.externalConnected {
            let macWatts = snapshot.systemLoadWatts ?? abs(snapshot.batteryPowerWatts)
            self.topology = .batteryToMac(watts: max(0.0, macWatts))
            return
        }

        if snapshot.batteryPowerWatts > 0.1 {
            let toBattery = snapshot.batteryPowerWatts
            let toMac = snapshot.systemLoadWatts ?? max(0.0, (snapshot.adapterInputWatts ?? toBattery) - toBattery)
            let adapterIn = snapshot.adapterInputWatts ?? (toMac + toBattery)
            self.topology = .adapterToMacAndBattery(
                adapterInWatts: max(0.0, adapterIn),
                adapterRatedWatts: snapshot.adapter?.watts,
                toMacWatts: max(0.0, toMac),
                toBatteryWatts: max(0.0, toBattery)
            )
        } else if snapshot.batteryPowerWatts < -0.1 {
            let fromBattery = abs(snapshot.batteryPowerWatts)
            let toMac = snapshot.systemLoadWatts ?? ((snapshot.adapterInputWatts ?? 0.0) + fromBattery)
            let adapterIn = snapshot.adapterInputWatts ?? max(0.0, toMac - fromBattery)
            self.topology = .adapterAndBatteryToMac(
                adapterInWatts: max(0.0, adapterIn),
                adapterRatedWatts: snapshot.adapter?.watts,
                fromBatteryWatts: max(0.0, fromBattery),
                toMacWatts: max(0.0, toMac)
            )
        } else {
            let toMac = snapshot.systemLoadWatts ?? snapshot.adapterInputWatts ?? 0.0
            let adapterIn = snapshot.adapterInputWatts ?? toMac
            self.topology = .adapterToMacOnly(
                adapterInWatts: max(0.0, adapterIn),
                adapterRatedWatts: snapshot.adapter?.watts,
                toMacWatts: max(0.0, toMac)
            )
        }
    }
}
