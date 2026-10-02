import SwiftUI

enum ReaderTheme: String, CaseIterable, Identifiable {
    case obsidian, onyx, eclipse, abyss, carbon, soot, blackPearl, void
    case dusk, slate, ocean, forest, cocoa, charcoal, night
    case ink, midnight, graphite, plum, aubergine, moss, espresso, aurora, ember
    case tide, fjord, nebula, velvet, burgundy, copper, pine, moonlight
    case paper, linen, sand
    var id: Self { self }
    var title: String { self == .blackPearl ? "Black Pearl" : rawValue.capitalized }

    enum Family: String, CaseIterable, Identifiable {
        case black = "Black gradients", dark = "Dark", light = "Light"
        var id: Self { self }
    }
    enum Finish { case plain, glow, grain }

    static func resolved(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? .charcoal
    }
    var family: Family {
        switch self {
        case .obsidian, .onyx, .eclipse, .abyss, .carbon, .soot, .blackPearl, .void: .black
        case .paper, .linen, .sand: .light
        default: .dark
        }
    }
    var isDark: Bool { family != .light }
    var cssColorScheme: String { "only \(isDark ? "dark" : "light")" }
    var finish: Finish {
        switch self {
        case .obsidian, .onyx, .eclipse, .abyss, .carbon, .soot, .blackPearl, .void,
             .ocean, .midnight, .plum, .aurora, .ember,
             .tide, .fjord, .nebula, .velvet, .burgundy, .copper, .pine, .moonlight: .glow
        case .graphite, .espresso: .grain
        default: .plain
        }
    }
    var glowCenter: UnitPoint {
        switch self {
        case .nebula, .velvet, .moonlight, .eclipse, .blackPearl: .topTrailing
        case .tide, .fjord, .abyss, .void: .bottomTrailing
        case .burgundy, .copper, .pine, .onyx, .soot: .bottomLeading
        default: .topLeading
        }
    }
    var finishDescription: String {
        switch finish {
        case .plain: "Solid background"
        case .glow: "Soft gradient glow"
        case .grain: "Fine paper texture"
        }
    }

    var background: Color {
        switch self {
        case .obsidian: Color(red: 0.025, green: 0.028, blue: 0.035)
        case .onyx: Color(red: 0.030, green: 0.028, blue: 0.025)
        case .eclipse: Color(red: 0.030, green: 0.025, blue: 0.040)
        case .abyss: Color(red: 0.018, green: 0.030, blue: 0.040)
        case .carbon: Color(red: 0.025, green: 0.025, blue: 0.025)
        case .soot: Color(red: 0.040, green: 0.025, blue: 0.020)
        case .blackPearl: Color(red: 0.020, green: 0.035, blue: 0.032)
        case .void: Color(red: 0.015, green: 0.018, blue: 0.025)
        case .paper: Color(red: 0.97, green: 0.96, blue: 0.92)
        case .linen: Color(red: 0.91, green: 0.88, blue: 0.82)
        case .sand: Color(red: 0.85, green: 0.80, blue: 0.70)
        case .dusk: Color(red: 0.15, green: 0.16, blue: 0.20)
        case .slate: Color(red: 0.19, green: 0.22, blue: 0.25)
        case .ocean: Color(red: 0.10, green: 0.18, blue: 0.22)
        case .forest: Color(red: 0.12, green: 0.19, blue: 0.16)
        case .cocoa: Color(red: 0.21, green: 0.16, blue: 0.13)
        case .charcoal: Color(red: 0.15, green: 0.15, blue: 0.14)
        case .night: Color(red: 0.055, green: 0.058, blue: 0.068)
        case .ink: Color(red: 0.08, green: 0.10, blue: 0.13)
        case .midnight: Color(red: 0.07, green: 0.10, blue: 0.19)
        case .graphite: Color(red: 0.17, green: 0.18, blue: 0.19)
        case .plum: Color(red: 0.19, green: 0.13, blue: 0.19)
        case .aubergine: Color(red: 0.12, green: 0.085, blue: 0.14)
        case .moss: Color(red: 0.16, green: 0.18, blue: 0.11)
        case .espresso: Color(red: 0.14, green: 0.105, blue: 0.08)
        case .aurora: Color(red: 0.08, green: 0.14, blue: 0.17)
        case .ember: Color(red: 0.18, green: 0.105, blue: 0.09)
        case .tide: Color(red: 0.055, green: 0.12, blue: 0.15)
        case .fjord: Color(red: 0.09, green: 0.13, blue: 0.19)
        case .nebula: Color(red: 0.10, green: 0.08, blue: 0.18)
        case .velvet: Color(red: 0.14, green: 0.08, blue: 0.14)
        case .burgundy: Color(red: 0.16, green: 0.075, blue: 0.10)
        case .copper: Color(red: 0.13, green: 0.095, blue: 0.07)
        case .pine: Color(red: 0.065, green: 0.12, blue: 0.10)
        case .moonlight: Color(red: 0.10, green: 0.12, blue: 0.16)
        }
    }
    // Every effect interpolates between these two bounded colors in sRGB.
    var backgroundDetail: Color {
        switch self {
        case .obsidian: Color(red: 0.10, green: 0.115, blue: 0.15)
        case .onyx: Color(red: 0.14, green: 0.125, blue: 0.10)
        case .eclipse: Color(red: 0.13, green: 0.09, blue: 0.16)
        case .abyss: Color(red: 0.06, green: 0.12, blue: 0.16)
        case .carbon: Color(red: 0.13, green: 0.13, blue: 0.13)
        case .soot: Color(red: 0.16, green: 0.09, blue: 0.065)
        case .blackPearl: Color(red: 0.07, green: 0.14, blue: 0.12)
        case .void: Color(red: 0.055, green: 0.07, blue: 0.12)
        case .ocean: Color(red: 0.14, green: 0.23, blue: 0.28)
        case .midnight: Color(red: 0.14, green: 0.18, blue: 0.30)
        case .plum: Color(red: 0.27, green: 0.18, blue: 0.27)
        case .aurora: Color(red: 0.14, green: 0.24, blue: 0.22)
        case .ember: Color(red: 0.29, green: 0.18, blue: 0.12)
        case .graphite: Color(red: 0.20, green: 0.21, blue: 0.22)
        case .espresso: Color(red: 0.18, green: 0.14, blue: 0.11)
        case .tide: Color(red: 0.10, green: 0.23, blue: 0.25)
        case .fjord: Color(red: 0.18, green: 0.22, blue: 0.30)
        case .nebula: Color(red: 0.22, green: 0.16, blue: 0.31)
        case .velvet: Color(red: 0.27, green: 0.16, blue: 0.24)
        case .burgundy: Color(red: 0.29, green: 0.14, blue: 0.17)
        case .copper: Color(red: 0.28, green: 0.20, blue: 0.13)
        case .pine: Color(red: 0.15, green: 0.23, blue: 0.17)
        case .moonlight: Color(red: 0.21, green: 0.22, blue: 0.27)
        default: background
        }
    }
    var foreground: Color {
        switch self {
        case .obsidian, .abyss, .carbon, .void: Color(red: 0.80, green: 0.82, blue: 0.84)
        case .onyx, .soot: Color(red: 0.84, green: 0.80, blue: 0.74)
        case .eclipse: Color(red: 0.83, green: 0.79, blue: 0.84)
        case .blackPearl: Color(red: 0.78, green: 0.83, blue: 0.80)
        case .paper, .linen, .sand: Color(red: 0.16, green: 0.15, blue: 0.13)
        case .slate, .ocean, .ink, .midnight, .tide, .fjord, .moonlight: Color(red: 0.85, green: 0.89, blue: 0.90)
        case .forest, .moss, .aurora, .pine: Color(red: 0.86, green: 0.90, blue: 0.85)
        case .cocoa, .charcoal, .espresso, .ember, .copper: Color(red: 0.91, green: 0.87, blue: 0.80)
        case .plum, .aubergine, .nebula, .velvet, .burgundy: Color(red: 0.91, green: 0.86, blue: 0.90)
        case .dusk, .night, .graphite: Color(red: 0.90, green: 0.90, blue: 0.88)
        }
    }
    var secondaryForeground: Color { foreground.opacity(0.78) }
    var favoriteForeground: Color {
        isDark ? Color(red: 0.95, green: 0.79, blue: 0.30)
            : Color(red: 0.34, green: 0.23, blue: 0.01)
    }
    var highlightBackground: Color { Color(red: 0.83, green: 0.72, blue: 0.40) }
    var highlightForeground: Color { Color(red: 0.16, green: 0.13, blue: 0.07) }
    var controlSurface: Color { foreground.opacity(0.09) }
    var controlBorder: Color { foreground.opacity(0.24) }
}

struct ReaderBackground: View {
    let theme: ReaderTheme

    var body: some View {
        GeometryReader { geometry in
            theme.background
            if theme.finish == .glow {
                RadialGradient(colors: [theme.backgroundDetail, theme.background],
                               center: theme.glowCenter, startRadius: 0,
                               endRadius: max(geometry.size.width, geometry.size.height) * 0.95)
            } else if theme.finish == .grain {
                Canvas { context, size in
                    // Fixed spatial hashing keeps the grain still while reading and resizing.
                    for y in stride(from: 0, to: Int(size.height), by: 3) {
                        for x in stride(from: 0, to: Int(size.width), by: 3) {
                            let hash = (x &* 73_856_093) ^ (y &* 19_349_663)
                            if hash % 5 == 0 {
                                let opacity = Double(abs(hash % 7) + 3) / 10
                                context.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)),
                                             with: .color(theme.backgroundDetail.opacity(opacity)))
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ReaderTypeface: RawRepresentable, Identifiable, Hashable {
    static let systemSerif = ReaderTypeface(rawValue: "systemSerif")
    static let systemSans = ReaderTypeface(rawValue: "systemSans")
    static let newYork = ReaderTypeface(rawValue: "newYork")
    static let charter = ReaderTypeface(rawValue: "charter")
    static let athelas = ReaderTypeface(rawValue: "athelas")

    let rawValue: String
    var id: String { rawValue }

    init(rawValue: String) {
        self.rawValue = rawValue.isEmpty ? Self.systemSerif.rawValue : rawValue
    }

    var title: String {
        switch rawValue {
        case Self.systemSerif.rawValue: "System Serif"
        case Self.systemSans.rawValue: "System Sans"
        case Self.newYork.rawValue: "New York"
        case Self.charter.rawValue: "Charter"
        case Self.athelas.rawValue: "Athelas"
        default: rawValue
        }
    }

    var fontName: String? {
        switch rawValue {
        case Self.systemSerif.rawValue, Self.systemSans.rawValue: nil
        case Self.newYork.rawValue: "New York"
        case Self.charter.rawValue: "Charter"
        case Self.athelas.rawValue: "Athelas"
        default: rawValue
        }
    }

    var cssFontStack: String {
        switch rawValue {
        case Self.systemSerif.rawValue:
            "ui-serif, \"New York\", \"Geeza Pro\", \"Noto Naskh Arabic\", Georgia, serif"
        case Self.systemSans.rawValue:
            "-apple-system, BlinkMacSystemFont, \"SF Arabic\", \"Geeza Pro\", sans-serif"
        default:
            "\"\(Self.escapeCSSFontName(fontName ?? title))\", \"SF Arabic\", \"Geeza Pro\", \"Noto Naskh Arabic\", sans-serif"
        }
    }

    @MainActor
    static var installedOptions: [ReaderTypeface] {
        let families = NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") && !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map(ReaderTypeface.init(rawValue:))
        return [systemSerif, systemSans] + families
    }

    @MainActor
    func nsFont(size: Double) -> NSFont {
        switch rawValue {
        case Self.systemSerif.rawValue:
            return NSFont(name: "New York", size: size)
                ?? NSFont(name: "Times New Roman", size: size)
                ?? NSFont.systemFont(ofSize: size)
        case Self.systemSans.rawValue:
            return NSFont.systemFont(ofSize: size)
        default:
            let family = fontName ?? title
            return NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
                ?? NSFont(name: family, size: size)
                ?? NSFont.systemFont(ofSize: size)
        }
    }

    @MainActor
    func font(size: Double) -> Font {
        Font(nsFont(size: size))
    }

    private static func escapeCSSFontName(_ name: String) -> String {
        name.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
