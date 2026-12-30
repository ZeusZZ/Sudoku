import GoogleMobileAds
import SwiftUI

@MainActor
final class AdCoordinator: NSObject, ObservableObject, FullScreenContentDelegate {
    static let shared = AdCoordinator()
    static let launchDuration = AppOpenSession<AppOpenAd>.launchLimit
    #if DEBUG
    private let openID = "ca-app-pub-3940256099942544/5575463023"
    #else
    private let openID = "ca-app-pub-7085395428398047/5211984447"
    #endif

    enum Placement { case appOpen, interstitial, hint }
    @Published private(set) var showingLaunch = true
    @Published private(set) var launchStartedAt: Date?
    @Published private(set) var presenting: Placement?
    @Published private(set) var ready = false
    @Published private(set) var showingConsent = false

    private let consent = GoogleMobileAdsConsentManager.shared
    private var session = AppOpenSession<AppOpenAd>()
    private var displayedOpen: AppOpenAd?
    private var requestSource: String?
    private var showSource: String?
    private var active = false
    private var consentChecked = false
    private var startedGameCenter = false
    private var now: TimeInterval { Date.timeIntervalSinceReferenceDate }

    private var loadBlocker: String? {
        if !consentChecked { return "consent_pending" }
        if !consent.canRequestAds { return "consent_blocked" }
        return ready ? nil : "sdk_not_ready"
    }

    private var presentationBlocker: String? {
        if !active { return "inactive" }
        if showingConsent { return "consent_form" }
        if presenting != nil { return "other_ad" }
        if GameCenterManager.shared.isOpen { return "game_center" }
        return loadBlocker
    }

    func mayLoad(_ log: AdLog) -> Bool {
        guard let reason = loadBlocker else { return true }
        log.log("skipped", reason: reason)
        return false
    }

    func update(_ phase: ScenePhase, blocked: Bool) {
        active = phase == .active
        switch phase {
        case .active:
            switch session.activate(at: now) {
            case .cold:
                AdLog.open.log("foreground", source: "cold_start")
                start()
            case .resume:
                AdLog.open.log("foreground", source: "foreground_resume")
                // Never wait for a network response over a playable board.
                if blocked {
                    AdLog.open.log("skipped", source: "foreground_resume", reason: "occupied")
                } else {
                    presentOpenIfReady(source: "foreground_resume")
                }
                preload(source: "foreground_resume")
            case .skip(let reason):
                AdLog.open.log("skipped", source: "foreground_resume", reason: reason.rawValue)
                preload(source: "foreground_resume")
            case nil:
                break
            }
            authenticateIfReady()
        case .background:
            let reason: AppOpenSession<AppOpenAd>.SkipReason?
            if presenting != nil { reason = .adReturn }
            else if showingConsent { reason = .consent }
            else if GameCenterManager.shared.isOpen { reason = .gameCenter }
            else { reason = blocked ? .occupied : nil }
            guard session.background(blockedBy: reason, at: now) else { return }
            AdLog.open.log("background", reason: reason?.rawValue)
            showingLaunch = false
            preload(source: "background_preload")
        default:
            break
        }
    }

    private func start() {
        launchStartedAt = Date()
        Task {
            try? await Task.sleep(nanoseconds: UInt64(Self.launchDuration * 1e9))
            finishLaunch()
        }
        Task {
            await consent.gatherConsent {
                self.showingConsent = true
                self.finishLaunch(skip: "consent_form")
            }
            showingConsent = false
            consentChecked = true
            authenticateIfReady()
            guard consent.canRequestAds else {
                finishLaunch(skip: "consent_blocked")
                return
            }
            let start = Date()
            AdLog.sdk.log("starting")
            _ = await MobileAds.shared.start()
            ready = true
            AdLog.sdk.log("initialized", since: start)
            preload(source: "cold_start")
        }
    }

    private func finishLaunch(skip: String? = nil) {
        guard showingLaunch else { return }
        let inTime = session.endLaunch()
        if let skip {
            AdLog.open.log("skipped", source: "cold_start", reason: skip, since: launchStartedAt)
        } else if inTime {
            presentOpenIfReady(source: "cold_start")
        } else {
            let reason = loadBlocker ?? (session.isLoading || session.hasCache ? "timeout" : "load_failed")
            AdLog.open.log("skipped", source: "cold_start", reason: reason, since: launchStartedAt)
        }
        showingLaunch = false
        authenticateIfReady()
    }

    private func authenticateIfReady() {
        guard active, consentChecked, !startedGameCenter, !showingLaunch, presenting == nil else { return }
        startedGameCenter = true
        GameCenterManager.shared.authenticateUser()
    }

    private func preload(source: String) {
        if let reason = loadBlocker {
            AdLog.open.log("preload_skipped", source: source, reason: reason)
            return
        }
        guard displayedOpen == nil else { return }
        let hadCache = session.hasCache
        guard session.beginLoad(at: now) else {
            AdLog.open.log(session.isLoading ? "loading" : "cached", source: source, request: requestSource)
            return
        }
        if hadCache { AdLog.open.log("expired", source: source) }
        requestSource = source
        Task {
            let start = Date()
            AdLog.open.log("request", source: source)
            do {
                let ad = try await AppOpenAd.load(with: openID, request: Request())
                session.finishLoad(ad, at: now)
                AdLog.open.log("loaded", source: source, since: start)
                let waiting = session.readyForLaunch
                AdLog.open.log(waiting ? "waiting" : "cached", source: source,
                               reason: waiting ? "launch_animation" : "next_visit")
            } catch {
                session.finishLoad(nil, at: now)
                AdLog.open.log("load_failed", source: source, since: start, error: error)
            }
        }
    }

    private func presentOpenIfReady(source: String) {
        if let reason = presentationBlocker {
            AdLog.open.log("skipped", source: source, reason: reason)
            return
        }
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController,
              root.viewIfLoaded?.window != nil, root.presentedViewController == nil else {
            AdLog.open.log("skipped", source: source, reason: "presenter_unavailable")
            return
        }
        let hadCache = session.hasCache
        guard let ad = session.take(at: now) else {
            let reason = hadCache ? "expired" : (session.isLoading ? "loading" : "cache_miss")
            AdLog.open.log("skipped", source: source, reason: reason)
            return
        }

        presenting = .appOpen
        showSource = source
        displayedOpen = ad
        ad.fullScreenContentDelegate = self
        openEvent("show_request")
        ad.present(from: root)
    }

    func claim(_ placement: Placement) -> Bool {
        let log: AdLog = placement == .hint ? .hint : .interstitial
        if let reason = presentationBlocker ?? (showingLaunch ? "launch_animation" : nil) {
            log.log("skipped", reason: reason)
            return false
        }
        presenting = placement
        log.log("show_request")
        return true
    }

    func finish(_ placement: Placement) {
        guard presenting == placement else { return }
        presenting = nil
        authenticateIfReady()
    }

    func recordClick() {
        session.recordClick(at: now)
    }

    private func openEvent(_ stage: String, error: Error? = nil) {
        AdLog.open.log(stage, source: showSource, request: requestSource, error: error)
    }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { openEvent("presenting") }
    func adDidRecordImpression(_ ad: FullScreenPresentingAd) { openEvent("impression") }
    func adDidRecordClick(_ ad: FullScreenPresentingAd) {
        recordClick()
        openEvent("clicked")
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        openEvent("present_failed", error: error)
        closeOpen()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        openEvent("dismissed")
        closeOpen()
    }

    private func closeOpen() {
        displayedOpen = nil
        finish(.appOpen)
        preload(source: "after_close")
    }
}
