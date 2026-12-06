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

// [START load_ad]
import GoogleMobileAds

class RewardedInterstitialViewModel: NSObject, ObservableObject,
                                     FullScreenContentDelegate
{
    @Published var coins = 0
    @Published var isLoading = false
    @Published var autoShow = false
    private var rewardedInterstitialAd: RewardedInterstitialAd?
    
    func loadAd() async {
        do {
            Task { @MainActor in
                isLoading = true
            }
#if DEBUG
            let id = "ca-app-pub-3940256099942544/6978759866" // test
#else
            let id = "ca-app-pub-7085395428398047/3533571693"
#endif
            rewardedInterstitialAd = try await RewardedInterstitialAd.load(
                with: id, request: Request())
            // [START set_the_delegate]
            rewardedInterstitialAd?.fullScreenContentDelegate = self
            // [END set_the_delegate]
            Task { @MainActor in
                isLoading = false
                if autoShow {
                    showAd()
                }
            }
        } catch {
            Task { @MainActor in
                isLoading = false
            }
            print(
                "Failed to load rewarded interstitial ad with error: \(error.localizedDescription)")
        }
    }
    // [END load_ad]
    
    var needLoadAd: Bool {
        rewardedInterstitialAd == nil && !isLoading
    }
    
    // [START show_ad]
    func canShowAd() -> Bool {
        if rewardedInterstitialAd != nil {
            return true
        }
        if !isLoading {
            Task {
                await loadAd()
            }
        }
        return false
    }
    
    func showAd() {
        guard let rewardedInterstitialAd = rewardedInterstitialAd else {
            return print("Ad wasn't ready.")
        }

        rewardedInterstitialAd.present(from: nil) {
            let reward = rewardedInterstitialAd.adReward
            print("Reward amount: \(reward.amount)")
            self.addCoins(1)
//            self.addCoins(reward.amount.intValue)
        }
        autoShow = false
        self.rewardedInterstitialAd = nil
    }
    // [END show_ad]
    
    func addCoins(_ amount: Int) {
        coins = amount
    }
    
    // MARK: - GADFullScreenContentDelegate methods
    
    // [START ad_events]
    func adDidRecordImpression(_ ad: FullScreenPresentingAd) {
        print("\(#function) called")
    }
    
    func adDidRecordClick(_ ad: FullScreenPresentingAd) {
        print("\(#function) called")
    }
    
    func ad(
        _ ad: FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: Error
    ) {
        print("\(#function) called")
        rewardedInterstitialAd = nil
    }
    
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("\(#function) called")
    }
    
    func adWillDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("\(#function) called")
    }
    
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("\(#function) called")
        // Clear the rewarded interstitial ad.
        rewardedInterstitialAd = nil
        Task {
            await loadAd()
        }
    }
    // [END ad_events]
}
