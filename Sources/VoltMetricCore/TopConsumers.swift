import Foundation
import Darwin

/// Filtering mode for top energy/CPU consumers.
public enum TopConsumersMode: String, CaseIterable, Identifiable, Sendable {
    case appsOnly
    case allProcesses

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .appsOnly:
            return "Только приложения"
        case .allProcesses:
            return "Приложения и системные"
        }
    }
}

/// Number of items shown in the Top Consumers section.
public enum TopConsumersLimit: Int, CaseIterable, Identifiable, Sendable {
    case three = 3
    case five = 5
    case eight = 8
    case ten = 10

    public var id: Int { rawValue }

    public var title: String {
        "Топ \(rawValue)"
    }
}

/// A single app or process entry in the Top Consumers list.
public struct PowerConsumer: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let cpuPercent: Double
    public let estimatedWatts: Double?
    public let bundlePath: String?
    public let processCount: Int
    public let isApp: Bool

    public init(
        id: String,
        name: String,
        cpuPercent: Double,
        estimatedWatts: Double?,
        bundlePath: String?,
        processCount: Int,
        isApp: Bool
    ) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.estimatedWatts = estimatedWatts
        self.bundlePath = bundlePath
        self.processCount = processCount
        self.isApp = isApp
    }
}

/// Pure parser for `ps -Aceo pid=,pcpu=,comm=` output.
public enum TopConsumersParser {
    public static func extractAppBundlePath(from executablePath: String) -> (bundlePath: String, appName: String)? {
        if let range = executablePath.range(of: ".app/") {
            let bundlePath = String(executablePath[..<range.upperBound].dropLast())
            let appName = URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
            return (bundlePath, appName)
        }
        if executablePath.hasSuffix(".app") {
            let appName = URL(fileURLWithPath: executablePath).deletingPathExtension().lastPathComponent
            return (executablePath, appName)
        }
        return nil
    }

    public static func parsePSOutput(
        _ output: String,
        pathResolver: (Int32) -> String?,
        mode: TopConsumersMode,
        groupHelpers: Bool,
        limit: Int,
        systemLoadWatts: Double?,
        excludePID: Int32? = nil
    ) -> [PowerConsumer] {
        struct RawEntry {
            let pid: Int32
            let cpu: Double
            let comm: String
            let bundlePath: String?
            let appName: String?
        }

        var entries: [RawEntry] = []
        var totalCPU: Double = 0

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            // Split into: pid, pcpu, and the remainder (comm, which may contain spaces).
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 3,
                  let pid = Int32(parts[0]) else {
                continue
            }

            let cpuString = String(parts[1]).replacingOccurrences(of: ",", with: ".")
            guard let cpu = Double(cpuString) else { continue }

            let comm = String(parts[2]).trimmingCharacters(in: .whitespaces)
            if pid == excludePID || comm == "ps" || cpu < 0.05 {
                continue
            }

            totalCPU += cpu

            let resolvedPath = pathResolver(pid)
            let appInfo = resolvedPath.flatMap { extractAppBundlePath(from: $0) }

            if mode == .appsOnly && appInfo == nil {
                continue
            }

            entries.append(
                RawEntry(
                    pid: pid,
                    cpu: cpu,
                    comm: comm,
                    bundlePath: appInfo?.bundlePath,
                    appName: appInfo?.appName
                )
            )
        }

        struct Bucket {
            let id: String
            let name: String
            var cpu: Double
            let bundlePath: String?
            var count: Int
            let isApp: Bool
        }

        var buckets: [String: Bucket] = [:]

        for entry in entries {
            let key: String
            let displayName: String
            let bundlePath: String?
            let isApp = (entry.bundlePath != nil)

            if groupHelpers, let bPath = entry.bundlePath, let appName = entry.appName {
                key = "app:\(bPath)"
                displayName = appName
                bundlePath = bPath
            } else {
                key = "proc:\(entry.bundlePath ?? ""):\(entry.comm)"
                displayName = entry.comm
                bundlePath = entry.bundlePath
            }

            if var existing = buckets[key] {
                existing.cpu += entry.cpu
                existing.count += 1
                buckets[key] = existing
            } else {
                buckets[key] = Bucket(
                    id: key,
                    name: displayName,
                    cpu: entry.cpu,
                    bundlePath: bundlePath,
                    count: 1,
                    isApp: isApp
                )
            }
        }

        let cpuDenominator = max(25.0, totalCPU)
        let sorted = buckets.values.sorted { $0.cpu > $1.cpu }.prefix(max(1, limit))

        return sorted.map { bucket in
            let estimatedWatts: Double?
            if let load = systemLoadWatts, load > 0.1 {
                let rawEst = min(load, load * 0.8 * (bucket.cpu / cpuDenominator))
                estimatedWatts = rawEst >= 0.05 ? rawEst : nil
            } else {
                estimatedWatts = nil
            }

            return PowerConsumer(
                id: bucket.id,
                name: bucket.name,
                cpuPercent: bucket.cpu,
                estimatedWatts: estimatedWatts,
                bundlePath: bucket.bundlePath,
                processCount: bucket.count,
                isApp: bucket.isApp
            )
        }
    }
}

/// Non-blocking reader that samples top CPU/energy consumers via `/bin/ps` + `proc_pidpath`.
public final class TopConsumersReader: Sendable {
    private final class ProcessBox: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var isCancelled = false

        func setProcess(_ newProcess: Process) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if isCancelled {
                return false
            }
            process = newProcess
            return true
        }

        func cancel() {
            lock.lock()
            isCancelled = true
            let current = process
            lock.unlock()
            if let current, current.isRunning {
                current.terminate()
            }
        }
    }

    public init() {}

    public func readTopConsumers(
        mode: TopConsumersMode,
        groupHelpers: Bool,
        limit: Int,
        systemLoadWatts: Double?
    ) async -> [PowerConsumer] {
        let box = ProcessBox()
        let selfPID = ProcessInfo.processInfo.processIdentifier

        return await withTaskCancellationHandler {
            await Task.detached(priority: .utility) {
                if Task.isCancelled { return [] }

                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/ps")
                process.arguments = ["-Aceo", "pid=,pcpu=,comm="]
                process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice

                guard box.setProcess(process) else {
                    return []
                }

                do {
                    try process.run()
                } catch {
                    return []
                }

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                if Task.isCancelled {
                    return []
                }

                guard let output = String(data: data, encoding: .utf8) else {
                    return []
                }

                return TopConsumersParser.parsePSOutput(
                    output,
                    pathResolver: { pid in Self.executablePath(for: pid) },
                    mode: mode,
                    groupHelpers: groupHelpers,
                    limit: limit,
                    systemLoadWatts: systemLoadWatts,
                    excludePID: selfPID
                )
            }.value
        } onCancel: {
            box.cancel()
        }
    }

    private static func executablePath(for pid: Int32) -> String? {
        let bufferSize = Int(MAXPATHLEN) * 4 // 4096 bytes (PROC_PIDPATHINFO_MAXSIZE)
        var buffer = [CChar](repeating: 0, count: bufferSize)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        let bytes = buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
