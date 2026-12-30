import GoogleMobileAds
import SwiftUI

@MainActor
final class AdCoordinator: NSObject, ObservableObject, FullScreenContentDelegate {
    static let shared = AdCoordinator()
    #if DEBUG
    private let openID = "ca-app-pub-3940256099942544/5575463023"
    #else
    private let openID = "ca-app-pub-7085395428398047/5211984447"
    #endif

    enum Placement { case appOpen, interstitial, hint }
    @Published private(set) var showingLaunch = true
    @Published private(set) var presenting: Placement?
    @Published private(set) var ready = false
    @Published private(set) var showingConsent = false

    private let consent = GoogleMobileAdsConsentManager.shared
    private var session = AppOpenSession<AppOpenAd>()
    private var displayedOpen: AppOpenAd?
    private var active = false
    private var consentChecked = false
    private var startedGameCenter = false
    private var now: TimeInterval { Date.timeIntervalSinceReferenceDate }
    var canLoad: Bool { ready && consent.canRequestAds }

    func update(_ phase: ScenePhase, blocked: Bool) {
        active = phase == .active
        switch phase {
        case .active:
            switch session.activate(at: now) {
            case .cold:
                start()
            case .resume:
                // Never wait for a network response over a playable board.
                if !blocked { presentOpenIfReady() }
                preload()
            case .skip:
                preload()
            case nil:
                break
            }
            authenticateIfReady()
        case .background:
            let skipReturn = blocked || presenting != nil || showingConsent
            guard session.background(blocked: skipReturn, at: now) else { return }
            showingLaunch = false
            preload()
        default:
            break
        }
    }

    private func start() {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(AppOpenSession<AppOpenAd>.launchLimit * 1e9))
            finishLaunch()
        }
        Task {
            await consent.gatherConsent {
                self.showingConsent = true
                self.finishLaunch()
            }
            showingConsent = false
            consentChecked = true
            authenticateIfReady()
            guard consent.canRequestAds else {
                print("[AppOpen] skipped: consent unavailable")
                finishLaunch()
                return
            }
            _ = await MobileAds.shared.start()
            ready = true
            preload()
        }
    }

    private func finishLaunch(tryAd: Bool = false) {
        guard showingLaunch else { return }
        let withinWindow = session.endLaunch(at: now)
        if tryAd && withinWindow {
            presentOpenIfReady()
        } else if !withinWindow {
            print("[AppOpen] launch window ended")
        }
        showingLaunch = false
        authenticateIfReady()
    }

    private func authenticateIfReady() {
        guard active, consentChecked, !startedGameCenter, !showingLaunch, presenting == nil else { return }
        startedGameCenter = true
        GameCenterManager.shared.authenticateUser()
    }

    private func preload() {
        guard canLoad, displayedOpen == nil, session.beginLoad(at: now) else { return }
        Task {
            do {
                let ad = try await AppOpenAd.load(with: openID, request: Request())
                session.finishLoad(ad, at: now)
                print("[AppOpen] loaded")
                finishLaunch(tryAd: true)
            } catch {
                session.finishLoad(nil, at: now)
                print("[AppOpen] load failed: \(error.localizedDescription)")
                finishLaunch()
            }
        }
    }

    private func presentOpenIfReady() {
        guard active, canLoad, presenting == nil, !showingConsent,
              !GameCenterManager.shared.isOpen,
              let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController,
              root.viewIfLoaded?.window != nil, root.presentedViewController == nil,
              let ad = session.take(at: now) else { return }

        presenting = .appOpen
        displayedOpen = ad
        ad.fullScreenContentDelegate = self
        ad.present(from: root)
    }

    func claim(_ placement: Placement) -> Bool {
        guard active, canLoad, presenting == nil, !showingLaunch, !showingConsent,
              !GameCenterManager.shared.isOpen else { return false }
        presenting = placement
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

    func adDidRecordClick(_ ad: FullScreenPresentingAd) { recordClick() }

    func adDidRecordImpression(_ ad: FullScreenPresentingAd) {
        print("[AppOpen] impression")
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("[AppOpen] presentation failed: \(error.localizedDescription)")
        closeOpen()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        closeOpen()
    }

    private func closeOpen() {
        displayedOpen = nil
        finish(.appOpen)
        preload()
    }
}
