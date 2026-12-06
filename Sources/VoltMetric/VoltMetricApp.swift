import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.applicationIconImage = Bundle.main.image(forResource: NSImage.Name("AppIcon"))
            ?? AppIconGenerator.makeBitmapImage(size: 512, fullBleed: false)
        setupMainMenu()
        menuBarController = MenuBarController()
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBarController?.shutdown()
    }

    @objc private func openSettingsMenuAction(_ sender: Any?) {
        menuBarController?.openSettings()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(
            title: "Настройки…",
            action: #selector(openSettingsMenuAction(_:)),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Завершить VoltMetric",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (standard clipboard shortcuts for any future/system fields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Правка")
        editMenu.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Копировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Выбрать всё", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Окно")
        windowMenu.addItem(
            withTitle: "Закрыть окно",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        windowMenu.addItem(
            withTitle: "Свернуть",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

@main
struct VoltMetricMain {
    @MainActor
    static func main() {
        if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--render-icon" {
            renderIconAndExit(to: CommandLine.arguments[2], fullBleed: true)
        }
        if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--render-preview-icon" {
            renderIconAndExit(to: CommandLine.arguments[2], fullBleed: false)
        }

        if let bundleID = Bundle.main.bundleIdentifier {
            let currentPID = NSRunningApplication.current.processIdentifier
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != currentPID }
            if let existing = others.first {
                existing.activate()
                exit(0)
            }
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    @MainActor
    private static func renderIconAndExit(to outputPath: String, fullBleed: Bool) -> Never {
        guard let data = AppIconGenerator.pngData(size: 1024, fullBleed: fullBleed) else {
            fputs("Failed to render app icon\n", stderr)
            exit(1)
        }
        do {
            try data.write(to: URL(fileURLWithPath: outputPath))
            exit(0)
        } catch {
            fputs("Failed to write icon: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
