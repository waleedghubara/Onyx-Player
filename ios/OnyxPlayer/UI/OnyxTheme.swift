import SwiftUI

struct OnyxPalette {
    let primary: Color
    let accent: Color
    let background: Color
    let surface: Color
    let surfaceElevated: Color
    let ivory: Color
    let muted: Color
    let border: Color
    let danger: Color

    static func from(brand: TenantBrandConfig?) -> OnyxPalette {
        let primary = Color(hex: brand?.theme.primaryColor) ?? Color(hex: "#C9A96E")!
        let accent = Color(hex: brand?.theme.accentColor) ?? Color(hex: "#E2C48D")!
        let background = Color(hex: brand?.theme.bgColor) ?? Color(hex: "#0A0A0B")!
        return OnyxPalette(
            primary: primary,
            accent: accent,
            background: background,
            surface: Color(hex: "#141416")!,
            surfaceElevated: Color(hex: "#1F1F22")!,
            ivory: Color(hex: "#F5F0E6")!,
            muted: Color(hex: "#A8A196")!,
            border: Color(hex: "#33302B")!,
            danger: Color(hex: "#E5484D")!
        )
    }
}

extension Color {
    init?(hex: String?) {
        guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let cleaned = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

struct BrandLogoView: View {
    let brand: TenantBrandConfig?
    let palette: OnyxPalette
    var size: CGFloat = 68

    var body: some View {
        VStack(spacing: 10) {
            if let logoStr = brand?.logoUrl, let url = URL(string: logoStr), !logoStr.isEmpty {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(width: size, height: size)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    default:
                        fallbackEmblem
                    }
                }
            } else {
                fallbackEmblem
            }

            Text(brand?.displayName.isEmpty == false ? brand!.displayName : "Onyx Player")
                .font(.title2.bold())
                .foregroundColor(palette.ivory)
        }
    }

    private var fallbackEmblem: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(palette.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(palette.primary.opacity(0.65), lineWidth: 1.5)
                )
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundColor(palette.primary)
        }
        .frame(width: size, height: size)
    }
}
