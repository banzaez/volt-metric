import Foundation

/// Russian-localized formatting helpers for battery and power telemetry.
public enum BatteryFormatting {
    private static let minusSign = "\u{2212}"

    public static func formatWatts(_ watts: Double, signed: Bool = true, compact: Bool = false) -> String {
        let absVal = abs(watts)
        let formattedNumber = String(format: "%.1f", absVal)
        let prefix: String
        if signed {
            if watts < -0.05 {
                prefix = minusSign
            } else if watts > 0.05 {
                prefix = "+"
            } else {
                prefix = ""
            }
        } else {
            prefix = ""
        }
        let unit = compact ? "W" : " Вт"
        return "\(prefix)\(formattedNumber)\(unit)"
    }

    public static func formatDuration(minutes: Int, compact: Bool = false) -> String {
        let clamped = max(0, minutes)
        let hours = clamped / 60
        let mins = clamped % 60
        if compact {
            return String(format: "%d:%02d", hours, mins)
        }
        if hours > 0 {
            return "\(hours) ч \(mins) мин"
        }
        return "\(mins) мин"
    }

    public static func formatStateTitle(_ state: PowerState) -> String {
        switch state {
        case .charging:
            return "Заряжается"
        case .discharging:
            return "Разряжается"
        case .charged:
            return "Заряжена"
        case .pluggedInNotCharging:
            return "От сети"
        }
    }

    public static func formatIntWithSpaces(_ value: Int) -> String {
        let isNegative = value < 0
        let digits = String(abs(value))
        var result = ""
        for (idx, char) in digits.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                result.append(" ")
            }
            result.append(char)
        }
        let formatted = String(result.reversed())
        return isNegative ? "\(minusSign)\(formatted)" : formatted
    }
}
