import SwiftUI
import AppKit

public struct EditorialPalette {
    public let mode: ReaderThemeMode
    public let isDark: Bool
    public let canvas: Color
    public let surface: Color
    public let elevated: Color
    public let sidebarBg: Color
    public let inkPrimary: Color
    public let inkSecondary: Color
    public let inkMuted: Color
    public let hairline: Color
    public let accent: Color
    public let accentSoft: Color
    public let danger: Color
    public let success: Color
    public let heatmapLevels: [Color] // 5 levels (0..4)

    public static func forMode(_ mode: ReaderThemeMode) -> EditorialPalette {
        switch mode {
        case .warmPaper:
            return EditorialPalette(
                mode: mode,
                isDark: false,
                canvas: Color(hex: 0xFAF8F4),
                surface: Color(hex: 0xFFFFFF),
                elevated: Color(hex: 0xF2EEE6),
                sidebarBg: Color(hex: 0xF4F1EA),
                inkPrimary: Color(hex: 0x181715),
                inkSecondary: Color(hex: 0x625E56),
                inkMuted: Color(hex: 0x989288),
                hairline: Color(hex: 0xE8E3D9),
                accent: Color(hex: 0xB8502C),
                accentSoft: Color(hex: 0xB8502C).opacity(0.11),
                danger: Color(hex: 0xC43B2B),
                success: Color(hex: 0x267A4B),
                heatmapLevels: [
                    Color(hex: 0xECE8DF),
                    Color(hex: 0xCFEAD8),
                    Color(hex: 0x7FC99B),
                    Color(hex: 0x3A9A65),
                    Color(hex: 0x1B6E43)
                ]
            )
        case .pureAlabaster:
            return EditorialPalette(
                mode: mode,
                isDark: false,
                canvas: Color(hex: 0xFFFFFF),
                surface: Color(hex: 0xF8F9FA),
                elevated: Color(hex: 0xEFF1F4),
                sidebarBg: Color(hex: 0xF5F6F8),
                inkPrimary: Color(hex: 0x111315),
                inkSecondary: Color(hex: 0x5B6068),
                inkMuted: Color(hex: 0x8F959F),
                hairline: Color(hex: 0xE6E8EC),
                accent: Color(hex: 0x0F62FE),
                accentSoft: Color(hex: 0x0F62FE).opacity(0.10),
                danger: Color(hex: 0xD92D20),
                success: Color(hex: 0x16794B),
                heatmapLevels: [
                    Color(hex: 0xEBEDF0),
                    Color(hex: 0x9BE9A8),
                    Color(hex: 0x40C463),
                    Color(hex: 0x30A14E),
                    Color(hex: 0x216E39)
                ]
            )
        case .sepiaDusk:
            return EditorialPalette(
                mode: mode,
                isDark: false,
                canvas: Color(hex: 0xF4ECD8),
                surface: Color(hex: 0xEFE5CC),
                elevated: Color(hex: 0xE6DAC0),
                sidebarBg: Color(hex: 0xEBE1C8),
                inkPrimary: Color(hex: 0x3B2F23),
                inkSecondary: Color(hex: 0x6F5E4B),
                inkMuted: Color(hex: 0x998874),
                hairline: Color(hex: 0xDDD0B5),
                accent: Color(hex: 0x9C4A22),
                accentSoft: Color(hex: 0x9C4A22).opacity(0.12),
                danger: Color(hex: 0xB43628),
                success: Color(hex: 0x2E6D43),
                heatmapLevels: [
                    Color(hex: 0xE4D8BE),
                    Color(hex: 0xCFE0BF),
                    Color(hex: 0x84B67A),
                    Color(hex: 0x458650),
                    Color(hex: 0x235A34)
                ]
            )
        case .obsidianOLED:
            return EditorialPalette(
                mode: mode,
                isDark: true,
                canvas: Color(hex: 0x0D0E10),
                surface: Color(hex: 0x16181C),
                elevated: Color(hex: 0x1F2228),
                sidebarBg: Color(hex: 0x121316),
                inkPrimary: Color(hex: 0xECEAE4),
                inkSecondary: Color(hex: 0x9E9B93),
                inkMuted: Color(hex: 0x6B6964),
                hairline: Color(hex: 0x272A31),
                accent: Color(hex: 0xE07A54),
                accentSoft: Color(hex: 0xE07A54).opacity(0.16),
                danger: Color(hex: 0xF06A5B),
                success: Color(hex: 0x39B86A),
                heatmapLevels: [
                    Color(hex: 0x1C2026),
                    Color(hex: 0x0E4429),
                    Color(hex: 0x006D32),
                    Color(hex: 0x26A641),
                    Color(hex: 0x39D353)
                ]
            )
        }
    }

    public func heatmapColor(for seconds: Int) -> Color {
        if seconds <= 0 { return heatmapLevels[0] }
        if seconds < 300 { return heatmapLevels[1] }      // < 5m
        if seconds < 900 { return heatmapLevels[2] }      // 5–15m
        if seconds < 2400 { return heatmapLevels[3] }     // 15–40m
        return heatmapLevels[4]                           // 40m+
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

public enum EditorialTypography {
    public static func readerFont(family: ReaderFontFamily, size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch family {
        case .serif:
            return .system(size: size, weight: weight, design: .serif)
        case .sans:
            return .system(size: size, weight: weight, design: .default)
        case .mono:
            return .system(size: size - 1, weight: weight, design: .monospaced)
        }
    }

    public static func swiftWeight(for value: Int) -> Font.Weight {
        switch value {
        case ...349: return .light
        case 350...449: return .regular
        case 450...549: return .medium
        case 550...649: return .semibold
        default: return .bold
        }
    }

    public static func unreadWeight(for value: Int) -> Font.Weight {
        swiftWeight(for: min(800, value + 200))
    }

    public static func headlineFont(family: ReaderFontFamily = .serif, size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        readerFont(family: family, size: size, weight: weight)
    }

    public static func uiFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

public struct EditorialBadge: View {
    let text: String
    let fg: Color
    let bg: Color

    public init(_ text: String, fg: Color, bg: Color) {
        self.text = text
        self.fg = fg
        self.bg = bg
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }
}
