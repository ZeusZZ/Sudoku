import Foundation
#if DEBUG
import OSLog
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif
#endif

/// Local diagnostics only. Never print SDK responses, unit IDs or consent strings.
enum AdLog: String {
    case open = "Open", sdk = "SDK", ump = "UMP"
    case interstitial = "Interstitial", hint = "Reward[hint]", banner = "Banner"

    func log(_ event: String, source: String? = nil, request: String? = nil,
             reason: String? = nil, since: Date? = nil, error: Error? = nil) {
        #if DEBUG
        let failure = error as NSError?
        var googleError = false
        #if canImport(GoogleMobileAds)
        googleError = failure?.domain == GADErrorDomain
        #endif
        let message = line(event, source: source, request: request, reason: reason,
                           ms: since.map { max(0, Int(-$0.timeIntervalSinceNow * 1000)) },
                           code: failure?.code, googleError: googleError)
        if failure != nil { Self.logger.error("\(message, privacy: .public)") }
        else { Self.logger.notice("\(message, privacy: .public)") }
        #endif
    }

    #if DEBUG
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Sudoku", category: "Ads")

    func line(_ event: String, source: String? = nil, request: String? = nil,
              reason: String? = nil, ms: Int? = nil, code: Int? = nil, googleError: Bool = false) -> String {
        var fields = [event]
        if let source { fields.append("source=" + source) }
        if let request, request != source { fields.append("request=" + request) }
        if let reason { fields.append("reason=" + reason) }
        if let code {
            if googleError {
                let load = [0: "invalid_request", 1: "no_fill", 2: "network", 3: "server",
                            5: "timeout", 11: "internal", 19: "already_used", 20: "missing_app_id"]
                let show = [15: "not_ready", 16: "too_large", 17: "internal", 18: "already_used",
                            21: "not_main_thread", 22: "mediation"]
                if let type = (event == "present_failed" ? show : load)[code] { fields.append(type) }
            }
            fields.append("code=\(code)")
        }
        if let ms { fields.append("\(ms)ms") }
        return "[ad] " + rawValue + ": " + fields.joined(separator: ", ")
    }
    #endif
}
