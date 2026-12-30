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
    let start = Date()
    var updating = true
    AdLog.ump.log("checking")
    do {
      try await info.requestConsentInfoUpdate(with: RequestParameters())
      updating = false
      AdLog.ump.log("updated", since: start)
      if info.consentStatus == .required {
        AdLog.ump.log("form_required")
        willPresent()
      }
      try await ConsentForm.loadAndPresentIfRequired(from: nil)
    } catch {
      AdLog.ump.log(updating ? "update_failed" : "form_failed", since: start, error: error)
    }
    // A previous session's consent can still be valid after an update failure.
    let status: String
    switch info.consentStatus {
    case .required: status = "required"
    case .notRequired: status = "not_required"
    case .obtained: status = "obtained"
    default: status = "unknown"
    }
    let result = info.canRequestAds ? "allowed" : "blocked"
    AdLog.ump.log("\(result), status=\(status), canRequestAds=\(info.canRequestAds)", since: start)
  }

  /// Helper method to call the UMP SDK method to present the privacy options form.
  @MainActor func presentPrivacyOptionsForm() async throws {
    // [START present_privacy_options_form]
    try await ConsentForm.presentPrivacyOptionsForm(from: nil)
    // [END present_privacy_options_form]
  }
}
