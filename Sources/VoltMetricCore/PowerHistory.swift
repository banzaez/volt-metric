import Foundation

/// A single power telemetry sample for rolling averages and sparkline rendering.
public struct PowerSample: Equatable, Sendable {
    public let timestamp: Date
    public let batteryPowerWatts: Double
    public let systemLoadWatts: Double?
    public let percentage: Int

    public init(timestamp: Date, batteryPowerWatts: Double, systemLoadWatts: Double?, percentage: Int) {
        self.timestamp = timestamp
        self.batteryPowerWatts = batteryPowerWatts
        self.systemLoadWatts = systemLoadWatts
        self.percentage = percentage
    }
}

/// Ring-like bounded history of recent battery power samples.
public final class PowerHistory {
    public let maxSamples: Int
    private(set) public var samples: [PowerSample] = []

    public init(maxSamples: Int = 120) {
        self.maxSamples = max(1, maxSamples)
    }

    public func append(_ snapshot: BatterySnapshot) {
        let sample = PowerSample(
            timestamp: snapshot.timestamp,
            batteryPowerWatts: snapshot.batteryPowerWatts,
            systemLoadWatts: snapshot.systemLoadWatts,
            percentage: snapshot.percentage
        )
        samples.append(sample)
        if samples.count > maxSamples {
            samples.removeFirst(samples.count - maxSamples)
        }
    }

    public func samples(within seconds: TimeInterval, now: Date = Date()) -> [PowerSample] {
        let cutoff = now.addingTimeInterval(-seconds)
        return samples.filter { $0.timestamp >= cutoff }
    }

    public func averageBatteryPower(within seconds: TimeInterval, now: Date = Date()) -> Double? {
        let window = samples(within: seconds, now: now)
        guard !window.isEmpty else { return nil }
        let sum = window.reduce(0.0) { $0 + $1.batteryPowerWatts }
        return sum / Double(window.count)
    }

    public func averageSystemLoad(within seconds: TimeInterval, now: Date = Date()) -> Double? {
        let loads = samples(within: seconds, now: now).compactMap(\.systemLoadWatts)
        guard !loads.isEmpty else { return nil }
        return loads.reduce(0.0, +) / Double(loads.count)
    }

    public func minMaxBatteryPower(within seconds: TimeInterval, now: Date = Date()) -> (min: Double, max: Double)? {
        let window = samples(within: seconds, now: now)
        guard let first = window.first else { return nil }
        var minVal = first.batteryPowerWatts
        var maxVal = first.batteryPowerWatts
        for sample in window.dropFirst() {
            minVal = min(minVal, sample.batteryPowerWatts)
            maxVal = max(maxVal, sample.batteryPowerWatts)
        }
        return (minVal, maxVal)
    }
}
