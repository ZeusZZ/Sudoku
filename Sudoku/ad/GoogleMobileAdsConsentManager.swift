//
//  Copyright 2023 Google LLC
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

import Foundation
import UserMessagingPlatform

/// The Google Mobile Ads SDK provides the User Messaging Platform (Google's
/// IAB Certified consent management platform) as one solution to capture
/// consent for users in GDPR impacted countries. This is an example and
/// you can choose another consent management platform to capture consent.

@MainActor
class GoogleMobileAdsConsentManager: NSObject {
  static let shared = GoogleMobileAdsConsentManager()

  var canRequestAds: Bool {
    return ConsentInformation.shared.canRequestAds
  }

  var isPrivacyOptionsRequired: Bool {
    return ConsentInformation.shared.privacyOptionsRequirementStatus == .required
  }

  func gatherConsent(willPresent: () -> Void) async {
    let info = ConsentInformation.shared
    do {
      try await info.requestConsentInfoUpdate(with: RequestParameters())
      if info.consentStatus == .required { willPresent() }
      try await ConsentForm.loadAndPresentIfRequired(from: nil)
    } catch {
      // The coordinator still checks canRequestAds for consent from a previous session.
      print("[Consent] \(error.localizedDescription)")
    }
  }

  /// Helper method to call the UMP SDK method to present the privacy options form.
  @MainActor func presentPrivacyOptionsForm() async throws {
    // [START present_privacy_options_form]
    try await ConsentForm.presentPrivacyOptionsForm(from: nil)
    // [END present_privacy_options_form]
  }
}
