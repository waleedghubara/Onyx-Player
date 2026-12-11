import SwiftUI

struct MaintenanceGateView: View {
    let message: String
    let palette: OnyxPalette
    let onRetry: () -> Void

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 46))
                    .foregroundColor(palette.primary)
                Text("صيانة مؤقتة")
                    .font(.title.bold())
                    .foregroundColor(palette.ivory)
                Text(message.isEmpty ? "السيرفر تحت الصيانة المؤقتة، حاول بعد قليل." : message)
                    .font(.body)
                    .foregroundColor(palette.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Button(action: onRetry) {
                    Text("إعادة المحاولة")
                        .fontWeight(.bold)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(palette.primary)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                }
            }
            .padding(28)
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(palette.border, lineWidth: 1))
            .padding(24)
        }
    }
}

struct TenantInactiveGateView: View {
    let message: String
    let palette: OnyxPalette
    let onRetry: () -> Void
    let onSwitchServer: () -> Void

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 46))
                    .foregroundColor(palette.danger)
                Text("السيرفر غير فعّال")
                    .font(.title.bold())
                    .foregroundColor(palette.ivory)
                Text(message.isEmpty ? "السيرفر غير فعّال حالياً أو انتهى اشتراكه." : message)
                    .font(.body)
                    .foregroundColor(palette.muted)
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Button(action: onRetry) {
                        Text("إعادة المحاولة")
                            .fontWeight(.bold)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(palette.primary)
                            .foregroundColor(.black)
                            .clipShape(Capsule())
                    }
                    Button(action: onSwitchServer) {
                        Text("تغيير السيرفر")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(palette.surfaceElevated)
                            .foregroundColor(palette.ivory)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(28)
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(palette.danger.opacity(0.4), lineWidth: 1))
            .padding(24)
        }
    }
}

struct AccountExpiredGateView: View {
    let message: String
    let palette: OnyxPalette
    let onRelogin: () -> Void

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 46))
                    .foregroundColor(palette.primary)
                Text("انتهت صلاحية الحساب")
                    .font(.title2.bold())
                    .foregroundColor(palette.ivory)
                Text(message.isEmpty ? "انتهت صلاحية هذا الحساب أو تغيّرت بيانات الدخول." : message)
                    .font(.body)
                    .foregroundColor(palette.muted)
                    .multilineTextAlignment(.center)
                Button(action: onRelogin) {
                    Text("تسجيل الدخول من جديد")
                        .fontWeight(.bold)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(palette.primary)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                }
            }
            .padding(28)
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(palette.border, lineWidth: 1))
            .padding(24)
        }
    }
}
