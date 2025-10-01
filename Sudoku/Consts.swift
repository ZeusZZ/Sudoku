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
