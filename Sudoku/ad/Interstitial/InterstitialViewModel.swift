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
final class InterstitialViewModel: NSObject, ObservableObject, FullScreenContentDelegate {
    private let ads = AdCoordinator.shared
    private var interstitialAd: InterstitialAd?
    private var isLoading = false

    func loadAd() async {
        guard ads.canLoad, !isLoading, interstitialAd == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            #if DEBUG
            let id = "ca-app-pub-3940256099942544/4411468910"
            #else
            let id = "ca-app-pub-7085395428398047/1662745969"
            #endif
            interstitialAd = try await InterstitialAd.load(with: id, request: Request())
            interstitialAd?.fullScreenContentDelegate = self
        } catch {
            print("[Interstitial] load failed: \(error.localizedDescription)")
        }
    }

    func showAd() {
        guard let interstitialAd else {
            Task { await loadAd() }
            return
        }
        guard ads.claim(.interstitial) else { return }
        interstitialAd.present(from: nil)
    }

    func adDidRecordClick(_ ad: FullScreenPresentingAd) { ads.recordClick() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("[Interstitial] presentation failed: \(error.localizedDescription)")
        finish()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish() }

    private func finish() {
        interstitialAd = nil
        ads.finish(.interstitial)
        Task { await loadAd() }
    }
}
