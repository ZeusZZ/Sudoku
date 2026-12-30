//
//  GameCenterManager.swift
//  Sudoku
//
//  Created by zZ on 2025/10/10.
//

import Combine
import Foundation
import GameKit
import UIKit

@MainActor
class GameCenterManager: NSObject, ObservableObject {
    static let shared = GameCenterManager()
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isOpen = false
    @Published private(set) var notice: String?

    private var registered = false
    private var pendingLogin: UIViewController?
    private var presentingLogin = false
    private var signInMessage = "Connecting to Game Center. Please try again shortly."
    private var noticeTask: Task<Void, Never>?

    private override init() {
        super.init()
    }

    private func log(_ event: String, error: Error? = nil) {
        #if DEBUG
        let detail = error.map { " domain=\(($0 as NSError).domain) code=\(($0 as NSError).code)" } ?? ""
        print("[gc] \(event)\(detail)")
        #endif
    }

    private func notify(_ message: String) {
        noticeTask?.cancel()
        notice = message.tr
        noticeTask = Task {
            do { try await Task.sleep(nanoseconds: 4_000_000_000) } catch { return }
            notice = nil
        }
    }

    private var presenter: UIViewController? {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController,
            root.viewIfLoaded?.window != nil, root.presentedViewController == nil,
            !root.isBeingDismissed, !isOpen else { return nil }
        return root
    }

    /// Register once. GameKit may call back again after sign-in or an account change.
    func authenticateUser() {
        if registered {
            presentPendingLogin()
            return
        }
        registered = true
        log("auth_start")
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
            Task { @MainActor in
                self?.handleAuthentication(controller, error: error)
            }
        }
    }

    private func handleAuthentication(_ controller: UIViewController?, error: Error?) {
        pendingLogin = controller
        if controller != nil {
            log("auth_ui_required")
            presentPendingLogin()
            return
        }
        if presentingLogin {
            presentingLogin = false
            isOpen = false
        }
        isAuthenticated = GKLocalPlayer.local.isAuthenticated
        if isAuthenticated {
            notice = nil
            log("authenticated")
        } else {
            log("auth_failed", error: error)
            switch (error as? GKError)?.code {
            case .cancelled, .notAuthenticated, .userDenied, .invalidCredentials, nil:
                signInMessage = "Sign in to Game Center in Settings to view the leaderboard."
            default:
                signInMessage = "Game Center is unavailable. Please try again later."
            }
            if notice != nil { notify(signInMessage) }
        }
    }

    private func presentPendingLogin() {
        guard let controller = pendingLogin else { return }
        guard let root = presenter else {
            log("auth_ui_deferred")
            return
        }
        notice = nil
        pendingLogin = nil
        presentingLogin = true
        isOpen = true
        root.present(controller, animated: true)
    }

    /// ✅ 新API：提交成绩 (iOS 14+)
    func reportScore(_ score: Int, leaderboardID: String) {
        guard GKLocalPlayer.local.isAuthenticated else {
            print("⚠️ 玩家未登录 Game Center，无法上报成绩")
            return
        }

        GKLeaderboard.submitScore(
            score,
            context: 0,
            player: GKLocalPlayer.local,
            leaderboardIDs: [leaderboardID]
        ) { error in
            if let error = error {
                print("❌ 提交分数失败: \(error.localizedDescription)")
            } else {
                print("✅ 成绩已提交到排行榜 \(leaderboardID)")
            }
        }
    }

    /// 打开排行榜界面
    func showLeaderboard(_ leaderboardID: String) {
        log("tap id=\(leaderboardID) authenticated=\(GKLocalPlayer.local.isAuthenticated)")
        if pendingLogin != nil {
            presentPendingLogin()
            if pendingLogin != nil { notify("Game Center is unavailable. Please try again later.") }
            return
        }
        guard GKLocalPlayer.local.isAuthenticated else {
            log(registered ? "leaderboard_unavailable" : "waiting_for_startup")
            notify(signInMessage)
            return
        }
        guard let root = presenter else {
            log("leaderboard_presenter_unavailable")
            notify("Game Center is unavailable. Please try again later.")
            return
        }
        let vc = GKGameCenterViewController(leaderboardID: leaderboardID,
                                            playerScope: .global,
                                            timeScope: .allTime)
        vc.gameCenterDelegate = self
        notice = nil
        isOpen = true
        root.present(vc, animated: true) { self.log("leaderboard_presented") }
    }

    /// 获取当前玩家在某个排行榜的最佳成绩（例如最短用时）
    func loadBestScore(for leaderboardID: String, completion: @escaping (Int?) -> Void) {
        guard GKLocalPlayer.local.isAuthenticated else {
            completion(nil)
            return
        }

        Task {
            do {
                // 加载排行榜
                let leaderboards = try await GKLeaderboard.loadLeaderboards(IDs: [leaderboardID])
                guard let leaderboard = leaderboards.first else {
                    log("leaderboard_not_found id=\(leaderboardID)")
                    completion(nil)
                    return
                }

                // 加载当前玩家的成绩
                let (localEntry, _) = try await leaderboard.loadEntries(for: [GKLocalPlayer.local], timeScope: .allTime)
                completion(localEntry?.score)
            } catch {
                log("load_score_failed id=\(leaderboardID)", error: error)
                completion(nil)
            }
        }
    }
}

extension GameCenterManager: @preconcurrency GKGameCenterControllerDelegate {
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true) {
            self.isOpen = false
            self.log("leaderboard_dismissed")
            self.presentPendingLogin()
        }
    }
}
