import SwiftUI

struct CategoryPill: View {
    let title: String
    let isSelected: Bool
    let palette: OnyxPalette
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? palette.primary : palette.surface)
                .foregroundColor(isSelected ? .black : palette.ivory)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(isSelected ? palette.primary : palette.border, lineWidth: 1))
        }
    }
}

struct EmptyStateBox: View {
    let title: String
    let palette: OnyxPalette

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "film.stack")
                .font(.system(size: 38))
                .foregroundColor(palette.muted)
            Text(title)
                .font(.headline)
                .foregroundColor(palette.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ServerErrorRetryView: View {
    let message: String
    let palette: OnyxPalette
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40))
                .foregroundColor(palette.danger)
            Text(message)
                .font(.headline)
                .foregroundColor(palette.ivory)
                .multilineTextAlignment(.center)
            Button(action: onRetry) {
                Text("إعادة المحاولة")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(palette.primary)
                    .foregroundColor(.black)
                    .clipShape(Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
