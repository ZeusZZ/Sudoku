//
//  GameCenterManager.swift
//  Sudoku
//
//  Created by zZ on 2025/10/10.
//

import Foundation
import GameKit
import SwiftUI

class GameCenterManager: NSObject, ObservableObject {
    static let shared = GameCenterManager()
    @Published var isAuthenticated = false
    @Published var isOpen = false

    private override init() {
        super.init()
    }

    /// 登录 Game Center
    func authenticateUser() {
        guard !isAuthenticated else { return }
        GKLocalPlayer.local.authenticateHandler = { vc, error in
            if let vc = vc {
                guard let rootVC = UIApplication.shared.connectedScenes
                    .compactMap({ ($0 as? UIWindowScene)?.keyWindow })
                    .first?.rootViewController else { return }
                DispatchQueue.main.async {
                    rootVC.present(vc, animated: true)
                }
            } else if GKLocalPlayer.local.isAuthenticated {
                self.isAuthenticated = true
                print("✅ Game Center 登录成功: \(GKLocalPlayer.local.displayName)")
            } else {
                self.isAuthenticated = false
                if let error = error {
                    print("❌ Game Center 登录失败: \(error.localizedDescription)")
                }
            }
        }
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
        guard GKLocalPlayer.local.isAuthenticated else { return }
        let vc = GKGameCenterViewController(leaderboardID: leaderboardID,
                                            playerScope: .global,
                                            timeScope: .allTime)
        vc.gameCenterDelegate = self

        if let rootVC = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow })
            .first?.rootViewController {
            isOpen = true
            DispatchQueue.main.async {
                rootVC.present(vc, animated: true)
            }
        }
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
                    completion(nil)
                    return
                }

                // 加载当前玩家的成绩
                let (localEntry, _) = try await leaderboard.loadEntries(for: [GKLocalPlayer.local], timeScope: .allTime)
                completion(localEntry?.score)
            } catch {
                print("❌ 无法获取最佳成绩: \(error.localizedDescription)")
                completion(nil)
            }
        }
    }
}

extension GameCenterManager: @preconcurrency GKGameCenterControllerDelegate {
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true)
        isOpen = false
    }
}
