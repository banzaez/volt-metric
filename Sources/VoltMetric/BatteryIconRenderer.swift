import AppKit
import VoltMetricCore

/// Renders crisp vector battery icons and monospaced status bar titles.
@MainActor
enum BatteryIconRenderer {
    static func renderIcon(
        snapshot: BatterySnapshot?,
        style: BatteryIconStyle,
        colorMode: IconColorMode,
        showChargingGlyph: Bool,
        appearance: NSAppearance? = nil
    ) -> NSImage? {
        guard style != .textOnly else { return nil }

        let percentage = snapshot?.percentage ?? 0
        let state = snapshot?.powerState ?? .discharging
        let isTemplate = (colorMode == .monochrome)

        let imageSize: NSSize
        switch style {
        case .capsule:
            imageSize = NSSize(width: 26, height: 22)
        case .pillWithPercent:
            imageSize = NSSize(width: 30, height: 22)
        case .ring:
            imageSize = NSSize(width: 18, height: 22)
        case .minimalBar:
            imageSize = NSSize(width: 24, height: 22)
        case .textOnly:
            return nil
        }

        let image = NSImage(size: imageSize, flipped: false) { bounds in
            let draw = {
                let fillColor = resolvedFillColor(
                    percentage: percentage,
                    state: state,
                    isTemplate: isTemplate
                )
                let outlineColor = isTemplate
                    ? NSColor.black
                    : NSColor.labelColor.withAlphaComponent(0.85)

                switch style {
                case .capsule:
                    drawCapsuleBattery(
                        in: bounds,
                        percentage: percentage,
                        state: state,
                        fillColor: fillColor,
                        outlineColor: outlineColor,
                        showChargingGlyph: showChargingGlyph,
                        isTemplate: isTemplate
                    )
                case .pillWithPercent:
                    drawPillWithPercent(
                        in: bounds,
                        percentage: percentage,
                        state: state,
                        fillColor: fillColor,
                        outlineColor: outlineColor,
                        isTemplate: isTemplate
                    )
                case .ring:
                    drawRingBattery(
                        in: bounds,
                        percentage: percentage,
                        state: state,
                        fillColor: fillColor,
                        outlineColor: outlineColor,
                        showChargingGlyph: showChargingGlyph
                    )
                case .minimalBar:
                    drawMinimalBar(
                        in: bounds,
                        percentage: percentage,
                        state: state,
                        fillColor: fillColor,
                        outlineColor: outlineColor,
                        showChargingGlyph: showChargingGlyph
                    )
                case .textOnly:
                    break
                }
            }

            if let appearance {
                appearance.performAsCurrentDrawingAppearance {
                    draw()
                }
            } else {
                draw()
            }

            return true
        }

        image.isTemplate = isTemplate
        return image
    }

    static func statusBarAttributedTitle(
        snapshot: BatterySnapshot?,
        settings: AppSettings
    ) -> NSAttributedString {
        guard let snapshot else {
            return NSAttributedString(
                string: " --%",
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
                ]
            )
        }

        var parts: [String] = []

        let shouldShowPercent = settings.showPercentageNextToIcon
            || (settings.iconStyle == .textOnly && !settings.showPowerNextToIcon && !settings.showTimeNextToIcon)

        if shouldShowPercent {
            parts.append("\(snapshot.percentage)%")
        }

        if settings.showPowerNextToIcon {
            parts.append(BatteryFormatting.formatWatts(snapshot.batteryPowerWatts, signed: true, compact: true))
        }

        if settings.showTimeNextToIcon, let mins = snapshot.activeTimeRemainingMinutes {
            parts.append(BatteryFormatting.formatDuration(minutes: mins, compact: true))
        }

        guard !parts.isEmpty else {
            return NSAttributedString(string: "")
        }

        let prefix = settings.iconStyle == .textOnly ? "" : " "
        let text = prefix + parts.joined(separator: " · ")

        return NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ]
        )
    }

    // MARK: - Style Drawing

    private static func drawCapsuleBattery(
        in bounds: NSRect,
        percentage: Int,
        state: PowerState,
        fillColor: NSColor,
        outlineColor: NSColor,
        showChargingGlyph: Bool,
        isTemplate: Bool
    ) {
        let bodyWidth: CGFloat = 22
        let bodyHeight: CGFloat = 12
        let bodyRect = NSRect(
            x: 1,
            y: (bounds.height - bodyHeight) / 2,
            width: bodyWidth,
            height: bodyHeight
        )

        // Outer body
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 3.2, yRadius: 3.2)
        bodyPath.lineWidth = 1.25
        outlineColor.setStroke()
        bodyPath.stroke()

        // Positive terminal nub
        let nubRect = NSRect(
            x: bodyRect.maxX + 1.0,
            y: bounds.midY - 2.25,
            width: 1.8,
            height: 4.5
        )
        let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.9, yRadius: 0.9)
        outlineColor.withAlphaComponent(isTemplate ? 0.85 : 0.75).setFill()
        nubPath.fill()

        // Inner fill
        let inset: CGFloat = 2.0
        let maxFillWidth = bodyRect.width - inset * 2
        let ratio = CGFloat(max(0, min(100, percentage))) / 100.0
        let fillWidth = max(percentage > 0 ? 2.0 : 0.0, maxFillWidth * ratio)

        if fillWidth > 0 {
            let fillRect = NSRect(
                x: bodyRect.minX + inset,
                y: bodyRect.minY + inset,
                width: fillWidth,
                height: bodyRect.height - inset * 2
            )
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.6, yRadius: 1.6)
            fillColor.setFill()
            fillPath.fill()
        }

        // Optional charging / external glyph
        if showChargingGlyph && (state == .charging || state == .pluggedInNotCharging) {
            if isTemplate {
                drawTemplateBoltGlyph(centeredIn: bodyRect)
            } else {
                drawBoltGlyph(
                    centeredIn: bodyRect,
                    color: NSColor.white,
                    outlineShadow: NSColor.black.withAlphaComponent(0.45)
                )
            }
        }
    }

    private static func drawPillWithPercent(
        in bounds: NSRect,
        percentage: Int,
        state: PowerState,
        fillColor: NSColor,
        outlineColor: NSColor,
        isTemplate: Bool
    ) {
        let bodyWidth: CGFloat = 26
        let bodyHeight: CGFloat = 13.5
        let bodyRect = NSRect(
            x: 1,
            y: (bounds.height - bodyHeight) / 2,
            width: bodyWidth,
            height: bodyHeight
        )

        // Outer stroke
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 3.5, yRadius: 3.5)
        bodyPath.lineWidth = 1.2
        outlineColor.setStroke()
        bodyPath.stroke()

        // Nub
        let nubRect = NSRect(x: bodyRect.maxX + 1.0, y: bounds.midY - 2.25, width: 1.7, height: 4.5)
        let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.85, yRadius: 0.85)
        outlineColor.withAlphaComponent(0.8).setFill()
        nubPath.fill()

        // Fill bar inside pill
        let inset: CGFloat = 1.75
        let maxFillWidth = bodyRect.width - inset * 2
        let ratio = CGFloat(max(0, min(100, percentage))) / 100.0
        let fillWidth = max(percentage > 0 ? 2.5 : 0.0, maxFillWidth * ratio)

        if fillWidth > 0 {
            let fillRect = NSRect(
                x: bodyRect.minX + inset,
                y: bodyRect.minY + inset,
                width: fillWidth,
                height: bodyRect.height - inset * 2
            )
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 2.0, yRadius: 2.0)
            fillColor.withAlphaComponent(isTemplate ? 0.35 : 0.88).setFill()
            fillPath.fill()
        }

        // Percentage text centered inside
        let text = "\(percentage)"
        let font = NSFont.monospacedDigitSystemFont(ofSize: percentage == 100 ? 8.5 : 9.5, weight: .bold)
        let textColor: NSColor
        if isTemplate {
            textColor = NSColor.black
        } else if percentage > 55 {
            textColor = NSColor.white
        } else {
            textColor = NSColor.labelColor
        }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let attrString = NSAttributedString(string: text, attributes: attributes)
        let textSize = attrString.size()
        let textRect = NSRect(
            x: bodyRect.midX - textSize.width / 2,
            y: bodyRect.midY - textSize.height / 2 + 0.2,
            width: textSize.width,
            height: textSize.height
        )
        attrString.draw(in: textRect)

        // Subtle top-right dot if charging
        if state == .charging {
            let dotRect = NSRect(x: bodyRect.maxX - 3.5, y: bodyRect.maxY - 3.5, width: 2.4, height: 2.4)
            if isTemplate {
                if let cgContext = NSGraphicsContext.current?.cgContext {
                    cgContext.saveGState()
                    cgContext.setBlendMode(.clear)
                    NSColor.clear.setFill()
                    NSBezierPath(ovalIn: dotRect.insetBy(dx: -0.7, dy: -0.7)).fill()
                    cgContext.restoreGState()
                }
                NSColor.black.setFill()
            } else {
                NSColor.white.withAlphaComponent(0.9).setFill()
            }
            NSBezierPath(ovalIn: dotRect).fill()
        }
    }

    private static func drawRingBattery(
        in bounds: NSRect,
        percentage: Int,
        state: PowerState,
        fillColor: NSColor,
        outlineColor: NSColor,
        showChargingGlyph: Bool
    ) {
        let diameter: CGFloat = 14
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = diameter / 2
        let lineWidth: CGFloat = 2.4

        // Background track
        let trackPath = NSBezierPath()
        trackPath.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        trackPath.lineWidth = lineWidth
        outlineColor.withAlphaComponent(0.22).setStroke()
        trackPath.stroke()

        // Progress arc from 12 o'clock (90 deg) clockwise
        let ratio = CGFloat(max(0, min(100, percentage))) / 100.0
        if ratio > 0 {
            let startAngle: CGFloat = 90
            let endAngle: CGFloat = 90 - 360 * ratio
            let arcPath = NSBezierPath()
            arcPath.appendArc(
                withCenter: center,
                radius: radius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: true
            )
            arcPath.lineWidth = lineWidth
            arcPath.lineCapStyle = .round
            fillColor.setStroke()
            arcPath.stroke()
        }

        if showChargingGlyph && (state == .charging || state == .pluggedInNotCharging) {
            let glyphRect = NSRect(x: center.x - 4, y: center.y - 4.5, width: 8, height: 9)
            drawBoltGlyph(centeredIn: glyphRect, color: fillColor, outlineShadow: nil)
        }
    }

    private static func drawMinimalBar(
        in bounds: NSRect,
        percentage: Int,
        state: PowerState,
        fillColor: NSColor,
        outlineColor: NSColor,
        showChargingGlyph: Bool
    ) {
        let barWidth: CGFloat = 22
        let barHeight: CGFloat = 7
        let barRect = NSRect(
            x: 1,
            y: (bounds.height - barHeight) / 2,
            width: barWidth,
            height: barHeight
        )

        let trackPath = NSBezierPath(roundedRect: barRect, xRadius: 3.5, yRadius: 3.5)
        outlineColor.withAlphaComponent(0.22).setFill()
        trackPath.fill()

        outlineColor.withAlphaComponent(0.55).setStroke()
        trackPath.lineWidth = 1.0
        trackPath.stroke()

        let ratio = CGFloat(max(0, min(100, percentage))) / 100.0
        let fillWidth = max(percentage > 0 ? 3.0 : 0.0, (barRect.width - 2.0) * ratio)
        if fillWidth > 0 {
            let fillRect = NSRect(
                x: barRect.minX + 1.0,
                y: barRect.minY + 1.0,
                width: fillWidth,
                height: barRect.height - 2.0
            )
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 2.5, yRadius: 2.5)
            fillColor.setFill()
            fillPath.fill()
        }

        if showChargingGlyph && (state == .charging || state == .pluggedInNotCharging) {
            let dotRect = NSRect(x: barRect.maxX - 4.5, y: barRect.maxY + 1.2, width: 3.2, height: 3.2)
            fillColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }
    }

    private static func drawTemplateBoltGlyph(centeredIn rect: NSRect) {
        let bolt = makeBoltPath(centeredIn: rect)

        if let cgContext = NSGraphicsContext.current?.cgContext {
            cgContext.saveGState()
            cgContext.setBlendMode(.clear)
            bolt.lineWidth = 2.4
            bolt.lineJoinStyle = .round
            NSColor.clear.setStroke()
            bolt.stroke()
            cgContext.restoreGState()
        }

        NSColor.black.setFill()
        bolt.fill()
    }

    private static func drawBoltGlyph(
        centeredIn rect: NSRect,
        color: NSColor,
        outlineShadow: NSColor?
    ) {
        let bolt = makeBoltPath(centeredIn: rect)

        if let outlineShadow {
            bolt.lineWidth = 1.6
            bolt.lineJoinStyle = .round
            outlineShadow.setStroke()
            bolt.stroke()
        }

        color.setFill()
        bolt.fill()
    }

    private static func makeBoltPath(centeredIn rect: NSRect) -> NSBezierPath {
        let cx = rect.midX
        let cy = rect.midY

        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: cx + 1.1, y: cy + 4.3))
        bolt.line(to: NSPoint(x: cx - 2.3, y: cy - 0.1))
        bolt.line(to: NSPoint(x: cx + 0.1, y: cy - 0.1))
        bolt.line(to: NSPoint(x: cx - 1.1, y: cy - 4.3))
        bolt.line(to: NSPoint(x: cx + 2.3, y: cy + 0.1))
        bolt.line(to: NSPoint(x: cx - 0.1, y: cy + 0.1))
        bolt.close()
        return bolt
    }

    private static func resolvedFillColor(
        percentage: Int,
        state: PowerState,
        isTemplate: Bool
    ) -> NSColor {
        if isTemplate {
            return NSColor.black
        }

        switch state {
        case .charging, .charged:
            return NSColor.systemGreen
        case .pluggedInNotCharging:
            return NSColor.systemBlue
        case .discharging:
            if percentage <= 15 {
                return NSColor.systemRed
            } else if percentage <= 30 {
                return NSColor.systemOrange
            } else {
                return NSColor.systemGreen
            }
        }
    }
}
