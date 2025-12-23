//
//  Assets.swift
//  SimpleTvProgrammeApp
//
//  Created by Paweł Czerwiński on 31/12/2025.
//

import SwiftUI

// TODO: Auto generate

enum AppColorUiKit {
    static let hexFFFFFF = UIColor(
        red: CGFloat(UInt8(0xFF)) / CGFloat(255.0),
        green: CGFloat(UInt8(0xFF)) / CGFloat(255.0),
        blue: CGFloat(UInt8(0xFF)) / CGFloat(255.0),
        alpha: 1.0
    )
    
    static let hexD8D8DF = UIColor(
        red: CGFloat(UInt8(0xD8)) / CGFloat(255.0),
        green: CGFloat(UInt8(0xD8)) / CGFloat(255.0),
        blue: CGFloat(UInt8(0xDF)) / CGFloat(255.0),
        alpha: 1.0
    )
    
    static let hex363649 = UIColor(
        red: CGFloat(UInt8(0x36)) / CGFloat(255.0),
        green: CGFloat(UInt8(0x36)) / CGFloat(255.0),
        blue: CGFloat(UInt8(0x49)) / CGFloat(255.0),
        alpha: 1.0
    )
    
    static let hex020215 = UIColor(
        red: CGFloat(UInt8(0x02)) / CGFloat(255.0),
        green: CGFloat(UInt8(0x02)) / CGFloat(255.0),
        blue: CGFloat(UInt8(0x15)) / CGFloat(255.0),
        alpha: 1.0
    )
}

enum AppColor {
    static let hexFFFFFF = Color(AppColorUiKit.hexFFFFFF)
    static let hexD8D8DF = Color(AppColorUiKit.hexD8D8DF)
    static let hex363649 = Color(AppColorUiKit.hex363649)
    static let hex020215 = Color(AppColorUiKit.hex020215)
}

enum AppImageUiKit {
    static let ic_clock = UIImage(named: "ic_clock")!
}

enum AppImage {
    static let ic_clok = Image("ic_clock")
}
