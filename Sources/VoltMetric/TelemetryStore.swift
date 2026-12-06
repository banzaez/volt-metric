import AppKit
import Combine
import VoltMetricCore

@MainActor
final class TelemetryStore: ObservableObject {
    let settings = AppSettings()

    @Published private(set) var snapshot: BatterySnapshot?
    @Published private(set) var topConsumers: [PowerConsumer] = []
    @Published private(set) var isLoadingConsumers: Bool = false
    @Published private(set) var recentSamples: [PowerSample] = []
    @Published private(set) var average5mWatts: Double?

    var onStatusBarNeedsUpdate: (() -> Void)?

    private let reader = BatteryReader()
    private let consumersReader = TopConsumersReader()
    private let history = PowerHistory(maxSamples: 360)

    private var watcher: PowerSourceWatcher?
    private var timer: Timer?
    private var consumersTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var iconCache: [String: NSImage] = [:]
    private var isPopoverVisible = false

    init() {
        watcher = PowerSourceWatcher { [weak self] in
            self?.refreshTelemetry()
        }

        bindSettings()
        observeWorkspaceSleepWake()

        refreshTelemetry()
        rescheduleTimer()
    }

    func shutdown() {
        timer?.invalidate()
        timer = nil
        consumersTask?.cancel()
        consumersTask = nil
        watcher?.stop()
        watcher = nil
        cancellables.removeAll()
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    func refreshNow() {
        refreshTelemetry()
        if settings.showTopConsumersInMenu {
            refreshTopConsumers()
        }
    }

    func setPopoverVisible(_ visible: Bool) {
        guard visible != isPopoverVisible else { return }
        isPopoverVisible = visible
        if visible {
            refreshNow()
        } else {
            consumersTask?.cancel()
            consumersTask = nil
            isLoadingConsumers = false
        }
    }

    func consumerIcon(for consumer: PowerConsumer) -> NSImage? {
        guard let bundlePath = consumer.bundlePath else {
            return nil
        }
        if let cached = iconCache[bundlePath] {
            return cached
        }
        if iconCache.count >= 64 {
            iconCache.removeAll()
        }
        let icon = NSWorkspace.shared.icon(forFile: bundlePath)
        icon.size = NSSize(width: 17, height: 17)
        iconCache[bundlePath] = icon
        return icon
    }

    private func bindSettings() {
        settings.$updateInterval
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.objectWillChange.send()
                self.rescheduleTimer()
            }
            .store(in: &cancellables)

        Publishers.CombineLatest4(
            settings.$iconStyle,
            settings.$colorMode,
            settings.$showPercentageNextToIcon,
            settings.$showPowerNextToIcon
        )
        .combineLatest(settings.$showTimeNextToIcon, settings.$showChargingGlyph)
        .dropFirst()
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            guard let self else { return }
            self.objectWillChange.send()
            self.onStatusBarNeedsUpdate?()
        }
        .store(in: &cancellables)

        Publishers.CombineLatest4(
            settings.$showTopConsumersInMenu,
            settings.$topConsumersLimit,
            settings.$topConsumersMode,
            settings.$groupAppHelpers
        )
        .combineLatest(settings.$showEstimatedWattsForConsumers)
        .dropFirst()
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            guard let self else { return }
            self.objectWillChange.send()
            if !self.settings.showTopConsumersInMenu {
                self.consumersTask?.cancel()
                self.consumersTask = nil
                self.topConsumers = []
                self.isLoadingConsumers = false
            } else if self.isPopoverVisible {
                self.refreshTopConsumers()
            }
        }
        .store(in: &cancellables)

        Publishers.CombineLatest4(
            settings.$showPowerFlowInMenu,
            settings.$showPowerDetailsInMenu,
            settings.$showPowerChartInMenu,
            settings.$showBatteryHealthInMenu
        )
        .dropFirst()
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        .store(in: &cancellables)
    }

    private func observeWorkspaceSleepWake() {
        let center = NSWorkspace.shared.notificationCenter
        let sleepObserver = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.timer?.invalidate()
                self.timer = nil
                self.consumersTask?.cancel()
                self.consumersTask = nil
            }
        }

        let wakeObserver = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.rescheduleTimer()
                self.refreshTelemetry()
                if self.isPopoverVisible && self.settings.showTopConsumersInMenu {
                    self.refreshTopConsumers()
                }
            }
        }

        workspaceObservers = [sleepObserver, wakeObserver]
    }

    private func rescheduleTimer() {
        timer?.invalidate()
        let interval = settings.updateInterval.timeInterval
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshTelemetry()
                if self.isPopoverVisible && self.settings.showTopConsumersInMenu {
                    self.refreshTopConsumers()
                }
            }
        }
        newTimer.tolerance = min(1.0, interval * 0.2)
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func refreshTelemetry() {
        if let snap = reader.readSnapshot() {
            snapshot = snap
            history.append(snap)
            recentSamples = history.samples(within: 600, now: snap.timestamp)
            average5mWatts = history.averageBatteryPower(within: 300, now: snap.timestamp)
        }
        onStatusBarNeedsUpdate?()
    }

    private func refreshTopConsumers() {
        consumersTask?.cancel()
        let mode = settings.topConsumersMode
        let groupHelpers = settings.groupAppHelpers
        let limit = settings.topConsumersLimit.rawValue
        let systemLoad = snapshot?.systemLoadWatts
            ?? snapshot.map { abs($0.batteryPowerWatts) }

        if topConsumers.isEmpty {
            isLoadingConsumers = true
        }

        consumersTask = Task { [weak self] in
            guard let self else { return }
            let result = await self.consumersReader.readTopConsumers(
                mode: mode,
                groupHelpers: groupHelpers,
                limit: limit,
                systemLoadWatts: systemLoad
            )
            if !Task.isCancelled {
                self.topConsumers = result
                self.isLoadingConsumers = false
            }
        }
    }
}
