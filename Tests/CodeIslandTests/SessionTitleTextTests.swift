import XCTest
import SwiftUI
import CoreText
@testable import CodeIsland

@MainActor
final class SessionTitleTextTests: XCTestCase {
    func testPlainAndGlyphPrefixedTitles() {
        for title in ["", "my-feature", "#my-title", "1st attempt"] {
            XCTAssertFalse(sessionTitleHasLeadingGlyph(title), title)
        }
        for title in ["\u{E702} git", "\u{F0279} list", "\u{F8FF}end", "\u{F0000}sup", "\u{100000}sup",
                      "🚀 launch", "❤️ task", "👨‍💻 dev", "#️⃣ number", "©️ copy"] {
            XCTAssertTrue(sessionTitleHasLeadingGlyph(title), title)
        }
    }

    func testHashPrefixOnlyPrecedesPlainTitles() {
        XCTAssertEqual(String(sessionTitleAttributedString("my-feature", size: 13, hashPrefix: true).characters), "#my-feature")
        XCTAssertEqual(String(sessionTitleAttributedString("my-feature", size: 13).characters), "my-feature")
        for title in ["\u{E702} git", "\u{F0279} list", "🚀 go", "#️⃣ tag", "👨‍💻 code"] {
            XCTAssertEqual(String(sessionTitleAttributedString(title, size: 13, hashPrefix: true).characters), title)
        }
    }

    func testBundledFontCoversBothPrivateUsePlanes() throws {
        let url = try XCTUnwrap(Bundle.appModule.url(
            forResource: "SymbolsNerdFont-Regular", withExtension: "ttf", subdirectory: "Resources"
        ) ?? Bundle.appModule.url(forResource: "SymbolsNerdFont-Regular", withExtension: "ttf"))
        let descriptors = try XCTUnwrap(CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])
        let font = CTFontCreateWithFontDescriptor(try XCTUnwrap(descriptors.first), 14, nil)
        let intendedFont = Font(font)
        XCTAssertTrue((CTFontCopyPostScriptName(font) as String).contains("SymbolsNF"))
        for title in ["\u{E702}", "\u{F0279}"] {
            let characters = Array(title.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
            XCTAssertTrue(glyphs.contains { $0 != 0 }, "Missing glyph for \(title)")
            let attributed = sessionTitleAttributedString(title, size: 14)
            XCTAssertEqual(attributed[AttributeScopes.SwiftUIAttributes.FontAttribute.self], intendedFont)
        }
    }

    func testMixedTitleKeepsTheNormalTextFontAndStylesTheGlyphs() {
        let value = sessionTitleAttributedString("a\u{E702}b🚀c\u{F0279}d", size: 14)
        let runs = Array(value.runs)
        XCTAssertEqual(runs.map { String(value[$0.range].characters) }, ["a", "\u{E702}", "b", "🚀", "c", "\u{F0279}", "d"])
        guard runs.count == 7 else { return }
        for index in runs.indices {
            if index.isMultiple(of: 2) {
                XCTAssertNil(value[runs[index].range][AttributeScopes.SwiftUIAttributes.FontAttribute.self], "Text must inherit the surrounding monospaced font")
            } else {
                XCTAssertNotNil(value[runs[index].range][AttributeScopes.SwiftUIAttributes.FontAttribute.self], "Glyph must keep its own font")
            }
        }
        XCTAssertEqual(value[runs[3].range][AttributeScopes.SwiftUIAttributes.FontAttribute.self], Font.system(size: 14))
    }

    func testTitleViewKeepsCallerColour() throws {
        let red = try XCTUnwrap(OffscreenRender.rasterize(
            SessionTitleText(title: "\u{E702}", fontSize: 24, color: .red)
                .frame(width: 48, height: 40)
                .background(Color.black)
        ))
        let blue = try XCTUnwrap(OffscreenRender.rasterize(
            SessionTitleText(title: "\u{E702}", fontSize: 24, color: .blue)
                .frame(width: 48, height: 40)
                .background(Color.black)
        ))
        XCTAssertNotEqual(try pixelBytes(red), try pixelBytes(blue), "The glyph must use the caller's colour")
        let blank = try XCTUnwrap(OffscreenRender.rasterize(Color.black.frame(width: 48, height: 40)))
        XCTAssertNotEqual(try pixelBytes(red), try pixelBytes(blank), "The glyph must draw visible pixels")
    }

    private func pixelBytes(_ image: CGImage) throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Data(bytes: try XCTUnwrap(context.data), count: image.width * image.height * 4)
    }
}
