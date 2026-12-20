import Darwin
import Foundation

public struct RCTargetResolution: Equatable, Sendable {
    public var prompt: String
    public var rcBin: String
    public var routedDevice: String?

    public init(prompt: String, rcBin: String, routedDevice: String?) {
        self.prompt = prompt
        self.rcBin = rcBin
        self.routedDevice = routedDevice
    }
}

public enum RCDeviceRunner {
    private static let handoffKeywords = ["transfer", "pull ", "handoff", "hand off", "move playback"]
    private static let powerTailWords: Set<String> = ["turn", "switch", "power", "toggle"]
    private static let deviceSuffixRegex: NSRegularExpression = {
        // Matches trailing "on iphone", "on the ipad?", "on my iPhone!", etc.
        try! NSRegularExpression(
            pattern: #"^(.*?)\s+on\s+(?:the\s+|my\s+)?(iphone|ipad)\s*[?.!]*$"#,
            options: [.caseInsensitive]
        )
    }()

    public static func isExecutableFile(at path: String) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        return FileManager.default.isExecutableFile(atPath: path)
    }

    public static func expandAndNormalize(_ path: String) -> String {
        let expanded = NSString(string: path).expandingTildeInPath
        return URL(fileURLWithPath: expanded).standardizedFileURL.path
    }

    public static func findInPATH(_ command: String, environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        let rawPath = environment["PATH"] ?? "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
        for entry in rawPath.split(separator: ":") {
            let dir = entry.isEmpty ? "." : String(entry)
            let candidate = URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent(command).path
            if isExecutableFile(at: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func defaultRcBin(environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if isExecutableFile(at: RCConstants.defaultRCBin) {
            return RCConstants.defaultRCBin
        }
        return findInPATH("rc", environment: environment) ?? RCConstants.defaultRCBin
    }

    public static func resolveRcBin(
        configured: String? = nil,
        allowEnv: Bool = true,
        forSave: Bool = false,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String? {
        if allowEnv,
           let envOverride = environment["RC_ASSISTANT_BIN"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envOverride.isEmpty {
            let expanded = expandAndNormalize(envOverride)
            if isExecutableFile(at: expanded) {
                return expanded
            }
            if !forSave {
                return expanded
            }
        }

        let candidate = (configured ?? defaultRcBin(environment: environment))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return nil }

        let expanded = NSString(string: candidate).expandingTildeInPath
        if expanded.contains("/") {
            if isExecutableFile(at: expanded) {
                return expandAndNormalize(expanded)
            }
        } else if let found = findInPATH(expanded, environment: environment) {
            return found
        }

        if forSave {
            return nil
        }
        if candidate == RCConstants.defaultRCBin {
            return findInPATH("rc", environment: environment)
        }
        return nil
    }

    public static func deviceLabel(for rcBin: String?) -> String {
        let base = URL(fileURLWithPath: (rcBin?.isEmpty == false ? rcBin! : "rc")).lastPathComponent
        let lower = base.lowercased()
        if lower.contains("ipad") {
            return "iPad"
        }
        if lower == "rc" || lower == "rc-iphone" {
            return "iPhone"
        }
        return base
    }

    public static func rcBinName(for rcBin: String?) -> String {
        let trimmed = (rcBin ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return URL(fileURLWithPath: trimmed).lastPathComponent
        }
        let resolved = resolveRcBin(configured: trimmed) ?? "rc"
        return URL(fileURLWithPath: resolved).lastPathComponent
    }

    public static func composerPlaceholder(for rcBin: String?) -> String {
        "Ask your \(deviceLabel(for: rcBin))…"
    }

    public static func sidebarSubtitle(for rcBin: String?) -> String {
        let label = deviceLabel(for: rcBin)
        let name = rcBinName(for: rcBin)
        if label.lowercased() == name.lowercased() {
            return label
        }
        return "\(label) · \(name)"
    }

    public static func availableDevices(
        currentBin: String?,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        var candidates: [String] = []
        var seen: Set<String> = []
        let sources: [String?] = [
            "/usr/local/bin/rc",
            "/usr/local/bin/rc-ipad",
            findInPATH("rc", environment: environment),
            findInPATH("rc-ipad", environment: environment),
            currentBin,
        ]
        for source in sources {
            guard let path = source, !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            let normalized = expandAndNormalize(path)
            guard !seen.contains(normalized), isExecutableFile(at: normalized) else { continue }
            seen.insert(normalized)
            candidates.append(normalized)
        }
        return candidates
    }

    public static func resolvePromptTarget(
        prompt: String,
        currentBin: String,
        devices: [String]? = nil
    ) -> RCTargetResolution {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if text.isEmpty || handoffKeywords.contains(where: { lower.contains($0) }) {
            return RCTargetResolution(prompt: text, rcBin: currentBin, routedDevice: nil)
        }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = deviceSuffixRegex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges == 3 else {
            return RCTargetResolution(prompt: text, rcBin: currentBin, routedDevice: nil)
        }
        let stripped = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        let targetKey = nsText.substring(with: match.range(at: 2)).lowercased()
        guard !stripped.isEmpty else {
            return RCTargetResolution(prompt: text, rcBin: currentBin, routedDevice: nil)
        }
        let lastWord = stripped.split(whereSeparator: { $0.isWhitespace }).last.map { String($0).lowercased() } ?? ""
        if powerTailWords.contains(lastWord) {
            return RCTargetResolution(prompt: text, rcBin: currentBin, routedDevice: nil)
        }
        let pool = devices ?? availableDevices(currentBin: currentBin)
        for path in pool {
            let label = deviceLabel(for: path)
            if label.lowercased() == targetKey {
                return RCTargetResolution(prompt: stripped, rcBin: path, routedDevice: label)
            }
        }
        return RCTargetResolution(prompt: text, rcBin: currentBin, routedDevice: nil)
    }

    public static func parseRCJSON(_ raw: String) -> [String: Any]? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let data = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj
        }
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              end > start else {
            return nil
        }
        let slice = String(text[start...end])
        guard let data = slice.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return obj
    }

    /// Runs `<rc_bin> ask --json <prompt>` synchronously. Call off the main thread.
    public static func runRC(
        prompt: String,
        configuredBin: String?,
        timeout: TimeInterval = RCConstants.rcTimeout,
        allowEnv: Bool = true,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> RCCommandResult {
        let started = Date()
        let binPath = resolveRcBin(configured: configuredBin, allowEnv: allowEnv, forSave: false, environment: environment)
        let target = deviceLabel(for: configuredBin ?? binPath ?? RCConstants.defaultRCBin)

        guard let executable = binPath else {
            let name = URL(fileURLWithPath: configuredBin ?? RCConstants.defaultRCBin).lastPathComponent
            return RCCommandResult(
                ok: false,
                transportError: true,
                code: "rc_not_found",
                error: "The \(name) command wasn't found. Open Settings and set its path.",
                elapsedMs: 0
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["ask", "--json", prompt]
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let doneSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            doneSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            let elapsedMs = max(0, Date().timeIntervalSince(started) * 1000)
            return RCCommandResult(
                ok: false,
                transportError: true,
                code: "rc_not_found",
                error: "The rc command couldn't launch at \(executable): \(error.localizedDescription)",
                elapsedMs: elapsedMs
            )
        }

        // Drain pipes concurrently so large responses can never block process exit.
        let ioGroup = DispatchGroup()
        let dataLock = NSLock()
        var stdoutData = Data()
        var stderrData = Data()

        ioGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            dataLock.lock()
            stdoutData = data
            dataLock.unlock()
            ioGroup.leave()
        }

        ioGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            dataLock.lock()
            stderrData = data
            dataLock.unlock()
            ioGroup.leave()
        }

        let waitResult = doneSemaphore.wait(timeout: .now() + timeout)
        if waitResult == .timedOut {
            process.terminate()
            let grace = doneSemaphore.wait(timeout: .now() + 0.75)
            if grace == .timedOut && process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = doneSemaphore.wait(timeout: .now() + 0.5)
            }
            // Wait briefly for readers to close after kill.
            _ = ioGroup.wait(timeout: .now() + 0.5)
            let elapsedMs = max(0, Date().timeIntervalSince(started) * 1000)
            let wholeSeconds = max(1, Int(timeout.rounded()))
            return RCCommandResult(
                ok: false,
                transportError: true,
                code: "timeout",
                error: "The \(target) didn't answer within \(wholeSeconds) seconds.",
                elapsedMs: elapsedMs
            )
        }

        _ = ioGroup.wait(timeout: .now() + 2.0)
        let elapsedMs = max(0, Date().timeIntervalSince(started) * 1000)
        dataLock.lock()
        let outBytes = stdoutData
        let errBytes = stderrData
        dataLock.unlock()
        let stdout = String(data: outBytes, encoding: .utf8) ?? ""
        let stderr = String(data: errBytes, encoding: .utf8) ?? ""

        if let parsed = parseRCJSON(stdout) {
            return RCCommandResult(fromDictionary: parsed, fallbackElapsedMs: elapsedMs)
        }

        var detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if detail.isEmpty {
            detail = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if detail.hasPrefix("Error:") {
            detail = String(detail.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if detail.count > 500 {
            detail = String(detail.prefix(497)) + "…"
        }
        if detail.isEmpty {
            detail = process.terminationStatus == 0
                ? "rc returned an empty response."
                : "rc exited with status \(process.terminationStatus)."
        }

        return RCCommandResult(
            ok: false,
            transportError: true,
            code: "transport_error",
            error: detail,
            elapsedMs: elapsedMs
        )
    }
}
