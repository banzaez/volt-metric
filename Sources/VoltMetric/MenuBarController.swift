import AppKit
import SwiftUI
import VoltMetricCore

@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let store = TelemetryStore()
    private lazy var settingsWindowController = SettingsWindowController(store: store)
    private var appearanceObservation: NSKeyValueObservation?

    override init() {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusBarButtonClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.updateStatusItemAppearance()
                }
            }
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let popoverView = MainPopoverView(
            store: store,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        let hostingController = NSHostingController(rootView: popoverView)
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController

        store.onStatusBarNeedsUpdate = { [weak self] in
            self?.updateStatusItemAppearance()
        }

        updateStatusItemAppearance()
    }

    func shutdown() {
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        store.shutdown()
    }

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            if popover.isShown {
                popover.performClose(sender)
            }
            showContextMenu(for: sender)
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverWillShow(_ notification: Notification) {
        store.setPopoverVisible(true)
    }

    func popoverDidClose(_ notification: Notification) {
        store.setPopoverVisible(false)
    }

    func openSettings() {
        if popover.isShown {
            popover.performClose(nil)
        }
        settingsWindowController.show()
    }

    @objc private func refreshNowMenuAction(_ sender: Any?) {
        store.refreshNow()
    }

    @objc private func openSettingsMenuAction(_ sender: Any?) {
        openSettings()
    }

    @objc private func quitMenuAction(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    private func showContextMenu(for button: NSStatusBarButton) {
        let menu = NSMenu()

        let refreshItem = NSMenuItem(
            title: "Обновить сейчас",
            action: #selector(refreshNowMenuAction(_:)),
            keyEquivalent: "r"
        )
        refreshItem.target = self
        menu.addItem(refreshItem)

        let settingsItem = NSMenuItem(
            title: "Настройки…",
            action: #selector(openSettingsMenuAction(_:)),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Завершить VoltMetric",
            action: #selector(quitMenuAction(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem.button else { return }

        let image = BatteryIconRenderer.renderIcon(
            snapshot: store.snapshot,
            style: store.settings.iconStyle,
            colorMode: store.settings.colorMode,
            showChargingGlyph: store.settings.showChargingGlyph,
            appearance: button.effectiveAppearance
        )
        button.image = image
        button.imagePosition = image == nil ? .noImage : .imageLeading
        button.attributedTitle = BatteryIconRenderer.statusBarAttributedTitle(
            snapshot: store.snapshot,
            settings: store.settings
        )
        button.toolTip = buildTooltip(for: store.snapshot)
    }

    private func buildTooltip(for snapshot: BatterySnapshot?) -> String {
        guard let snapshot else {
            return "VoltMetric — нет данных о батарее"
        }
        let state = BatteryFormatting.formatStateTitle(snapshot.powerState)
        let watts = BatteryFormatting.formatWatts(snapshot.batteryPowerWatts, signed: true)
        return "VoltMetric: \(snapshot.percentage)% · \(state) · \(watts)"
    }
}
