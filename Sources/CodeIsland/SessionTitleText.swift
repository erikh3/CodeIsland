import SwiftUI
import CoreText

/// The bundled font is loaded from its file rather than a user-installed copy.
private let symbolsDescriptor: CTFontDescriptor? = {
    guard let url = Bundle.appModule.url(
        forResource: "SymbolsNerdFont-Regular", withExtension: "ttf", subdirectory: "Resources"
    ) ?? Bundle.appModule.url(forResource: "SymbolsNerdFont-Regular", withExtension: "ttf"),
    let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else {
        return nil
    }
    return descriptors.first
}()

private enum SessionTitleGlyphKind {
    case symbol, emoji, text
}

private func glyphKind(of character: Character) -> SessionTitleGlyphKind {
    guard let first = character.unicodeScalars.first else { return .text }
    let value = first.value
    if (0xE000...0xF8FF).contains(value)
        || (0xF0000...0xFFFFD).contains(value)
        || (0x100000...0x10FFFD).contains(value) {
        return .symbol
    }
    let scalars = character.unicodeScalars
    if scalars.count == 1 && first.properties.isEmojiPresentation { return .emoji }
    if scalars.count > 1 && scalars.contains(where: { [0xFE0F, 0x200D, 0x20E3].contains($0.value) }) {
        return .emoji
    }
    return .text
}

func sessionTitleHasLeadingGlyph(_ title: String) -> Bool {
    title.first.map { glyphKind(of: $0) != .text } ?? false
}

/// Assign fonts only to glyph runs. The surrounding Text supplies the colour
/// and monospaced font, so it remains compatible with SwiftUI's layout cache.
func sessionTitleAttributedString(_ title: String, size: CGFloat, hashPrefix: Bool = false) -> AttributedString {
    let text = hashPrefix && !sessionTitleHasLeadingGlyph(title) ? "#\(title)" : title
    var result = AttributedString(text)
    var symbols: Font?
    let emoji = Font.system(size: size)
    var start = text.startIndex
    while start < text.endIndex {
        let kind = glyphKind(of: text[start])
        var end = text.index(after: start)
        while end < text.endIndex && glyphKind(of: text[end]) == kind {
            end = text.index(after: end)
        }
        if kind != .text,
           let lower = AttributedString.Index(start, within: result),
           let upper = AttributedString.Index(end, within: result) {
            switch kind {
            case .symbol:
                if symbols == nil, let descriptor = symbolsDescriptor {
                    symbols = Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
                }
                if let symbols { result[lower..<upper].swiftUI.font = symbols }
            case .emoji:
                result[lower..<upper].swiftUI.font = emoji
            case .text:
                break
            }
        }
        start = end
    }
    return result
}

struct SessionTitleText: View {
    let title: String
    let fontSize: CGFloat
    var weight: Font.Weight = .bold
    var color: Color = Palette.ink(1)
    var hashPrefix = false

    var body: some View {
        Text(sessionTitleAttributedString(title, size: fontSize, hashPrefix: hashPrefix))
            .font(.system(size: fontSize, weight: weight, design: .monospaced))
            .foregroundStyle(color)
    }
}
