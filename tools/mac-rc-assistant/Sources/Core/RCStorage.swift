import Darwin
import Foundation

public final class RCStorage: @unchecked Sendable {
    public static let defaultDataSubpath = "Library/Application Support/\(RCConstants.bundleID)"
    public static let fallbackDataSubpath = ".local/state/rc-assistant"
    public static let defaultLogSubpath = "Library/Logs/rc-assistant.log"

    private let overrideDataDir: String?
    private let overrideLogPath: String?
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(dataDirectory: String? = nil, logFilePath: String? = nil) {
        self.overrideDataDir = dataDirectory
        self.overrideLogPath = logFilePath
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        self.encoder = enc
        self.decoder = JSONDecoder()
    }

    public func dataDirectoryURL() -> URL {
        if let override = overrideDataDir?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            let url = URL(fileURLWithPath: NSString(string: override).expandingTildeInPath, isDirectory: true)
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        if let env = ProcessInfo.processInfo.environment["RC_ASSISTANT_STATE_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            let url = URL(fileURLWithPath: NSString(string: env).expandingTildeInPath, isDirectory: true)
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        let home = fileManager.homeDirectoryForCurrentUser
        let primary = home.appendingPathComponent(Self.defaultDataSubpath, isDirectory: true)
        do {
            try fileManager.createDirectory(at: primary, withIntermediateDirectories: true)
            return primary
        } catch {
            let fallback = home.appendingPathComponent(Self.fallbackDataSubpath, isDirectory: true)
            try? fileManager.createDirectory(at: fallback, withIntermediateDirectories: true)
            return fallback
        }
    }

    public func stateFileURL() -> URL {
        dataDirectoryURL().appendingPathComponent("state.json", isDirectory: false)
    }

    public func lockFileURL() -> URL {
        dataDirectoryURL().appendingPathComponent("state.lock", isDirectory: false)
    }

    public func logFileURL() -> URL {
        if let override = overrideLogPath?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return URL(fileURLWithPath: NSString(string: override).expandingTildeInPath, isDirectory: false)
        }
        if let env = ProcessInfo.processInfo.environment["RC_ASSISTANT_LOG_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return URL(fileURLWithPath: NSString(string: env).expandingTildeInPath, isDirectory: false)
        }
        return fileManager.homeDirectoryForCurrentUser.appendingPathComponent(Self.defaultLogSubpath, isDirectory: false)
    }

    @discardableResult
    public func withStateLock<T>(_ body: () throws -> T) rethrows -> T {
        let lockPath = lockFileURL().path
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o644)
        if fd < 0 {
            return try body()
        }
        defer { close(fd) }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }
        return try body()
    }

    public func loadStateUnlocked() -> RCState {
        let url = stateFileURL()
        guard let data = try? Data(contentsOf: url) else {
            return RCState()
        }
        do {
            guard let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                log("state.json is not a JSON object; resetting to default state")
                return RCState()
            }
            _ = jsonObject
            return try decoder.decode(RCState.self, from: data)
        } catch {
            log("Failed to decode state.json: \(error.localizedDescription)")
            return RCState()
        }
    }

    public func saveStateUnlocked(_ state: RCState) throws {
        let url = stateFileURL()
        let dir = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        var data = try encoder.encode(state)
        data.append(0x0A)

        let tmpURL = dir.appendingPathComponent(".state.\(UUID().uuidString).json", isDirectory: false)
        do {
            try data.write(to: tmpURL, options: [])
            if let handle = try? FileHandle(forWritingTo: tmpURL) {
                try? handle.synchronize()
                try? handle.close()
            }
            let result = rename(tmpURL.path, url.path)
            if result != 0 {
                let code = errno
                throw NSError(
                    domain: NSPOSIXErrorDomain,
                    code: Int(code),
                    userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(code))]
                )
            }
        } catch {
            try? fileManager.removeItem(at: tmpURL)
            throw error
        }
    }

    public func loadState() -> RCState {
        withStateLock { loadStateUnlocked() }
    }

    public func saveState(_ state: RCState) throws {
        try withStateLock { try saveStateUnlocked(state) }
    }

    public func mutateState<T>(_ body: (inout RCState) -> T) -> T {
        withStateLock {
            var state = loadStateUnlocked()
            let output = body(&state)
            do {
                try saveStateUnlocked(state)
            } catch {
                log("Failed to save state.json: \(error.localizedDescription)")
            }
            return output
        }
    }

    public func log(_ message: String) {
        let url = logFileURL()
        let dir = url.deletingLastPathComponent()
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let stamp = formatter.string(from: Date())
        let cleaned = message
            .replacingOccurrences(of: "\r\n", with: " | ")
            .replacingOccurrences(of: "\n", with: " | ")
        let line = "[\(stamp)] \(cleaned)\n"
        guard let data = line.data(using: .utf8) else { return }
        if fileManager.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            }
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
