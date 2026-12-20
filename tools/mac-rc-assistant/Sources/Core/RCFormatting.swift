import Foundation

public enum RCFormatting {
    public static let welcomeExamples: [String] = [
        "What's playing?",
        "Run my evening routine",
        "Turn on Focus and set brightness to 20%",
    ]

    public static func formatTime(_ ts: Double) -> String {
        guard ts.isFinite && ts > 0 else { return "--:--" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: ts))
    }

    public static func formatAge(_ ts: Double, now: Double = Date().timeIntervalSince1970) -> String {
        let seconds = max(0, Int(now - ts))
        if seconds < 45 {
            return "now"
        }
        if seconds < 3600 {
            return "\(max(1, seconds / 60))m"
        }
        if seconds < 86400 {
            return "\(seconds / 3600)h"
        }
        if seconds < 7 * 86400 {
            return "\(seconds / 86400)d"
        }
        return "\(seconds / (7 * 86400))w"
    }

    public static func durationLabel(_ ms: Double) -> String {
        let seconds = max(0.1, ms / 1000.0)
        if seconds < 60 {
            return String(format: "%.1fs", seconds)
        }
        let whole = Int(seconds)
        return String(format: "%dm %02ds", whole / 60, whole % 60)
    }

    public static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }

    public static func titleFromPrompt(_ prompt: String) -> String {
        let collapsed = prompt
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        if collapsed.isEmpty {
            return "New chat"
        }
        if collapsed.count <= 30 {
            return collapsed
        }
        let prefix = String(collapsed.prefix(29)).trimmingCharacters(in: .whitespaces)
        return prefix + "…"
    }

    public static func escapeMarkdown(_ text: String) -> String {
        var value = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        value = value.replacingOccurrences(of: "\\", with: "\\\\")
        for ch in ["`", "*", "_", "[", "]", "<", ">", "#", "|"] {
            value = value.replacingOccurrences(of: ch, with: "\\\(ch)")
        }
        return value
    }

    public static func codeSpan(_ text: String) -> String {
        var value = text
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "`", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count > 180 {
            value = String(value.prefix(177)) + "…"
        }
        return "`\(value)`"
    }

    public static func quoteMarkdown(_ text: String, limit: Int? = nil) -> String {
        let trimmed = escapeMarkdown(text).trimmingCharacters(in: .newlines)
        var lines = trimmed.components(separatedBy: "\n")
        var truncated = 0
        if let limit, lines.count > limit {
            truncated = lines.count - limit
            lines = Array(lines.prefix(limit))
        }
        var output = lines.map { line in
            line.trimmingCharacters(in: .whitespaces).isEmpty ? ">" : "> \(line)"
        }.joined(separator: "\n")
        if truncated > 0 {
            output += "\n>\n> _… \(truncated) more line\(truncated == 1 ? "" : "s")_"
        }
        return output
    }

    public static func displayCommand(_ command: String, matchedTarget: String? = nil) -> String {
        let cmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = (matchedTarget ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["rc-run-sync ", "rc-run "] {
            if cmd.hasPrefix(prefix) {
                let rest = String(cmd.dropFirst(prefix.count))
                if let spaceIdx = rest.firstIndex(of: " ") {
                    let deviceID = rest[..<spaceIdx]
                    let inner = rest[rest.index(after: spaceIdx)...].trimmingCharacters(in: .whitespacesAndNewlines)
                    if !deviceID.isEmpty && !inner.isEmpty {
                        return target.isEmpty ? inner : "\(inner) on \(target)"
                    }
                }
            }
        }
        return cmd
    }

    public static func humanizePlayerOutput(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("{"),
              let data = text.data(using: .utf8),
              let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              info.keys.contains("state"),
              info.keys.contains("title") else {
            return nil
        }

        let title = ((info["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let state = ((info["state"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = ((info["artist"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let app = ((info["app"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let hasApp = !app.isEmpty && app != "Nothing"

        if title.isEmpty {
            if hasApp && (state == "Playing" || state == "Paused") {
                return "\(state) on \(app)"
            }
            if hasApp && state == "Remote" {
                return "Playing remotely on \(app)"
            }
            return "Nothing is playing"
        }

        var out: String
        if state == "Playing" || state == "Paused" || state == "Stopped" {
            out = "\(state): \(title)"
        } else if state == "Remote" {
            out = "Playing remotely: \(title)"
        } else {
            out = title
        }
        if !artist.isEmpty {
            out += " by \(artist)"
        }
        if hasApp {
            out += " on \(app)"
        }
        return out
    }

    public static func effectiveReply(for message: RCMessage) -> String {
        var reply = (message.reply ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = message.steps ?? []
        if reply.lowercased() == "nothing is playing",
           steps.count == 1,
           let pretty = humanizePlayerOutput(steps[0].output) {
            reply = pretty
        }
        return reply
    }

    public static func stepOutputToShow(_ step: RCStep, reply: String) -> (text: String, failed: Bool)? {
        guard let output = step.output else { return nil }
        let failed = output.hasPrefix("Error:")
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pretty = failed ? nil : humanizePlayerOutput(output)
        let shown = pretty ?? output
        if !failed && shown.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == reply.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            return nil
        }
        return (shown, failed)
    }

    public static func truncateLines(_ text: String, limit: Int) -> (lines: [String], truncatedCount: Int) {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .newlines)
        let allLines = normalized.components(separatedBy: "\n")
        if allLines.count > limit {
            return (Array(allLines.prefix(limit)), allLines.count - limit)
        }
        return (allLines, 0)
    }

    public static func welcomeMarkdown(greeting: Bool = false) -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = hour < 12 ? "Good morning" : (hour < 18 ? "Good afternoon" : "Good evening")
        let title = greeting ? "**\(hello)**" : "**Welcome to RC Assistant**"
        return """
        \(title)
        The RemoteCompanion Assistant, right on your Mac.

        Describe what you want your setup to do. RC Assistant resolves it into steps, runs your enabled actions and routines, and keeps each conversation on this Mac.

        - **What's playing?**
        - **Run my evening routine**
        - **Turn on Focus and set brightness to 20%**

        Type below and press `Return`.

        `⌘N` new chat  ·  `⌘,` settings  ·  `⌘⇧C` copy transcript
        """
    }

    public static func stepMarkdownLines(_ step: RCStep, reply: String) -> [String] {
        let summary = !step.summary.isEmpty ? step.summary : ((step.intent?.isEmpty == false) ? step.intent! : "Step")
        let command = displayCommand(step.command, matchedTarget: step.matchedTarget)
        let failed = step.output?.hasPrefix("Error:") ?? false
        let glyph = failed ? "✕" : "✓"

        var line = "\(glyph) **\(escapeMarkdown(summary))**"
        if !command.isEmpty {
            line += "  " + codeSpan(command)
        }
        var lines = [line]
        if let shown = stepOutputToShow(step, reply: reply) {
            lines.append(quoteMarkdown(shown.text, limit: 14))
        }
        return lines
    }

    public static func assistantMarkdown(_ message: RCMessage) -> String {
        let ok = message.ok ?? false
        let transport = message.transportError ?? false
        let stamp = formatTime(message.ts)
        let ms = message.durationMs ?? 0
        var bits = [stamp]
        if ms > 0 {
            bits.append(durationLabel(ms))
        }
        let meta = bits.joined(separator: "  ·  ")

        var reply = effectiveReply(for: message)
        let error = (message.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = message.steps ?? []
        let alternatives = message.alternatives ?? []

        var sections: [String] = []
        if transport {
            if reply.isEmpty {
                reply = "Can't reach the iPhone"
            }
            sections.append("**\(escapeMarkdown(reply))**  ·  \(meta)")
            sections.append("Make sure RemoteCompanion is running and this Mac can reach your device, then try again.")
            if !error.isEmpty && error.lowercased() != reply.lowercased() {
                sections.append(quoteMarkdown(error, limit: 8))
            }
            return sections.joined(separator: "\n\n")
        }

        if !ok {
            if reply.isEmpty {
                reply = error.isEmpty ? "I couldn't do that" : error
            }
            sections.append("\(escapeMarkdown(reply))  ·  \(meta)")
            if !error.isEmpty && error.lowercased() != reply.lowercased() {
                sections.append(quoteMarkdown(error, limit: 8))
            }
        } else {
            if reply.isEmpty {
                reply = "Done."
            }
            sections.append("\(escapeMarkdown(reply))  ·  \(meta)")
        }

        for step in steps {
            let block = stepMarkdownLines(step, reply: reply)
            if !block.isEmpty {
                sections.append(block.joined(separator: "\n\n"))
            }
        }

        let altItems = alternatives.prefix(5).compactMap { alt -> String? in
            let name = !alt.name.isEmpty ? alt.name : (!alt.command.isEmpty ? alt.command : "Option")
            if !alt.command.isEmpty {
                return "- **\(escapeMarkdown(name))**  \(codeSpan(alt.command))"
            }
            return "- **\(escapeMarkdown(name))**"
        }
        if !altItems.isEmpty {
            sections.append("**Other matches**\n\n" + altItems.joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }

    public static func userMarkdown(_ message: RCMessage) -> String {
        let stamp = formatTime(message.ts)
        let text = (message.text ?? "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = text.components(separatedBy: "\n")
        let first = escapeMarkdown(lines.first ?? "")
        var out = "**›  \(first)**  ·  \(stamp)"
        if lines.count > 1 {
            let rest = lines.dropFirst().map(escapeMarkdown).joined(separator: "\n")
            out += "\n" + rest
        }
        return out
    }

    public static func buildTranscriptMarkdown(conversation: RCConversation?, pending: RCPendingRequest?) -> String {
        guard let conversation, !conversation.messages.isEmpty else {
            return welcomeMarkdown(greeting: false)
        }
        var blocks: [String] = []
        for message in conversation.messages {
            switch message.role {
            case .user:
                blocks.append(userMarkdown(message))
            case .assistant:
                blocks.append(assistantMarkdown(message))
            }
        }
        if let pending, pending.conversationId == conversation.id {
            blocks.append("_Thinking…_")
        }
        return blocks.joined(separator: "\n\n")
    }

    public static func matchesFilter(_ conversation: RCConversation, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if needle.isEmpty {
            return true
        }
        if conversation.title.lowercased().contains(needle) {
            return true
        }
        for message in conversation.messages {
            if let text = message.text, text.lowercased().contains(needle) {
                return true
            }
            if let reply = message.reply, reply.lowercased().contains(needle) {
                return true
            }
        }
        return false
    }

    public static func filteredConversations(in state: RCState, query: String? = nil) -> [RCConversation] {
        let q = query ?? state.filter
        return state.conversations
            .sorted { $0.updated > $1.updated }
            .filter { matchesFilter($0, query: q) }
    }
}
