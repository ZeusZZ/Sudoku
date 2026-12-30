//
//  SudokuApp.swift
//  Sudoku
//
//  Created by zZ on 2025/9/29.
//

import GoogleMobileAds
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    let versionNumber = string(for: MobileAds.shared.versionNumber)
    AdLog.sdk.log("version=\(versionNumber), mode=test")

    return true
  }
}

@main
struct SudokuApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
