//
//  SwiftUI_bullshit.swift
//  SimpleTvProgrammeApp
//
//  Created by Paweł Czerwiński on 06/01/2026.
//

import SwiftUI


// Label - ensure number of lines

extension View {
    // For iOS 16 just use lineLimit(limit, reservesSpace: true)
    func forceLinesNumber(_ limit: Int, iOS15fontFallback: Font) -> some View {
        if #available(iOS 16.0, *) {
            return self.lineLimit(limit, reservesSpace: true)
        } else {
            return self.lineLimit(limit)
                .frame(height: CGFloat(limit) * iOS15fontFallback.lineHeight)
        }
    }
}

fileprivate extension Font {
    @available(iOS, introduced: 15.0, obsoleted: 16.0, message: "This was introduced only to make hack for iOS 15")
    var lineHeight: CGFloat {
        return UIFontMetrics.default.scaledFont(for: UIFont.preferredFont(from: self)).lineHeight
    }
}

fileprivate extension UIFont {
    @available(iOS, introduced: 15.0, obsoleted: 16.0, message: "This was introduced only to make hack for iOS 15")
    static func preferredFont(from font: Font) -> UIFont {
        switch font {
        case .largeTitle: return UIFont.preferredFont(forTextStyle: .largeTitle)
        case .title: return UIFont.preferredFont(forTextStyle: .title1)
        case .title2: return UIFont.preferredFont(forTextStyle: .title2)
        case .title3: return UIFont.preferredFont(forTextStyle: .title3)
        case .headline: return UIFont.preferredFont(forTextStyle: .headline)
        case .subheadline: return UIFont.preferredFont(forTextStyle: .subheadline)
        case .callout: return UIFont.preferredFont(forTextStyle: .callout)
        case .caption: return UIFont.preferredFont(forTextStyle: .caption1)
        case .caption2: return UIFont.preferredFont(forTextStyle: .caption2)
        case .footnote: return UIFont.preferredFont(forTextStyle: .footnote)
        default: return UIFont.systemFont(ofSize: UIFont.systemFontSize)
        }
    }
}


// Interface scalling

extension DynamicTypeSize {
    var scaleFactor: CGFloat {
        switch self {
        case .xSmall: return 0.85
        case .small: return 0.9
        case .medium: return 0.95
        case .large: return 1.0
        case .xLarge: return 1.05
        case .xxLarge: return 1.1
        case .xxxLarge: return 1.15
        case .accessibility1: return 1.25
        case .accessibility2: return 1.4
        case .accessibility3: return 1.6
        case .accessibility4: return 1.8
        case .accessibility5: return 2.0
        @unknown default: return 1.0
        }
    }
}
