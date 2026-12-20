import AppKit
import CoreText

/// Registers the fonts bundled in Contents/Resources/Fonts for this process
/// only (no install into the user's font folder).
public enum BundledFonts {
    @MainActor public static func register(bundle: Bundle = .main) -> [String] {
        guard let dir = bundle.resourceURL?.appending(path: "Fonts"),
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        let fonts = urls.filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
        CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true, nil)
        return fonts.map(\.lastPathComponent)
    }

    @MainActor public static func body(size: CGFloat) -> NSFont? {
        NSFont(name: "Host Grotesk", size: size) ?? NSFontManager.shared.font(withFamily: "Host Grotesk", traits: [], weight: 5, size: size)
    }
}
