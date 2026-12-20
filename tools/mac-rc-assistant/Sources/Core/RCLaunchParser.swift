import Foundation

public struct RCLaunchRequest: Equatable, Sendable {
    public var prompt: String?

    public init(prompt: String?) {
        let trimmed = prompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.prompt = trimmed.isEmpty ? nil : trimmed
    }
}

public enum RCLaunchParser {
    /// Parses CLI arguments passed directly to the RCAssistant binary.
    /// Supports `--prompt <text>`, `--ask <text>`, `--prompt=<text>`, `--ask=<text>`,
    /// or positional words joined by spaces. Ignores macOS LaunchServices `-psn_*` args.
    public static func parse(arguments: [String]) -> RCLaunchRequest {
        var idx = 1
        var positional: [String] = []
        while idx < arguments.count {
            let arg = arguments[idx]
            if arg.hasPrefix("-psn_") || arg == "-NSDocumentRevisionsDebugMode" {
                idx += 1
                continue
            }
            if arg == "--" {
                positional.append(contentsOf: arguments[(idx + 1)...])
                break
            }
            if arg == "--prompt" || arg == "--ask" || arg == "-p" {
                if idx + 1 < arguments.count {
                    return RCLaunchRequest(prompt: arguments[idx + 1])
                }
                return RCLaunchRequest(prompt: nil)
            }
            if arg.hasPrefix("--prompt=") {
                return RCLaunchRequest(prompt: String(arg.dropFirst("--prompt=".count)))
            }
            if arg.hasPrefix("--ask=") {
                return RCLaunchRequest(prompt: String(arg.dropFirst("--ask=".count)))
            }
            if arg == "-AppleLanguages" || arg == "-AppleLocale" {
                idx += 2
                continue
            }
            if arg.hasPrefix("-") && positional.isEmpty {
                idx += 1
                continue
            }
            positional.append(arg)
            idx += 1
        }
        return RCLaunchRequest(prompt: positional.isEmpty ? nil : positional.joined(separator: " "))
    }

    /// Parses custom URL scheme `rcassistant://ask?q=...` (also accepts `prompt` or `argument`).
    public static func parse(url: URL) -> RCLaunchRequest? {
        guard let scheme = url.scheme?.lowercased(), scheme == RCConstants.urlScheme else {
            return nil
        }
        let host = (url.host ?? "").lowercased()
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let effectiveAction = host.isEmpty ? path : host

        if effectiveAction.isEmpty || effectiveAction == "open" || effectiveAction == "focus" {
            return RCLaunchRequest(prompt: nil)
        }
        guard effectiveAction == "ask" || effectiveAction == "prompt" else {
            return RCLaunchRequest(prompt: nil)
        }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return RCLaunchRequest(prompt: nil)
        }
        let items = components.queryItems ?? []
        for key in ["q", "prompt", "argument"] {
            if let value = items.first(where: { $0.name.lowercased() == key })?.value {
                return RCLaunchRequest(prompt: value)
            }
        }
        return RCLaunchRequest(prompt: nil)
    }

    public static func buildAskURL(prompt: String) -> URL? {
        var components = URLComponents()
        components.scheme = RCConstants.urlScheme
        components.host = "ask"
        components.queryItems = [URLQueryItem(name: "q", value: prompt)]
        return components.url
    }
}
