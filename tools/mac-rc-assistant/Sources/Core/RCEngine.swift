import Foundation

public struct RCHistoryStepResult: Equatable, Sendable {
    public var composerText: String
    public var phaseText: String
    public var isHistoryIndicator: Bool
}

public enum RCBeginOutcome: Equatable, Sendable {
    case ignored
    case busy
    case started(RCPendingRequest, RCTargetResolution)
}

public enum RCSettingsSaveOutcome: Equatable, Sendable {
    case invalid(String)
    case saved(String)
}

public enum RCEngine {
    public static func makeConversationID() -> String {
        "c_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12)
    }

    public static func makeRequestID() -> String {
        "r_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(10)
    }

    public static func activeConversation(in state: RCState) -> RCConversation? {
        guard !state.active.isEmpty else { return nil }
        return state.conversations.first(where: { $0.id == state.active })
    }

    public static func latestConversation(in state: RCState) -> RCConversation? {
        state.conversations.max(by: { $0.updated < $1.updated })
    }

    public static func totalMessageCount(in state: RCState) -> Int {
        state.conversations.reduce(0) { $0 + $1.messages.count }
    }

    public static func idlePhaseText(for state: RCState) -> String {
        state.transportError ? "Can't reach \(RCDeviceRunner.deviceLabel(for: state.rcBin))" : ""
    }

    public static func promptHistory(in state: RCState) -> [String] {
        var entries: [(ts: Double, text: String)] = []
        for conv in state.conversations {
            for message in conv.messages where message.role == .user {
                let text = (message.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                entries.append((message.ts, text))
            }
        }
        entries.sort { $0.ts < $1.ts }
        var out: [String] = []
        for entry in entries {
            if out.last == entry.text {
                continue
            }
            out.append(entry.text)
        }
        return out
    }

    public static func boot(
        state: inout RCState,
        initialPrompt: String? = nil,
        startNewChat: Bool = false,
        now: Double = Date().timeIntervalSince1970
    ) -> RCPendingRequest? {
        // On a cold start, recover any orphaned pending request from a prior crash/quit.
        if let leftover = state.pending {
            let elapsed = max(0, now - leftover.since)
            if elapsed > RCConstants.stalePending {
                _ = recoverStalePending(state: &state, now: now)
            } else {
                state.pending = nil
            }
        }
        state.filter = ""
        state.histIdx = nil
        state.histStash = ""

        let query = (initialPrompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            let convID = makeConversationID()
            let conv = RCConversation(
                id: convID,
                title: RCFormatting.titleFromPrompt(query),
                created: now,
                updated: now,
                messages: [RCMessage(role: .user, ts: now, text: query)]
            )
            state.conversations.append(conv)
            state.active = convID
            state.transportError = false
            let pending = RCPendingRequest(id: makeRequestID(), conversationId: convID, prompt: query, since: now)
            state.pending = pending
            return pending
        }

        if startNewChat {
            _ = newChat(state: &state)
        } else if activeConversation(in: state) == nil {
            state.active = latestConversation(in: state)?.id ?? ""
        }
        return nil
    }

    public static func begin(
        state: inout RCState,
        prompt rawPrompt: String,
        forceNewConversation: Bool = false,
        now: Double = Date().timeIntervalSince1970,
        availableDevices: [String]? = nil
    ) -> RCBeginOutcome {
        let prompt = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return .ignored }
        if state.pending != nil {
            return .busy
        }

        let target = RCDeviceRunner.resolvePromptTarget(
            prompt: prompt,
            currentBin: state.rcBin,
            devices: availableDevices
        )

        var convIndex: Int
        if !forceNewConversation, let existing = state.conversations.firstIndex(where: { $0.id == state.active }) {
            convIndex = existing
        } else {
            let newConv = RCConversation(
                id: makeConversationID(),
                title: RCFormatting.titleFromPrompt(prompt),
                created: now,
                updated: now,
                messages: []
            )
            state.conversations.append(newConv)
            convIndex = state.conversations.count - 1
            state.active = newConv.id
        }

        state.conversations[convIndex].messages.append(RCMessage(role: .user, ts: now, text: prompt))
        state.conversations[convIndex].updated = now
        if state.conversations[convIndex].title.isEmpty || state.conversations[convIndex].title == "New chat" {
            state.conversations[convIndex].title = RCFormatting.titleFromPrompt(prompt)
        }

        state.transportError = false
        state.histIdx = nil
        state.histStash = ""
        let pending = RCPendingRequest(
            id: makeRequestID(),
            conversationId: state.conversations[convIndex].id,
            prompt: prompt,
            since: now
        )
        state.pending = pending
        return .started(pending, target)
    }

    @discardableResult
    public static func completeAsk(
        state: inout RCState,
        requestID: String,
        conversationID: String,
        result rawResult: RCCommandResult,
        routedDevice: String?,
        now: Double = Date().timeIntervalSince1970
    ) -> Bool {
        guard let current = state.pending, current.id == requestID else {
            return false
        }

        var steps = rawResult.steps
        if let routedDevice, !routedDevice.isEmpty {
            for idx in steps.indices {
                if (steps[idx].matchedTarget ?? "").isEmpty {
                    steps[idx].matchedTarget = routedDevice
                }
                let summary = steps[idx].summary.trimmingCharacters(in: .whitespacesAndNewlines)
                if !summary.isEmpty && !summary.lowercased().contains(routedDevice.lowercased()) {
                    steps[idx].summary = "\(summary) on \(routedDevice)"
                }
            }
        }

        let transport = rawResult.transportError
        let ok = rawResult.ok && !transport
        var reply = rawResult.spokenReply.trimmingCharacters(in: .whitespacesAndNewlines)
        let error = rawResult.error.trimmingCharacters(in: .whitespacesAndNewlines)

        if reply.lowercased() == "nothing is playing",
           steps.count == 1,
           let pretty = RCFormatting.humanizePlayerOutput(steps[0].output) {
            reply = pretty
        }
        if transport && reply.isEmpty {
            reply = "Can't reach the \(routedDevice ?? RCDeviceRunner.deviceLabel(for: state.rcBin))"
        }
        if !ok && reply.isEmpty {
            reply = error.isEmpty ? "I couldn't do that." : error
        }
        if ok && reply.isEmpty {
            reply = "Done."
        }

        let assistantMessage = RCMessage(
            role: .assistant,
            ts: now,
            ok: ok,
            transportError: transport,
            reply: reply,
            error: error,
            code: rawResult.code,
            steps: steps,
            alternatives: rawResult.alternatives,
            durationMs: rawResult.elapsedMs
        )

        if let convIndex = state.conversations.firstIndex(where: { $0.id == conversationID }) {
            state.conversations[convIndex].messages.append(assistantMessage)
            state.conversations[convIndex].updated = now
        }
        state.pending = nil
        state.transportError = transport
        return true
    }

    @discardableResult
    public static func recoverStalePending(
        state: inout RCState,
        now: Double = Date().timeIntervalSince1970
    ) -> Bool {
        guard let pending = state.pending else { return false }
        let elapsed = max(0, now - pending.since)
        guard elapsed > RCConstants.stalePending else { return false }

        if let convIndex = state.conversations.firstIndex(where: { $0.id == pending.conversationId }) {
            let target = RCDeviceRunner.deviceLabel(for: state.rcBin)
            state.conversations[convIndex].messages.append(
                RCMessage(
                    role: .assistant,
                    ts: now,
                    ok: false,
                    transportError: true,
                    reply: "The request timed out",
                    error: "No reply from the \(target) after \(Int(elapsed)) seconds.",
                    code: "timeout",
                    steps: [],
                    alternatives: [],
                    durationMs: elapsed * 1000
                )
            )
            state.conversations[convIndex].updated = now
        }
        state.pending = nil
        state.transportError = true
        return true
    }

    public static func selectConversation(state: inout RCState, id: String) -> Bool {
        guard state.pending == nil else { return false }
        guard state.conversations.contains(where: { $0.id == id }) else { return false }
        state.active = id
        return true
    }

    public static func newChat(state: inout RCState) -> Bool {
        guard state.pending == nil else { return false }
        state.active = ""
        state.histIdx = nil
        state.histStash = ""
        return true
    }

    public static func deleteConversation(state: inout RCState, id: String) -> Bool {
        guard state.pending == nil else { return false }
        let originalCount = state.conversations.count
        state.conversations.removeAll { $0.id == id }
        guard state.conversations.count != originalCount else { return false }
        if state.active == id {
            state.active = latestConversation(in: state)?.id ?? ""
        }
        return true
    }

    public static func clearHistory(state: inout RCState) -> Bool {
        guard state.pending == nil else { return false }
        state.conversations.removeAll()
        state.active = ""
        state.filter = ""
        state.histIdx = nil
        state.histStash = ""
        return true
    }

    public static func setDevice(
        state: inout RCState,
        path rawPath: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> RCSettingsSaveOutcome {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resolved = RCDeviceRunner.resolveRcBin(
            configured: trimmed,
            allowEnv: false,
            forSave: true,
            environment: environment
        ) else {
            return .invalid("Not an executable command: \(trimmed.isEmpty ? "(empty)" : trimmed)")
        }
        state.rcBin = resolved
        state.transportError = false
        return .saved(resolved)
    }

    public static func historyStep(
        direction: String,
        currentText: String,
        state: inout RCState
    ) -> RCHistoryStepResult? {
        let history = promptHistory(in: state)
        guard !history.isEmpty else { return nil }

        if direction == "prev" {
            var idx: Int
            if let existing = state.histIdx {
                if existing >= history.count {
                    idx = history.count - 1
                } else if existing > 0 {
                    idx = existing - 1
                } else {
                    idx = 0
                }
            } else {
                // Leave Up Arrow alone when editing a multi-line draft.
                if currentText.contains("\n") {
                    return nil
                }
                state.histStash = currentText
                idx = history.count - 1
            }
            state.histIdx = idx
            return RCHistoryStepResult(
                composerText: history[idx],
                phaseText: "History \(idx + 1)/\(history.count)",
                isHistoryIndicator: true
            )
        }

        // direction == "next"
        guard let existing = state.histIdx else { return nil }
        if existing < history.count - 1 {
            let nextIdx = existing + 1
            state.histIdx = nextIdx
            return RCHistoryStepResult(
                composerText: history[nextIdx],
                phaseText: "History \(nextIdx + 1)/\(history.count)",
                isHistoryIndicator: true
            )
        }

        let draft = state.histStash
        state.histIdx = nil
        state.histStash = ""
        return RCHistoryStepResult(
            composerText: draft,
            phaseText: idlePhaseText(for: state),
            isHistoryIndicator: false
        )
    }
}
