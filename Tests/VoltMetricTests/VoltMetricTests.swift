import Foundation
import Testing
@testable import VoltMetricCore

@Suite("VoltMetricCore Tests")
struct VoltMetricTests {
    @Test("Parses Apple Silicon discharging telemetry with two's-complement UInt64 values")
    func parseDischargingSnapshot() throws {
        // -684 mA as UInt64 = 18446744073709550932
        // -8988 mW as UInt64 = 18446744073709542628
        let rawProperties: [String: Any] = [
            "CurrentCapacity": 55,
            "MaxCapacity": 100,
            "IsCharging": false,
            "ExternalConnected": false,
            "FullyCharged": false,
            "Voltage": 11587,
            "InstantAmperage": NSNumber(value: UInt64(18446744073709550932)),
            "Amperage": NSNumber(value: UInt64(18446744073709550840)),
            "AvgTimeToEmpty": 395,
            "AvgTimeToFull": 65535,
            "CycleCount": 22,
            "DesignCycleCount9C": 1000,
            "BatteryData": [
                "AppleRawMaxCapacity": 6077,
                "AppleRawCurrentCapacity": 3171,
                "DesignCapacity": 6249,
                "NominalChargeCapacity": 6234
            ] as [String: Any],
            "PowerTelemetryData": [
                "BatteryPower": NSNumber(value: UInt64(18446744073709542628)),
                "SystemLoad": 8988,
                "SystemPowerIn": 0
            ] as [String: Any]
        ]

        let snapshot = try #require(BatteryParser.parse(properties: rawProperties, now: Date(timeIntervalSince1970: 1000)))
        #expect(snapshot.percentage == 55)
        #expect(snapshot.powerState == .discharging)
        #expect(snapshot.instantAmperageMA == -684)
        #expect(snapshot.averageAmperageMA == -776)
        #expect(abs(snapshot.batteryPowerWatts - (-8.988)) < 0.001)
        #expect(abs((snapshot.systemLoadWatts ?? 0) - 8.988) < 0.001)
        #expect(snapshot.adapterInputWatts == nil)
        #expect(snapshot.timeToEmptyMinutes == 395)
        #expect(snapshot.timeToFullMinutes == nil)
        #expect(snapshot.currentCapacityMAh == 3171)
        #expect(snapshot.maxCapacityMAh == 6077)
        #expect(snapshot.designCapacityMAh == 6249)
        #expect(snapshot.cycleCount == 22)
        #expect(snapshot.designCycleCount == 1000)
        #expect(abs((snapshot.healthPercent ?? 0) - (6077.0 / 6249.0 * 100.0)) < 0.01)
    }

    @Test("Parses charging snapshot with adapter details and time to full")
    func parseChargingSnapshot() throws {
        let rawProperties: [String: Any] = [
            "CurrentCapacity": 62,
            "MaxCapacity": 100,
            "IsCharging": true,
            "ExternalConnected": true,
            "FullyCharged": false,
            "Voltage": 12450,
            "InstantAmperage": 2400,
            "AvgTimeToEmpty": 65535,
            "AvgTimeToFull": 48,
            "CycleCount": 22,
            "AppleRawCurrentCapacity": 3800,
            "AppleRawMaxCapacity": 6077,
            "DesignCapacity": 6249,
            "AdapterDetails": [
                "Watts": 70,
                "AdapterVoltage": 20000,
                "Current": 3500,
                "Description": "USB-C Power Adapter"
            ] as [String: Any],
            "PowerTelemetryData": [
                "BatteryPower": 29880,
                "SystemLoad": 11500,
                "SystemPowerIn": 44200
            ] as [String: Any]
        ]

        let snapshot = try #require(BatteryParser.parse(properties: rawProperties))
        #expect(snapshot.powerState == .charging)
        #expect(abs(snapshot.batteryPowerWatts - 29.88) < 0.001)
        #expect(abs((snapshot.adapterInputWatts ?? 0) - 44.2) < 0.001)
        #expect(snapshot.timeToFullMinutes == 48)
        #expect(snapshot.timeToEmptyMinutes == nil)
        #expect(snapshot.activeTimeRemainingMinutes == 48)
        #expect(snapshot.adapter?.watts == 70)
        #expect(snapshot.adapter?.name == "USB-C Power Adapter")
    }

    @Test("Distinguishes charged and plugged-in-not-charging states")
    func parsePluggedInStates() throws {
        let base: [String: Any] = [
            "CurrentCapacity": 80,
            "MaxCapacity": 100,
            "IsCharging": false,
            "ExternalConnected": true,
            "FullyCharged": false,
            "Voltage": 12000,
            "InstantAmperage": 0
        ]
        let paused = try #require(BatteryParser.parse(properties: base))
        #expect(paused.powerState == .pluggedInNotCharging)

        var fullProps = base
        fullProps["CurrentCapacity"] = 100
        fullProps["FullyCharged"] = true
        let full = try #require(BatteryParser.parse(properties: fullProps))
        #expect(full.powerState == .charged)
    }

    @Test("PowerHistory computes rolling averages and min/max")
    func powerHistoryCalculations() {
        let history = PowerHistory(maxSamples: 5)
        let baseTime = Date(timeIntervalSince1970: 10_000)

        for (offset, watts) in [(-8.0), (-10.0), (-12.0)].enumerated() {
            let snap = BatterySnapshot(
                timestamp: baseTime.addingTimeInterval(Double(offset * 10)),
                percentage: 55,
                isCharging: false,
                externalConnected: false,
                fullyCharged: false,
                voltageMV: 11500,
                instantAmperageMA: -800,
                averageAmperageMA: -800,
                batteryPowerWatts: watts,
                systemLoadWatts: abs(watts),
                adapterInputWatts: nil,
                timeToEmptyMinutes: 300,
                timeToFullMinutes: nil,
                currentCapacityMAh: 3100,
                maxCapacityMAh: 6000,
                designCapacityMAh: 6200,
                nominalCapacityMAh: nil,
                cycleCount: 22,
                designCycleCount: 1000,
                temperatureCelsius: nil,
                adapter: nil,
                deviceName: nil,
                serial: nil
            )
            history.append(snap)
        }

        let avg = history.averageBatteryPower(within: 300, now: baseTime.addingTimeInterval(30))
        let minMax = history.minMaxBatteryPower(within: 300, now: baseTime.addingTimeInterval(30))
        #expect(abs((avg ?? 0) - (-10.0)) < 0.001)
        #expect(minMax?.min == -12.0)
        #expect(minMax?.max == -8.0)
    }

    @Test("Formatting produces clean Russian strings")
    func formattingOutputs() {
        #expect(BatteryFormatting.formatWatts(-8.988, signed: true, compact: false) == "\u{2212}9.0 Вт")
        #expect(BatteryFormatting.formatWatts(24.5, signed: true, compact: true) == "+24.5W")
        #expect(BatteryFormatting.formatDuration(minutes: 395, compact: false) == "6 ч 35 мин")
        #expect(BatteryFormatting.formatDuration(minutes: 395, compact: true) == "6:35")
        #expect(BatteryFormatting.formatIntWithSpaces(6077) == "6 077")
        #expect(BatteryFormatting.formatIntWithSpaces(-684) == "\u{2212}684")
    }

    @Test("Live BatteryReader runs safely on any Mac")
    func liveBatteryReaderSmokeTest() {
        if let snapshot = BatteryReader().readSnapshot() {
            #expect((0...100).contains(snapshot.percentage))
            #expect(snapshot.voltageMV > 0)
            #expect(snapshot.maxCapacityMAh > 0)
        }
    }

    @Test("PowerFlowModel computes all 4 power topologies accurately")
    func powerFlowTopologies() {
        func makeSnap(
            external: Bool,
            charging: Bool,
            fullyCharged: Bool,
            batteryWatts: Double,
            systemLoad: Double?,
            adapterIn: Double?,
            adapterRated: Int? = 70
        ) -> BatterySnapshot {
            BatterySnapshot(
                timestamp: Date(),
                percentage: 60,
                isCharging: charging,
                externalConnected: external,
                fullyCharged: fullyCharged,
                voltageMV: 12000,
                instantAmperageMA: 0,
                averageAmperageMA: 0,
                batteryPowerWatts: batteryWatts,
                systemLoadWatts: systemLoad,
                adapterInputWatts: adapterIn,
                timeToEmptyMinutes: nil,
                timeToFullMinutes: nil,
                currentCapacityMAh: 3500,
                maxCapacityMAh: 6000,
                designCapacityMAh: 6200,
                nominalCapacityMAh: nil,
                cycleCount: 20,
                designCycleCount: 1000,
                temperatureCelsius: nil,
                adapter: external ? AdapterInfo(watts: adapterRated, voltageMV: nil, currentMA: nil, name: nil) : nil,
                deviceName: nil,
                serial: nil
            )
        }

        // 1. Discharging on battery
        let discharging = PowerFlowModel(snapshot: makeSnap(
            external: false, charging: false, fullyCharged: false,
            batteryWatts: -9.5, systemLoad: 9.5, adapterIn: nil
        ))
        #expect(discharging.topology == .batteryToMac(watts: 9.5))

        // 2. Charging: adapter powers both Mac and battery
        let chargingSplit = PowerFlowModel(snapshot: makeSnap(
            external: true, charging: true, fullyCharged: false,
            batteryWatts: 28.0, systemLoad: 12.0, adapterIn: 42.0, adapterRated: 70
        ))
        #expect(chargingSplit.topology == .adapterToMacAndBattery(
            adapterInWatts: 42.0,
            adapterRatedWatts: 70,
            toMacWatts: 12.0,
            toBatteryWatts: 28.0
        ))

        // 3. Plugged in idle (battery not charging/discharging)
        let pluggedIdle = PowerFlowModel(snapshot: makeSnap(
            external: true, charging: false, fullyCharged: true,
            batteryWatts: 0.0, systemLoad: 10.5, adapterIn: 11.0, adapterRated: 70
        ))
        #expect(pluggedIdle.topology == .adapterToMacOnly(
            adapterInWatts: 11.0,
            adapterRatedWatts: 70,
            toMacWatts: 10.5
        ))

        // 4. Heavy load: both adapter and battery power the Mac
        let heavyLoad = PowerFlowModel(snapshot: makeSnap(
            external: true, charging: false, fullyCharged: false,
            batteryWatts: -8.0, systemLoad: 38.0, adapterIn: 30.0, adapterRated: 30
        ))
        #expect(heavyLoad.topology == .adapterAndBatteryToMac(
            adapterInWatts: 30.0,
            adapterRatedWatts: 30,
            fromBatteryWatts: 8.0,
            toMacWatts: 38.0
        ))
    }

    @Test("TopConsumersParser extracts .app bundles, groups helpers, and filters modes")
    func topConsumersParsing() {
        let extracted = TopConsumersParser.extractAppBundlePath(
            from: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        )
        #expect(extracted?.bundlePath == "/Applications/Google Chrome.app")
        #expect(extracted?.appName == "Google Chrome")

        let psOutput = """
          408 42.0 WindowServer
        69004 10.0 Google Chrome
        69009 20.0 Google Chrome Helper (Renderer)
        36699 15.0 Antigravity Helper
          518  5.0 coreaudiod
        99999  3.0 ps
        """

        let pathMap: [Int32: String] = [
            408: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer",
            69004: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            69009: "/Applications/Google Chrome.app/Contents/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)",
            36699: "/Applications/Antigravity.app/Contents/MacOS/Antigravity Helper",
            518: "/usr/sbin/coreaudiod"
        ]

        // Apps only + grouped helpers
        let appsGrouped = TopConsumersParser.parsePSOutput(
            psOutput,
            pathResolver: { pathMap[$0] },
            mode: .appsOnly,
            groupHelpers: true,
            limit: 5,
            systemLoadWatts: 12.0
        )
        #expect(appsGrouped.count == 2)
        #expect(appsGrouped[0].name == "Google Chrome")
        #expect(abs(appsGrouped[0].cpuPercent - 30.0) < 0.01)
        #expect(appsGrouped[0].processCount == 2)
        #expect(appsGrouped[0].estimatedWatts != nil)
        #expect(appsGrouped[1].name == "Antigravity")

        // All processes + ungrouped, limit 3
        let allUngrouped = TopConsumersParser.parsePSOutput(
            psOutput,
            pathResolver: { pathMap[$0] },
            mode: .allProcesses,
            groupHelpers: false,
            limit: 3,
            systemLoadWatts: 12.0
        )
        #expect(allUngrouped.count == 3)
        #expect(allUngrouped[0].name == "WindowServer")
        #expect(allUngrouped[1].name == "Google Chrome Helper (Renderer)")
        #expect(allUngrouped[2].name == "Antigravity Helper")
    }

    @Test("Live TopConsumersReader runs without errors")
    func liveTopConsumersSmokeTest() async {
        let reader = TopConsumersReader()
        let items = await reader.readTopConsumers(
            mode: .allProcesses,
            groupHelpers: true,
            limit: 5,
            systemLoadWatts: 10.0
        )
        #expect(items.count <= 5)
    }

    @Test("BatteryParser handles temperature formats, invalid times, fallback power, and non-100 capacity")
    func batteryParserEdgeCases() throws {
        #expect(BatteryParser.parse(properties: [:]) == nil)

        let props: [String: Any] = [
            "CurrentCapacity": 45,
            "MaxCapacity": 50,
            "IsCharging": false,
            "ExternalConnected": false,
            "FullyCharged": false,
            "Voltage": 12000,
            "InstantAmperage": -1500,
            "AvgTimeToEmpty": 0,
            "AvgTimeToFull": 65535,
            "Temperature": 29815 // centi-Kelvin -> 25.0 °C
        ]
        let snap1 = try #require(BatteryParser.parse(properties: props))
        #expect(snap1.percentage == 90)
        #expect(snap1.timeToEmptyMinutes == nil)
        #expect(snap1.timeToFullMinutes == nil)
        #expect(abs(snap1.batteryPowerWatts - (-18.0)) < 0.001)
        #expect(abs((snap1.temperatureCelsius ?? 0) - 25.0) < 0.01)

        var props2 = props
        props2["Temperature"] = 3120 // centi-Celsius -> 31.2 °C
        let snap2 = try #require(BatteryParser.parse(properties: props2))
        #expect(abs((snap2.temperatureCelsius ?? 0) - 31.2) < 0.01)

        var props3 = props
        props3["Temperature"] = 0
        let snap3 = try #require(BatteryParser.parse(properties: props3))
        #expect(snap3.temperatureCelsius == nil)
    }

    @Test("PowerHistory enforces maxSamples, time window filtering, and system load averages")
    func powerHistoryEvictionAndWindows() {
        let history = PowerHistory(maxSamples: 3)
        let baseTime = Date(timeIntervalSince1970: 20_000)

        func makeSnap(offset: TimeInterval, batteryWatts: Double, systemLoad: Double?) -> BatterySnapshot {
            BatterySnapshot(
                timestamp: baseTime.addingTimeInterval(offset),
                percentage: 50,
                isCharging: false,
                externalConnected: false,
                fullyCharged: false,
                voltageMV: 12000,
                instantAmperageMA: -500,
                averageAmperageMA: -500,
                batteryPowerWatts: batteryWatts,
                systemLoadWatts: systemLoad,
                adapterInputWatts: nil,
                timeToEmptyMinutes: nil,
                timeToFullMinutes: nil,
                currentCapacityMAh: 3000,
                maxCapacityMAh: 6000,
                designCapacityMAh: 6000,
                nominalCapacityMAh: nil,
                cycleCount: 10,
                designCycleCount: nil,
                temperatureCelsius: nil,
                adapter: nil,
                deviceName: nil,
                serial: nil
            )
        }

        history.append(makeSnap(offset: 0, batteryWatts: -5, systemLoad: 5))
        history.append(makeSnap(offset: 10, batteryWatts: -10, systemLoad: 10))
        history.append(makeSnap(offset: 20, batteryWatts: -15, systemLoad: nil))
        history.append(makeSnap(offset: 30, batteryWatts: -20, systemLoad: 20))

        #expect(history.samples.count == 3)
        #expect(history.samples.first?.batteryPowerWatts == -10)

        let recent = history.samples(within: 15, now: baseTime.addingTimeInterval(30))
        #expect(recent.count == 2)

        let avgLoad = history.averageSystemLoad(within: 60, now: baseTime.addingTimeInterval(30))
        #expect(abs((avgLoad ?? 0) - 15.0) < 0.001)
    }

    @Test("TopConsumersParser handles comma decimals, excludePID, nil systemLoad, and ungrouped key uniqueness")
    func topConsumersEdgeCases() {
        let psOutput = """
        100 12,5 MyApp
        101  0.04 LowCPU
        200 10.0 Helper
        201 15.0 Helper
        """

        let pathMap: [Int32: String] = [
            100: "/Applications/MyApp.app/Contents/MacOS/MyApp",
            101: "/Applications/Low.app/Contents/MacOS/Low",
            200: "/Applications/AppA.app/Contents/MacOS/Helper",
            201: "/Applications/AppB.app/Contents/MacOS/Helper"
        ]

        let items = TopConsumersParser.parsePSOutput(
            psOutput,
            pathResolver: { pathMap[$0] },
            mode: .allProcesses,
            groupHelpers: false,
            limit: 10,
            systemLoadWatts: nil,
            excludePID: 100
        )

        #expect(items.count == 2)
        #expect(items.allSatisfy { $0.estimatedWatts == nil })
        #expect(items[0].cpuPercent == 15.0)
        #expect(items[1].cpuPercent == 10.0)
        #expect(items[0].id != items[1].id)

        let commaTest = TopConsumersParser.parsePSOutput(
            psOutput,
            pathResolver: { pathMap[$0] },
            mode: .appsOnly,
            groupHelpers: true,
            limit: 10,
            systemLoadWatts: 10.0
        )
        #expect(commaTest.contains { $0.name == "MyApp" && abs($0.cpuPercent - 12.5) < 0.01 })
    }

    @Test("AppSettings persists preferences to UserDefaults")
    @MainActor
    func appSettingsPersistence() {
        let suiteName = "com.voltmetric.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.iconStyle == .capsule)
        #expect(settings.updateInterval == .five)

        settings.iconStyle = .ring
        settings.colorMode = .monochrome
        settings.updateInterval = .ten
        settings.showPowerNextToIcon = true

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.iconStyle == .ring)
        #expect(reloaded.colorMode == .monochrome)
        #expect(reloaded.updateInterval == .ten)
        #expect(reloaded.showPowerNextToIcon == true)
    }
}
