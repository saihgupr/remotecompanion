import Foundation

public struct RCStep: Codable, Equatable, Sendable {
    public var summary: String
    public var intent: String?
    public var command: String
    public var matchedTarget: String?
    public var output: String?
    public var confidence: Double?

    public init(
        summary: String = "",
        intent: String? = nil,
        command: String = "",
        matchedTarget: String? = nil,
        output: String? = nil,
        confidence: Double? = nil
    ) {
        self.summary = summary
        self.intent = intent
        self.command = command
        self.matchedTarget = matchedTarget
        self.output = output
        self.confidence = confidence
    }

    public init(fromDictionary dict: [String: Any]) {
        self.summary = (dict["summary"] as? String) ?? ""
        self.intent = dict["intent"] as? String
        self.command = (dict["command"] as? String) ?? ""
        self.matchedTarget = dict["matchedTarget"] as? String
        if let str = dict["output"] as? String {
            self.output = str
        } else if let raw = dict["output"], !(raw is NSNull) {
            self.output = String(describing: raw)
        } else {
            self.output = nil
        }
        if let num = dict["confidence"] as? NSNumber {
            self.confidence = num.doubleValue
        } else {
            self.confidence = nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.intent = try? container.decodeIfPresent(String.self, forKey: .intent)
        self.command = (try? container.decode(String.self, forKey: .command)) ?? ""
        self.matchedTarget = try? container.decodeIfPresent(String.self, forKey: .matchedTarget)
        if let str = try? container.decodeIfPresent(String.self, forKey: .output) {
            self.output = str
        } else if let num = try? container.decodeIfPresent(Double.self, forKey: .output) {
            self.output = String(num)
        } else if let bool = try? container.decodeIfPresent(Bool.self, forKey: .output) {
            self.output = String(bool)
        } else {
            self.output = nil
        }
        self.confidence = try? container.decodeIfPresent(Double.self, forKey: .confidence)
    }

    private enum CodingKeys: String, CodingKey {
        case summary, intent, command, matchedTarget, output, confidence
    }
}

public struct RCAlternative: Codable, Equatable, Sendable {
    public var name: String
    public var command: String

    public init(name: String = "", command: String = "") {
        self.name = name
        self.command = command
    }

    public init(fromDictionary dict: [String: Any]) {
        let rawName = (dict["name"] as? String) ?? ""
        let rawCommand = (dict["command"] as? String) ?? ""
        self.name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.command = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.command = (try? container.decode(String.self, forKey: .command)) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case name, command
    }
}

public enum RCMessageRole: String, Codable, Equatable, Sendable {
    case user
    case assistant
}

public struct RCMessage: Codable, Equatable, Sendable {
    public var role: RCMessageRole
    public var ts: Double
    public var text: String?
    public var ok: Bool?
    public var transportError: Bool?
    public var reply: String?
    public var error: String?
    public var code: String?
    public var steps: [RCStep]?
    public var alternatives: [RCAlternative]?
    public var durationMs: Double?

    public init(
        role: RCMessageRole,
        ts: Double,
        text: String? = nil,
        ok: Bool? = nil,
        transportError: Bool? = nil,
        reply: String? = nil,
        error: String? = nil,
        code: String? = nil,
        steps: [RCStep]? = nil,
        alternatives: [RCAlternative]? = nil,
        durationMs: Double? = nil
    ) {
        self.role = role
        self.ts = ts
        self.text = text
        self.ok = ok
        self.transportError = transportError
        self.reply = reply
        self.error = error
        self.code = code
        self.steps = steps
        self.alternatives = alternatives
        self.durationMs = durationMs
    }

    private enum CodingKeys: String, CodingKey {
        case role
        case ts
        case text
        case ok
        case transportError = "transport_error"
        case reply
        case error
        case code
        case steps
        case alternatives
        case durationMs = "duration_ms"
    }
}

public struct RCConversation: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var created: Double
    public var updated: Double
    public var messages: [RCMessage]

    public init(
        id: String,
        title: String = "New chat",
        created: Double,
        updated: Double,
        messages: [RCMessage] = []
    ) {
        self.id = id
        self.title = title
        self.created = created
        self.updated = updated
        self.messages = messages
    }
}

public struct RCPendingRequest: Codable, Equatable, Sendable {
    public var id: String
    public var conversationId: String
    public var prompt: String
    public var since: Double

    public init(id: String, conversationId: String, prompt: String, since: Double) {
        self.id = id
        self.conversationId = conversationId
        self.prompt = prompt
        self.since = since
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case prompt
        case since
    }
}

public struct RCState: Codable, Equatable, Sendable {
    public var version: Int
    public var active: String
    public var rcBin: String
    public var transportError: Bool
    public var filter: String
    public var histIdx: Int?
    public var histStash: String
    public var conversations: [RCConversation]
    public var pending: RCPendingRequest?

    public init(
        version: Int = 1,
        active: String = "",
        rcBin: String = RCDeviceRunner.defaultRcBin(),
        transportError: Bool = false,
        filter: String = "",
        histIdx: Int? = nil,
        histStash: String = "",
        conversations: [RCConversation] = [],
        pending: RCPendingRequest? = nil
    ) {
        self.version = version
        self.active = active
        self.rcBin = rcBin
        self.transportError = transportError
        self.filter = filter
        self.histIdx = histIdx
        self.histStash = histStash
        self.conversations = conversations
        self.pending = pending
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case active
        case rcBin = "rc_bin"
        case transportError = "transport_error"
        case filter
        case histIdx = "hist_idx"
        case histStash = "hist_stash"
        case conversations
        case pending
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = (try? container.decode(Int.self, forKey: .version)) ?? 1
        self.active = (try? container.decode(String.self, forKey: .active)) ?? ""
        let rawBin = (try? container.decode(String.self, forKey: .rcBin)) ?? ""
        self.rcBin = rawBin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? RCDeviceRunner.defaultRcBin()
            : rawBin
        self.transportError = (try? container.decode(Bool.self, forKey: .transportError)) ?? false
        self.filter = (try? container.decode(String.self, forKey: .filter)) ?? ""
        if let idx = try? container.decodeIfPresent(Int.self, forKey: .histIdx), idx >= 0 {
            self.histIdx = idx
        } else {
            self.histIdx = nil
        }
        self.histStash = (try? container.decode(String.self, forKey: .histStash)) ?? ""
        let rawConversations = (try? container.decode([RCConversation].self, forKey: .conversations)) ?? []
        self.conversations = rawConversations.compactMap { conv in
            let id = conv.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { return nil }
            var copy = conv
            copy.id = id
            if copy.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                copy.title = "New chat"
            }
            if copy.updated == 0 {
                copy.updated = copy.created
            }
            return copy
        }
        self.pending = try? container.decodeIfPresent(RCPendingRequest.self, forKey: .pending)
    }
}

public struct RCCommandResult: Equatable, Sendable {
    public var ok: Bool
    public var transportError: Bool
    public var code: String
    public var spokenReply: String
    public var error: String
    public var steps: [RCStep]
    public var alternatives: [RCAlternative]
    public var elapsedMs: Double

    public init(
        ok: Bool,
        transportError: Bool = false,
        code: String = "",
        spokenReply: String = "",
        error: String = "",
        steps: [RCStep] = [],
        alternatives: [RCAlternative] = [],
        elapsedMs: Double = 0
    ) {
        self.ok = ok
        self.transportError = transportError
        self.code = code
        self.spokenReply = spokenReply
        self.error = error
        self.steps = steps
        self.alternatives = alternatives
        self.elapsedMs = elapsedMs
    }

    public init(fromDictionary dict: [String: Any], fallbackElapsedMs: Double) {
        let transport = (dict["transport_error"] as? Bool) ?? false
        let rawOk = (dict["ok"] as? Bool) ?? false
        self.transportError = transport
        self.ok = rawOk && !transport
        self.code = (dict["code"] as? String) ?? ""
        self.spokenReply = ((dict["spokenReply"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.error = ((dict["error"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawSteps = dict["steps"] as? [[String: Any]] {
            self.steps = rawSteps.map(RCStep.init(fromDictionary:))
        } else {
            self.steps = []
        }
        if let rawAlts = dict["alternatives"] as? [[String: Any]] {
            self.alternatives = rawAlts.map(RCAlternative.init(fromDictionary:))
        } else {
            self.alternatives = []
        }
        if let num = dict["elapsedMs"] as? NSNumber {
            self.elapsedMs = num.doubleValue
        } else {
            self.elapsedMs = fallbackElapsedMs
        }
    }
}

public enum RCConstants {
    public static let appName = "RC Assistant"
    public static let bundleID = "com.saihgupr.rcassistant"
    public static let urlScheme = "rcassistant"
    public static let defaultRCBin = "/usr/local/bin/rc"
    public static let rcTimeout: TimeInterval = 55.0
    public static let stalePending: TimeInterval = 75.0
    public static let sidebarCollapsedKey = "RCAssistantSidebarCollapsed"
    public static let startOnNewChatKey = "RCAssistantStartOnNewChat"
}
