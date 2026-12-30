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
        guard ads.mayLoad(.hint), !isLoading, rewardedInterstitialAd == nil else { return }
        let start = Date()
        AdLog.hint.log("request")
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
            AdLog.hint.log("loaded", since: start)
        } catch {
            AdLog.hint.log("load_failed", since: start, error: error)
        }
    }

    func showAd() {
        guard ads.mayLoad(.hint) else { return }
        guard let rewardedInterstitialAd else {
            AdLog.hint.log("waiting", reason: isLoading ? "loading" : "not_ready")
            waitingForHint = true
            if !isLoading { Task { await loadAd() } }
            return
        }
        guard ads.claim(.hint) else { return }
        rewardedInterstitialAd.present(from: nil) {
            AdLog.hint.log("earned")
            self.addCoins(1)
        }
    }

    func cancelPendingHint(reason: String) {
        guard waitingForHint else { return }
        AdLog.hint.log("cancelled", reason: reason)
        waitingForHint = false
    }

    func addCoins(_ amount: Int) { coins += amount }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { AdLog.hint.log("presenting") }
    func adDidRecordImpression(_ ad: FullScreenPresentingAd) { AdLog.hint.log("impression") }
    func adDidRecordClick(_ ad: FullScreenPresentingAd) {
        ads.recordClick()
        AdLog.hint.log("clicked")
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        AdLog.hint.log("present_failed", error: error)
        finish()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        AdLog.hint.log("dismissed")
        finish()
    }

    private func finish() {
        rewardedInterstitialAd = nil
        ads.finish(.hint)
        Task { await loadAd() }
    }
}
