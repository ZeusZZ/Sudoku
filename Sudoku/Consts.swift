//
//  Consts.swift
//  Sudoku
//
//  Created by zZ on 2025/9/30.
//

import UIKit

func designFontSize(_ size: CGFloat) -> CGFloat {
    let fontSize: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? size * 2 : size
    return fontSize
}

struct Consts {
    static let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        ?? ProcessInfo.processInfo.processName
    static var screenScale: CGFloat { UIScreen.main.scale }
    static var screenBounds: CGRect { UIScreen.main.bounds }
    static var screenSize: CGSize { screenBounds.size }
    static var screenWidth: CGFloat { screenSize.width }
    static var screenHeight: CGFloat { screenSize.height }
    static let screenLongSide = max(screenWidth, screenHeight)
    static let screenShortSide = min(screenWidth, screenHeight)
    static let isPad = UIDevice().userInterfaceIdiom == .pad
    static let isPhone = UIDevice().userInterfaceIdiom == .phone
}

extension String {
    var tr: String {
        NSLocalizedString(self, comment: "")
    }
}
