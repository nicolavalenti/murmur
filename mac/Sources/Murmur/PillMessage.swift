import Foundation

/// Turns failures into the short, plain words the pill shows (DESIGN.md →
/// The pill → Messages). The full error still goes to the log.
enum PillMessage {
    /// A failure where nothing was pasted.
    static func failure(_ error: Error, starting: Bool) -> String {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorTimedOut:
                return "Took too long, try again"
            case NSURLErrorCannotConnectToHost, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost:
                // The backend is local: refused means it is down or restarting.
                return "Restarting, try again"
            default:
                return "Something went wrong"
            }
        }
        if ns.domain == "BackendClient" {
            switch ns.code {
            case 401: return "Quit and reopen Murmur"
            case 504: return "Took too long, try again"
            default: break
            }
        }
        return fromDetail(ns.localizedDescription, starting: starting) ?? "Something went wrong"
    }

    /// The backend's raw text for a provider or device error, or nil when it
    /// doesn't match anything we know.
    static func fromDetail(_ detail: String, starting: Bool = false) -> String? {
        let d = detail.lowercased()
        if starting || d.contains("portaudio") || d.contains("input device") || d.contains("microphone") {
            return "Mic unavailable"
        }
        if d.contains("api key") || d.contains(" 401") || d.contains("invalid_api_key") {
            return "Check your API key"
        }
        if d.contains(" 429") || d.contains("rate limit") || d.contains("rate_limit") {
            return "Rate limited, try later"
        }
        if d.contains("connecterror") || d.contains("connecttimeout") || d.contains("nodename")
            || d.contains("name resolution") || d.contains("network is unreachable") {
            return "No internet"
        }
        if d.contains("timed out") || d.contains("timeout") {
            return "Took too long, try again"
        }
        return nil
    }
}
