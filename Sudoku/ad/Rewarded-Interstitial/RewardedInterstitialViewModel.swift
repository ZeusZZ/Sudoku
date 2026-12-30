//
//  Copyright 2022 Google LLC
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import GoogleMobileAds

@MainActor
final class RewardedInterstitialViewModel: NSObject, ObservableObject, FullScreenContentDelegate {
    @Published private(set) var coins = 0
    @Published private(set) var waitingForHint = false
    private let ads = AdCoordinator.shared
    private var isLoading = false
    private var rewardedInterstitialAd: RewardedInterstitialAd?

    func loadAd() async {
        guard ads.canLoad, !isLoading, rewardedInterstitialAd == nil else { return }
        isLoading = true
        defer {
            isLoading = false
            if waitingForHint {
                waitingForHint = false
                if rewardedInterstitialAd != nil { showAd() }
            }
        }
        do {
            #if DEBUG
            let id = "ca-app-pub-3940256099942544/6978759866"
            #else
            let id = "ca-app-pub-7085395428398047/3533571693"
            #endif
            rewardedInterstitialAd = try await RewardedInterstitialAd.load(with: id, request: Request())
            rewardedInterstitialAd?.fullScreenContentDelegate = self
        } catch {
            print("[Hint] load failed: \(error.localizedDescription)")
        }
    }

    func showAd() {
        guard ads.canLoad else { return }
        guard let rewardedInterstitialAd else {
            waitingForHint = true
            if !isLoading { Task { await loadAd() } }
            return
        }
        guard ads.claim(.hint) else { return }
        rewardedInterstitialAd.present(from: nil) { self.addCoins(1) }
    }

    func cancelPendingHint() { waitingForHint = false }

    func addCoins(_ amount: Int) { coins += amount }

    func adDidRecordClick(_ ad: FullScreenPresentingAd) { ads.recordClick() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("[Hint] presentation failed: \(error.localizedDescription)")
        finish()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish() }

    private func finish() {
        rewardedInterstitialAd = nil
        ads.finish(.hint)
        Task { await loadAd() }
    }
}
