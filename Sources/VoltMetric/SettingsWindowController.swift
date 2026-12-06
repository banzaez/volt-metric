import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let store: TelemetryStore

    init(store: TelemetryStore) {
        self.store = store
        super.init()
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.applicationIconImage = Bundle.main.image(forResource: NSImage.Name("AppIcon"))
            ?? AppIconGenerator.makeBitmapImage(size: 512, fullBleed: false)
        NSApp.dockTile.display()

        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }

        let rootView = SettingsView(store: store)
        let hostingController = NSHostingController(rootView: rootView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "VoltMetric — Настройки"
        window.minSize = NSSize(width: 680, height: 520)
        window.contentViewController = hostingController
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        self.window = window
    }

    func windowWillClose(_ notification: Notification) {
        if let closedWin = notification.object as? NSWindow, closedWin == window {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
