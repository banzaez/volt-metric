import AppKit
import SwiftUI

// MARK: - VoltMetric App Icon Generator & View

@MainActor
public enum AppIconGenerator {
    private static var imageCache: [String: NSImage] = [:]

    public static func makeImage(size: CGFloat = 256) -> NSImage {
        makeBitmapImage(size: size, fullBleed: false)
    }

    public static func makeBitmapImage(size: CGFloat = 256, fullBleed: Bool = false) -> NSImage {
        let px = max(1, Int(size.rounded()))
        let cacheKey = "\(px)_\(fullBleed)"
        if let cached = imageCache[cacheKey] {
            return cached
        }

        let image = NSImage(size: NSSize(width: size, height: size))
        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) {
            rep.size = NSSize(width: size, height: size)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            drawIcon(in: NSRect(x: 0, y: 0, width: size, height: size), fullBleed: fullBleed)
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
        } else {
            let fallback = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
                drawIcon(in: rect, fullBleed: fullBleed)
                return true
            }
            imageCache[cacheKey] = fallback
            return fallback
        }

        imageCache[cacheKey] = image
        return image
    }

    public static func pngData(size: CGFloat = 1024, fullBleed: Bool = false) -> Data? {
        let px = Int(size)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        drawIcon(in: NSRect(x: 0, y: 0, width: size, height: size), fullBleed: fullBleed)
        NSGraphicsContext.restoreGraphicsState()

        return rep.representation(using: .png, properties: [:])
    }

    public static func drawIcon(in rect: NSRect, fullBleed: Bool = false) {
        let s = min(rect.width, rect.height)
        let bgPath: NSBezierPath
        let bgRect: NSRect

        if fullBleed {
            bgRect = rect
            bgPath = NSBezierPath(rect: bgRect)
        } else {
            let inset = s * 0.08
            bgRect = NSRect(
                x: rect.minX + inset,
                y: rect.minY + inset,
                width: s - inset * 2,
                height: s - inset * 2
            )
            let cornerRadius = bgRect.width * 0.225
            bgPath = NSBezierPath(roundedRect: bgRect, xRadius: cornerRadius, yRadius: cornerRadius)
        }

        // 1. Background (Deep Navy-Slate)
        if let bgGradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.11, green: 0.16, blue: 0.26, alpha: 1.0),
            NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.15, alpha: 1.0)
        ]) {
            bgGradient.draw(in: bgPath, angle: -90)
        }

        // Subtle ambient radial glow behind the centerpiece
        NSGraphicsContext.saveGraphicsState()
        bgPath.addClip()
        if let glow = NSGradient(
            starting: NSColor(calibratedRed: 0.08, green: 0.56, blue: 1.0, alpha: 0.24),
            ending: NSColor(calibratedRed: 0.08, green: 0.56, blue: 1.0, alpha: 0.0)
        ) {
            glow.draw(
                fromCenter: NSPoint(x: rect.midX, y: rect.midY),
                radius: 0,
                toCenter: NSPoint(x: rect.midX, y: rect.midY),
                radius: bgRect.width * 0.48,
                options: []
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        // Luminous cyan-blue outer border only for non-full-bleed preview
        if !fullBleed {
            bgPath.lineWidth = max(1.0, s * 0.014)
            NSColor(calibratedRed: 0.25, green: 0.62, blue: 1.0, alpha: 0.40).setStroke()
            bgPath.stroke()
        }

        // 2. Horizontal Battery / Meter Capsule Centerpiece
        let contentScale: CGFloat = fullBleed ? 0.94 : 1.0
        let bodyWidth = s * 0.56 * contentScale
        let bodyHeight = s * 0.32 * contentScale
        let nubWidth = s * 0.042 * contentScale
        let nubGap = s * 0.018 * contentScale
        let totalGroupWidth = bodyWidth + nubGap + nubWidth

        let bodyX = rect.midX - totalGroupWidth / 2.0
        let bodyY = rect.midY - bodyHeight / 2.0
        let bodyRect = NSRect(x: bodyX, y: bodyY, width: bodyWidth, height: bodyHeight)
        let bodyRadius = s * 0.068 * contentScale

        // Subtle drop shadow under capsule
        let shadowRect = NSRect(
            x: bodyX + s * 0.015 * contentScale,
            y: bodyY - s * 0.032 * contentScale,
            width: bodyWidth - s * 0.03 * contentScale,
            height: s * 0.055 * contentScale
        )
        let shadowPath = NSBezierPath(ovalIn: shadowRect)
        NSColor(calibratedWhite: 0.0, alpha: 0.45).setFill()
        shadowPath.fill()

        // Positive terminal nub on right
        let nubHeight = bodyHeight * 0.42
        let nubRect = NSRect(
            x: bodyRect.maxX + nubGap,
            y: rect.midY - nubHeight / 2.0,
            width: nubWidth,
            height: nubHeight
        )
        let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: nubWidth * 0.45, yRadius: nubWidth * 0.45)
        if let nubGradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.42, green: 0.78, blue: 1.0, alpha: 0.85),
            NSColor(calibratedRed: 0.20, green: 0.52, blue: 0.90, alpha: 0.75)
        ]) {
            nubGradient.draw(in: nubPath, angle: -90)
        }

        // Translucent dark-glass shell
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: bodyRadius, yRadius: bodyRadius)
        if let shellGradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.14, green: 0.21, blue: 0.34, alpha: 0.92),
            NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.21, alpha: 0.96)
        ]) {
            shellGradient.draw(in: bodyPath, angle: -90)
        }

        // Inner electric-blue-to-cyan fill (~72%)
        let fillInset = s * 0.026 * contentScale
        let innerRect = bodyRect.insetBy(dx: fillInset, dy: fillInset)
        let innerRadius = max(2.0, bodyRadius - fillInset * 0.75)
        let fillWidth = innerRect.width * 0.72
        let fillRect = NSRect(
            x: innerRect.minX,
            y: innerRect.minY,
            width: fillWidth,
            height: innerRect.height
        )

        NSGraphicsContext.saveGraphicsState()
        let innerClip = NSBezierPath(roundedRect: innerRect, xRadius: innerRadius, yRadius: innerRadius)
        innerClip.addClip()

        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: innerRadius * 0.85, yRadius: innerRadius * 0.85)
        if let fillGradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.118, green: 0.565, blue: 1.0, alpha: 1.0), // #1E90FF
            NSColor(calibratedRed: 0.0, green: 0.831, blue: 1.0, alpha: 1.0)    // #00D4FF
        ]) {
            fillGradient.draw(in: fillPath, angle: 0)
        }

        // Top specular highlight on fill
        let highlightRect = NSRect(
            x: fillRect.minX + s * 0.015 * contentScale,
            y: fillRect.maxY - innerRect.height * 0.26,
            width: max(0, fillRect.width - s * 0.03 * contentScale),
            height: innerRect.height * 0.14
        )
        let highlightPath = NSBezierPath(
            roundedRect: highlightRect,
            xRadius: highlightRect.height / 2.0,
            yRadius: highlightRect.height / 2.0
        )
        NSColor(calibratedWhite: 1.0, alpha: 0.38).setFill()
        highlightPath.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Crisp white-alpha stroke on capsule shell
        bodyPath.lineWidth = max(1.0, s * 0.014 * contentScale)
        NSColor(calibratedWhite: 1.0, alpha: 0.34).setStroke()
        bodyPath.stroke()

        // 3. Electric Lightning Telemetry Glyph centered over capsule
        let cx = bodyRect.midX
        let cy = bodyRect.midY
        let bw = s * 0.125 * contentScale
        let bh = s * 0.21 * contentScale

        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: cx + bw * 0.16, y: cy + bh * 0.52))
        bolt.line(to: NSPoint(x: cx - bw * 0.44, y: cy - bh * 0.04))
        bolt.line(to: NSPoint(x: cx + bw * 0.04, y: cy - bh * 0.04))
        bolt.line(to: NSPoint(x: cx - bw * 0.16, y: cy - bh * 0.52))
        bolt.line(to: NSPoint(x: cx + bw * 0.44, y: cy + bh * 0.04))
        bolt.line(to: NSPoint(x: cx - bw * 0.04, y: cy + bh * 0.04))
        bolt.close()

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedWhite: 0.0, alpha: 0.45)
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01 * contentScale)
        shadow.shadowBlurRadius = s * 0.024 * contentScale
        shadow.set()

        NSColor.white.setFill()
        bolt.fill()
        NSGraphicsContext.restoreGraphicsState()

        bolt.lineWidth = max(0.8, s * 0.008 * contentScale)
        bolt.lineJoinStyle = .round
        NSColor(calibratedWhite: 1.0, alpha: 0.92).setStroke()
        bolt.stroke()
    }
}

public struct AppIconView: View {
    public let size: CGFloat

    public init(size: CGFloat = 64) {
        self.size = size
    }

    public var body: some View {
        Image(nsImage: AppIconGenerator.makeBitmapImage(size: max(64, size * 2), fullBleed: false))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

// MARK: - Clean Standard macOS Group Card Modifier

public struct GlassCardModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var padding: CGFloat

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

extension View {
    public func glassCard(
        cornerRadius: CGFloat = 10,
        padding: CGFloat = 14
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

// MARK: - Clean Blue-Accented Toggle Row

public struct GlassToggleRow: View {
    public let icon: String
    public let title: String
    public var subtitle: String? = nil
    @Binding public var isOn: Bool

    public init(
        icon: String,
        title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
    }

    public var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 24, height: 24)

                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.blue)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.primary)

                if let sub = subtitle {
                    Text(sub)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.blue)
                .controlSize(.small)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - VisualEffectBlur

public struct VisualEffectBlur: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode

    public init(material: NSVisualEffectView.Material, blendingMode: NSVisualEffectView.BlendingMode) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

// MARK: - Standard macOS Menu Item Row

public struct NativeMenuItem: View {
    public let title: String
    public var shortcut: String? = nil
    public var keyEquivalent: KeyEquivalent? = nil
    public var checkmark: Bool = false
    public var isDisabled: Bool = false
    public let action: () -> Void

    @State private var isHovered: Bool = false

    public init(
        title: String,
        shortcut: String? = nil,
        keyEquivalent: KeyEquivalent? = nil,
        checkmark: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.shortcut = shortcut
        self.keyEquivalent = keyEquivalent
        self.checkmark = checkmark
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        let btn = Button(action: action) {
            HStack(spacing: 6) {
                if checkmark {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isHovered && !isDisabled ? .white : Color.primary)
                        .frame(width: 14)
                }

                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(
                        isDisabled
                            ? Color.secondary.opacity(0.5)
                            : (isHovered ? .white : Color.primary)
                    )

                Spacer()

                if let sc = shortcut {
                    Text(sc)
                        .font(.system(size: 11.5))
                        .foregroundStyle(isHovered && !isDisabled ? Color.white.opacity(0.85) : Color.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered && !isDisabled ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { inside in
            isHovered = inside
        }

        if let keyEquivalent {
            btn.keyboardShortcut(keyEquivalent, modifiers: .command)
        } else {
            btn
        }
    }
}
