import Foundation

private var failures = 0
private var passed = 0

private func check(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if condition {
        passed += 1
    } else {
        failures += 1
        let name = URL(fileURLWithPath: file).lastPathComponent
        fputs("FAIL [\(name):\(line)]: \(message)\n", stderr)
    }
}

private func checkEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: String = #file, line: Int = #line) {
    if actual == expected {
        passed += 1
    } else {
        failures += 1
        let name = URL(fileURLWithPath: file).lastPathComponent
        fputs("FAIL [\(name):\(line)]: \(message) (expected: \(expected), actual: \(actual))\n", stderr)
    }
}

private let fakeRCScript = #"""
#!/bin/bash
if [ "$1" != "ask" ]; then
    echo "unexpected command" >&2
    exit 2
fi
shift
json=0
while [ "$1" = "--json" ] || [ "$1" = "--dry-run" ]; do
    [ "$1" = "--json" ] && json=1
    shift
done
if [ "$json" != "1" ]; then
    echo "missing --json" >&2
    exit 2
fi
prompt="$*"
case "$prompt" in
    offline*)
        echo "Error: Cannot connect to iPhone at 192.168.1.2 via SSH/Socket." >&2
        exit 1
        ;;
    slow*)
        sleep 3
        printf '{"ok":true,"spokenReply":"Too late","steps":[],"elapsedMs":3000}\n'
        ;;
    nonjson*)
        echo "not json at all"
        ;;
    youtube*)
        printf '%s\n' '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"Nothing is playing","steps":[{"summary":"Check what is playing","command":"rc-run-sync 3AFA79A3-DBF7-42E9-9074-D852C0743BBF player info","matchedTarget":"iPad","output":"{\"addons\":[\"music\"],\"app\":\"YouTube\",\"artist\":\"\",\"playing\":true,\"state\":\"Playing\",\"title\":\"\",\"url\":\"\"}"}],"elapsedMs":180}'
        ;;
    what*)
        printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"So What by Miles Davis is playing on Spotify.","steps":[{"summary":"Check what is playing","command":"player info","confidence":0.95,"output":"So What — Miles Davis"}],"elapsedMs":812}\n'
        ;;
    two*)
        printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"Done, two steps.","steps":[{"summary":"Turn on flashlight","command":"flashlight on","output":"On"},{"summary":"Lock the iPhone","command":"lock"}],"elapsedMs":1040}\n'
        ;;
    failstep*)
        printf '{"ok":true,"matched":true,"dryRun":false,"code":"ok","spokenReply":"Done.","steps":[{"summary":"Tap text","command":"screen tap Foo","output":"Error: Text not on screen"}],"elapsedMs":300}\n'
        ;;
    *)
        printf '{"ok":false,"matched":false,"dryRun":false,"code":"no_match","error":"I could not match that to a RemoteCompanion command.","spokenReply":"I could not match that.","steps":[],"alternatives":[{"name":"Turn on flashlight","command":"flashlight on"},{"name":"Open Spotify","command":"open spotify"}],"elapsedMs":23}\n'
        ;;
esac
"""#

private func makeTempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("rc-assistant-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func writeExecutable(_ content: String, to url: URL) throws {
    try content.data(using: .utf8)!.write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
}

private func runCLIChecks(cliPath: String) {
    let samples = [
        "what's playing",
        "turn on Focus & set brightness to 20%?",
        "volume +10 #loud \"now\"",
        "emoji check 🎵 café",
        "line 1\nline 2",
    ]
    for sample in samples {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: cliPath)
        proc.arguments = ["--print-url", "--ask", sample]
        let pipe = Pipe()
        proc.standardOutput = pipe
        do {
            try proc.run()
            proc.waitUntilExit()
            let out = (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            checkEqual(proc.terminationStatus, 0, "cli exit status for \(sample)")
            guard let url = URL(string: out) else {
                check(false, "cli printed invalid URL: \(out)")
                continue
            }
            let parsed = RCLaunchParser.parse(url: url)
            checkEqual(parsed?.prompt, sample, "cli URL round-trip for \(sample)")
        } catch {
            check(false, "cli failed to run: \(error)")
        }
    }

    // No-args opens window without prompt.
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: cliPath)
    proc.arguments = ["--print-url"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    do {
        try proc.run()
        proc.waitUntilExit()
        let out = (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        checkEqual(out, "rcassistant://open", "no-arg CLI URL")
        if let url = URL(string: out) {
            checkEqual(RCLaunchParser.parse(url: url), RCLaunchRequest(prompt: nil), "open URL parses empty prompt")
        }
    } catch {
        check(false, "cli no-arg failed: \(error)")
    }
}

private func runCoreTests() throws {
    let tmp = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: tmp) }

    let stateDir = tmp.appendingPathComponent("state", isDirectory: true)
    let logFile = tmp.appendingPathComponent("rc-assistant.log", isDirectory: false)
    let fakeRC = tmp.appendingPathComponent("rc")
    let fakeIPad = tmp.appendingPathComponent("rc-ipad")
    try writeExecutable(fakeRCScript, to: fakeRC)
    try writeExecutable("#!/bin/bash\nprintf '{\"ok\":true,\"spokenReply\":\"Answered from iPad\",\"steps\":[],\"elapsedMs\":42}\\n'\n", to: fakeIPad)

    let storage = RCStorage(dataDirectory: stateDir.path, logFilePath: logFile.path)
    let testEnv = ["RC_ASSISTANT_BIN": fakeRC.path, "PATH": "/usr/bin:/bin"]

    // 1. JSON parsing
    check(RCDeviceRunner.parseRCJSON("") == nil, "empty JSON returns nil")
    check(RCDeviceRunner.parseRCJSON("[1,2,3]") == nil, "array JSON returns nil")
    check(RCDeviceRunner.parseRCJSON("not json") == nil, "garbage returns nil")
    checkEqual(RCDeviceRunner.parseRCJSON("{\"ok\":true}")?["ok"] as? Bool, true, "clean JSON parses")
    checkEqual(RCDeviceRunner.parseRCJSON("noise {\"ok\":true,\"spokenReply\":\"hi\"} tail")?["spokenReply"] as? String, "hi", "noisy JSON extracts object")

    // 2. displayCommand
    checkEqual(
        RCFormatting.displayCommand("rc-run-sync 3AFA79A3-DBF7-42E9-9074-D852C0743BBF player info", matchedTarget: "iPad"),
        "player info on iPad",
        "strips rc-run-sync UUID and appends target"
    )
    checkEqual(
        RCFormatting.displayCommand("rc-run ABC123 flashlight on", matchedTarget: nil),
        "flashlight on",
        "strips rc-run UUID without target"
    )
    checkEqual(RCFormatting.displayCommand("player info", matchedTarget: nil), "player info", "keeps plain command")

    // 3. humanizePlayerOutput
    checkEqual(
        RCFormatting.humanizePlayerOutput("{\"addons\":[\"music\"],\"app\":\"YouTube\",\"artist\":\"\",\"playing\":true,\"state\":\"Playing\",\"title\":\"\"}"),
        "Playing on YouTube",
        "humanizes empty-title YouTube playing"
    )
    checkEqual(
        RCFormatting.humanizePlayerOutput("{\"app\":\"Spotify\",\"artist\":\"Miles Davis\",\"state\":\"Playing\",\"title\":\"So What\"}"),
        "Playing: So What by Miles Davis on Spotify",
        "humanizes full playing track"
    )
    checkEqual(
        RCFormatting.humanizePlayerOutput("{\"app\":\"Nothing\",\"artist\":\"\",\"state\":\"Stopped\",\"title\":\"\"}"),
        "Nothing is playing",
        "humanizes empty stopped player"
    )
    checkEqual(
        RCFormatting.humanizePlayerOutput("{\"app\":\"Music\",\"artist\":\"\",\"state\":\"Remote\",\"title\":\"\"}"),
        "Playing remotely on Music",
        "humanizes remote state"
    )
    check(RCFormatting.humanizePlayerOutput("So What — Miles Davis") == nil, "plain string not treated as player JSON")

    // 4. resolvePromptTarget
    let devices = [fakeRC.path, fakeIPad.path]
    checkEqual(
        RCDeviceRunner.resolvePromptTarget(prompt: "what's playing on ipad?", currentBin: fakeRC.path, devices: devices),
        RCTargetResolution(prompt: "what's playing", rcBin: fakeIPad.path, routedDevice: "iPad"),
        "routes trailing on ipad?"
    )
    checkEqual(
        RCDeviceRunner.resolvePromptTarget(prompt: "pause on the iphone", currentBin: fakeIPad.path, devices: devices),
        RCTargetResolution(prompt: "pause", rcBin: fakeRC.path, routedDevice: "iPhone"),
        "routes trailing on the iphone"
    )
    checkEqual(
        RCDeviceRunner.resolvePromptTarget(prompt: "turn on iphone", currentBin: fakeRC.path, devices: devices).prompt,
        "turn on iphone",
        "does not strip power phrase 'turn on iphone'"
    )
    checkEqual(
        RCDeviceRunner.resolvePromptTarget(prompt: "transfer playback to ipad", currentBin: fakeRC.path, devices: devices).prompt,
        "transfer playback to ipad",
        "does not rewrite handoff keyword"
    )
    checkEqual(
        RCDeviceRunner.resolvePromptTarget(prompt: "pause on desk ipad", currentBin: fakeRC.path, devices: devices).prompt,
        "pause on desk ipad",
        "leaves unknown room qualifier untouched"
    )

    // 5. Atomic state persistence + corrupt recovery
    var st = RCState(rcBin: fakeRC.path)
    let bootPending = RCEngine.boot(state: &st, initialPrompt: "what's playing", now: 1000)
    check(bootPending != nil, "boot with prompt creates pending request")
    try storage.saveState(st)
    let loaded = storage.loadState()
    checkEqual(loaded.conversations.count, 1, "atomic save persisted conversation")
    checkEqual(loaded.conversations[0].title, "what's playing", "title derived from prompt")

    // Verify no leftover .state.*.json temp files
    let dirItems = try FileManager.default.contentsOfDirectory(atPath: stateDir.path)
    check(!dirItems.contains(where: { $0.hasPrefix(".state.") }), "no temp file left after atomic rename")

    // Corrupt state recovery
    try "{not json".data(using: .utf8)!.write(to: storage.stateFileURL())
    let recovered = storage.loadState()
    checkEqual(recovered.conversations.count, 0, "corrupt state resets cleanly")

    // Launch preference: keep the active chat by default, or start on a new chat.
    var launch = RCState(rcBin: fakeRC.path)
    launch.conversations.append(RCConversation(id: "saved", title: "Saved chat", created: 900, updated: 900))
    launch.active = "saved"
    _ = RCEngine.boot(state: &launch, now: 950)
    checkEqual(launch.active, "saved", "boot keeps the active conversation by default")
    _ = RCEngine.boot(state: &launch, startNewChat: true, now: 960)
    checkEqual(launch.active, "", "boot starts on a new chat when enabled")
    let launchPrompt = RCEngine.boot(state: &launch, initialPrompt: "hello", startNewChat: true, now: 970)
    check(launchPrompt != nil && !launch.active.isEmpty, "an initial prompt still opens its own chat")

    // 6. Full flow against mock rc binary
    var flow = RCState(rcBin: fakeRC.path)
    guard case .started(let p1, let t1) = RCEngine.begin(state: &flow, prompt: "what's playing", now: 2000, availableDevices: devices) else {
        check(false, "expected begin to start")
        return
    }
    // Double send refused
    checkEqual(RCEngine.begin(state: &flow, prompt: "second while busy", now: 2001, availableDevices: devices), .busy, "double-send refused")
    checkEqual(RCEngine.newChat(state: &flow), false, "new chat refused while pending")
    checkEqual(RCEngine.deleteConversation(state: &flow, id: p1.conversationId), false, "delete refused while pending")

    let r1 = RCDeviceRunner.runRC(prompt: t1.prompt, configuredBin: t1.rcBin, timeout: 5, allowEnv: true, environment: testEnv)
    check(r1.ok && !r1.transportError, "mock rc returned ok")
    check(RCEngine.completeAsk(state: &flow, requestID: p1.id, conversationID: p1.conversationId, result: r1, routedDevice: t1.routedDevice, now: 2001), "completed ask applied")
    let md1 = RCFormatting.buildTranscriptMarkdown(conversation: RCEngine.activeConversation(in: flow), pending: flow.pending)
    check(md1.contains("So What by Miles Davis"), "transcript includes reply")
    check(md1.contains("✓ **Check what is playing**"), "transcript includes checkmark step")
    check(md1.contains("`player info`"), "transcript includes command label")

    // YouTube reply upgrade + UUID stripping
    if case .started(let pYT, let tYT) = RCEngine.begin(state: &flow, prompt: "youtube", now: 2010, availableDevices: devices) {
        let rYT = RCDeviceRunner.runRC(prompt: tYT.prompt, configuredBin: tYT.rcBin, timeout: 5, allowEnv: true, environment: testEnv)
        RCEngine.completeAsk(state: &flow, requestID: pYT.id, conversationID: pYT.conversationId, result: rYT, routedDevice: tYT.routedDevice, now: 2011)
        let lastMsg = flow.conversations[0].messages.last!
        checkEqual(RCFormatting.effectiveReply(for: lastMsg), "Playing on YouTube", "upgrades Nothing is playing when step output has YouTube")
        let mdYT = RCFormatting.assistantMarkdown(lastMsg)
        check(!mdYT.contains("3AFA79A3"), "strips device UUID from command")
        check(mdYT.contains("`player info on iPad`"), "displays cleaned target command")
    } else { check(false, "youtube begin failed") }

    // Failed step & multi-step
    if case .started(let pF, let tF) = RCEngine.begin(state: &flow, prompt: "failstep", now: 2020, availableDevices: devices) {
        let rF = RCDeviceRunner.runRC(prompt: tF.prompt, configuredBin: tF.rcBin, timeout: 5, allowEnv: true, environment: testEnv)
        RCEngine.completeAsk(state: &flow, requestID: pF.id, conversationID: pF.conversationId, result: rF, routedDevice: tF.routedDevice, now: 2021)
        let mdF = RCFormatting.assistantMarkdown(flow.conversations[0].messages.last!)
        check(mdF.contains("✕ **Tap text**"), "failed step uses cross glyph")
        check(mdF.contains("> Error: Text not on screen"), "failed step quotes error")
        checkEqual(RCEngine.idlePhaseText(for: flow), "", "idle phase clean when device replied")
    } else { check(false, "failstep begin failed") }

    // No match + escaping + alternatives
    let specialPrompt = "**do** a `thing` _now_ <script>"
    if case .started(let pNM, let tNM) = RCEngine.begin(state: &flow, prompt: specialPrompt, now: 2030, availableDevices: devices) {
        let rNM = RCDeviceRunner.runRC(prompt: tNM.prompt, configuredBin: tNM.rcBin, timeout: 5, allowEnv: true, environment: testEnv)
        RCEngine.completeAsk(state: &flow, requestID: pNM.id, conversationID: pNM.conversationId, result: rNM, routedDevice: tNM.routedDevice, now: 2031)
        let mdNM = RCFormatting.buildTranscriptMarkdown(conversation: RCEngine.activeConversation(in: flow), pending: nil)
        check(mdNM.contains("\\*\\*do\\*\\* a \\`thing\\` \\_now\\_ \\<script\\>"), "escapes markdown in user prompt")
        check(mdNM.contains("**Other matches**"), "renders alternatives section")
        check(mdNM.contains("`flashlight on`"), "renders alternative command")
    } else { check(false, "no-match begin failed") }

    // Offline error & recovery
    if case .started(let pOff, let tOff) = RCEngine.begin(state: &flow, prompt: "offline now", now: 2040, availableDevices: devices) {
        let rOff = RCDeviceRunner.runRC(prompt: tOff.prompt, configuredBin: tOff.rcBin, timeout: 5, allowEnv: true, environment: testEnv)
        check(rOff.transportError, "offline marked as transport error")
        RCEngine.completeAsk(state: &flow, requestID: pOff.id, conversationID: pOff.conversationId, result: rOff, routedDevice: tOff.routedDevice, now: 2041)
        check(flow.transportError, "state tracks transport error")
        checkEqual(RCEngine.idlePhaseText(for: flow), "Can't reach iPhone", "idle phase reports offline")
    } else { check(false, "offline begin failed") }

    // Non-JSON output
    let rBad = RCDeviceRunner.runRC(prompt: "nonjson", configuredBin: fakeRC.path, timeout: 5, allowEnv: false, environment: ["PATH": "/usr/bin:/bin"])
    check(rBad.transportError && rBad.error.contains("not json at all"), "non-JSON stdout surfaces as transport error")

    // Missing binary
    let rMiss = RCDeviceRunner.runRC(prompt: "hi", configuredBin: tmp.appendingPathComponent("missing-rc").path, timeout: 5, allowEnv: false, environment: ["PATH": "/usr/bin:/bin"])
    check(rMiss.transportError && rMiss.code == "rc_not_found", "missing binary returns rc_not_found")

    // Subprocess timeout
    let rSlow = RCDeviceRunner.runRC(prompt: "slow", configuredBin: fakeRC.path, timeout: 0.4, allowEnv: false, environment: ["PATH": "/usr/bin:/bin"])
    check(rSlow.transportError && rSlow.code == "timeout", "slow subprocess times out cleanly")

    // Inline routing actually switches to rc-ipad without RC_ASSISTANT_BIN override
    if case .started(let pPad, let tPad) = RCEngine.begin(state: &flow, prompt: "ping on ipad", now: 2050, availableDevices: devices) {
        checkEqual(tPad.rcBin, fakeIPad.path, "inline routing selects rc-ipad")
        checkEqual(tPad.prompt, "ping", "inline routing strips suffix")
        let rPad = RCDeviceRunner.runRC(prompt: tPad.prompt, configuredBin: tPad.rcBin, timeout: 5, allowEnv: false, environment: ["PATH": "/usr/bin:/bin"])
        RCEngine.completeAsk(state: &flow, requestID: pPad.id, conversationID: pPad.conversationId, result: rPad, routedDevice: tPad.routedDevice, now: 2051)
        checkEqual(flow.conversations[0].messages.last?.reply, "Answered from iPad", "executes routed rc-ipad binary")
        check(!flow.transportError, "successful reply clears transport error")
    } else { check(false, "ipad route begin failed") }

    // Stale pending recovery (>75s)
    if case .started(let pStale, _) = RCEngine.begin(state: &flow, prompt: "hang", now: 3000, availableDevices: devices) {
        check(!RCEngine.recoverStalePending(state: &flow, now: 3050), "does not recover before 75s")
        check(RCEngine.recoverStalePending(state: &flow, now: 3080), "recovers stale pending after 75s")
        check(flow.pending == nil && flow.transportError, "stale recovery clears pending and flags error")
        // Late completion is ignored
        let appliedLate = RCEngine.completeAsk(
            state: &flow,
            requestID: pStale.id,
            conversationID: pStale.conversationId,
            result: RCCommandResult(ok: true, spokenReply: "late"),
            routedDevice: nil,
            now: 3081
        )
        check(!appliedLate, "late completion after stale recovery is ignored")
    }

    // 7. History navigation with draft stash & duplicate collapsing
    var hist = RCState(rcBin: fakeRC.path)
    check(RCEngine.historyStep(direction: "prev", currentText: "draft", state: &hist) == nil, "empty history is no-op")
    let nowBase = 4000.0
    hist.conversations.append(RCConversation(id: "c1", title: "c1", created: nowBase, updated: nowBase + 3, messages: [
        RCMessage(role: .user, ts: nowBase, text: "first"),
        RCMessage(role: .user, ts: nowBase + 1, text: "second"),
        RCMessage(role: .user, ts: nowBase + 2, text: "second"),
    ]))
    hist.conversations.append(RCConversation(id: "c2", title: "c2", created: nowBase + 4, updated: nowBase + 4, messages: [
        RCMessage(role: .user, ts: nowBase + 4, text: "third"),
    ]))
    check(RCEngine.historyStep(direction: "prev", currentText: "line1\nline2", state: &hist) == nil, "multiline draft leaves Up alone")
    checkEqual(RCEngine.historyStep(direction: "prev", currentText: "unsent", state: &hist)?.composerText, "third", "first Up recalls newest")
    checkEqual(RCEngine.historyStep(direction: "prev", currentText: "third", state: &hist)?.composerText, "second", "second Up collapses duplicate")
    checkEqual(RCEngine.historyStep(direction: "prev", currentText: "second", state: &hist)?.composerText, "first", "third Up recalls oldest")
    checkEqual(RCEngine.historyStep(direction: "prev", currentText: "first", state: &hist)?.composerText, "first", "clamps at oldest")
    checkEqual(RCEngine.historyStep(direction: "next", currentText: "first", state: &hist)?.composerText, "second", "Down walks forward")
    checkEqual(RCEngine.historyStep(direction: "next", currentText: "second", state: &hist)?.composerText, "third", "Down walks forward to newest")
    let restored = RCEngine.historyStep(direction: "next", currentText: "third", state: &hist)
    checkEqual(restored?.composerText, "unsent", "Down past newest restores stashed draft")
    checkEqual(restored?.phaseText, "", "restoring draft clears history indicator")
    check(RCEngine.historyStep(direction: "next", currentText: "unsent", state: &hist) == nil, "Down with no cursor is no-op")

    // 8. Filter, delete, setDevice, long title truncation
    checkEqual(RCFormatting.filteredConversations(in: hist, query: "third").count, 1, "filter matches message text")
    checkEqual(RCFormatting.filteredConversations(in: hist, query: "nope").count, 0, "filter excludes non-matches")
    hist.active = "c1"
    check(RCEngine.deleteConversation(state: &hist, id: "c1"), "deletes active conversation")
    checkEqual(hist.active, "c2", "switches active to remaining latest conversation")
    if case .invalid = RCEngine.setDevice(state: &hist, path: "/no/such/rc") {
        passed += 1
    } else {
        check(false, "invalid path should be rejected")
    }
    if case .saved(let savedPath) = RCEngine.setDevice(state: &hist, path: fakeIPad.path) {
        checkEqual(savedPath, fakeIPad.path, "valid rc-ipad path saved")
    } else {
        check(false, "valid path should save")
    }
    let longTitle = RCFormatting.titleFromPrompt(String(repeating: "a", count: 80))
    check(longTitle.hasSuffix("…") && longTitle.count <= 30, "long title truncated to 30 chars")

    // 9. Launch arg and URL scheme parser
    checkEqual(RCLaunchParser.parse(arguments: ["RCAssistant"]), RCLaunchRequest(prompt: nil), "empty args")
    checkEqual(RCLaunchParser.parse(arguments: ["RCAssistant", "-psn_0_1234"]), RCLaunchRequest(prompt: nil), "ignores psn arg")
    checkEqual(RCLaunchParser.parse(arguments: ["RCAssistant", "--prompt", "what's playing"]), RCLaunchRequest(prompt: "what's playing"), "parses --prompt")
    checkEqual(RCLaunchParser.parse(arguments: ["RCAssistant", "--ask=turn on lights"]), RCLaunchRequest(prompt: "turn on lights"), "parses --ask=")
    checkEqual(RCLaunchParser.parse(arguments: ["RCAssistant", "turn", "on", "flashlight"]), RCLaunchRequest(prompt: "turn on flashlight"), "joins positional args")
    checkEqual(RCLaunchParser.parse(url: URL(string: "rcassistant://ask?q=what%27s%20playing")!), RCLaunchRequest(prompt: "what's playing"), "parses ?q=")
    checkEqual(RCLaunchParser.parse(url: URL(string: "rcassistant://ask?prompt=hi%20there")!), RCLaunchRequest(prompt: "hi there"), "parses ?prompt=")
    checkEqual(RCLaunchParser.parse(url: URL(string: "rcassistant://ask?argument=hello%20world")!), RCLaunchRequest(prompt: "hello world"), "parses ?argument=")
    check(RCLaunchParser.parse(url: URL(string: "https://example.com/?q=hi")!) == nil, "rejects non-rcassistant scheme")
}

@main
enum RCAssistantTestsMain {
    static func main() {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "--verify-cli" {
            runCLIChecks(cliPath: args[2])
        } else {
            do {
                try runCoreTests()
            } catch {
                failures += 1
                fputs("FAIL: Unexpected exception: \(error)\n", stderr)
            }
        }

        print("Summary: \(passed) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
