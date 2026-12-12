import CoreText
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Manrope, the same face as on Android. It is one variable file, so `.weight(...)` picks any weight.
enum AppFont {
    static let name = "Manrope"

    /// Makes the bundled file known to the system; the titles of the system bars take it too.
    static func register() {
        if let url = Bundle.main.url(forResource: "manrope", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        #if os(iOS)
        let inline = descriptor(size: 17, weight: 700), large = descriptor(size: 34, weight: 800)
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: UIFont(descriptor: inline, size: 17)]
        bar.largeTitleTextAttributes = [.font: UIFont(descriptor: large, size: 34)]
        #endif
    }

    #if os(iOS)
    private static func descriptor(size: CGFloat, weight: Int) -> UIFontDescriptor {
        // 0x77676874 is the "wght" variation axis.
        UIFontDescriptor(fontAttributes: [.name: name, kCTFontVariationAttribute as UIFontDescriptor.AttributeName: [0x77676874: weight]])
    }
    #endif

    /// The system's sizes for each text style, so Dynamic Type keeps working.
    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }
}

extension Font {
    static func app(_ style: TextStyle) -> Font {
        let font = Font.custom(AppFont.name, size: AppFont.size(style), relativeTo: style)
        return style == .headline ? font.weight(.semibold) : font.weight(.medium)
    }

    /// A fixed size, for big amounts and drawings that must not grow.
    static func app(size: CGFloat, weight: Weight = .medium) -> Font {
        .custom(AppFont.name, fixedSize: size).weight(weight)
    }
}
