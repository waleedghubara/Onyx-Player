import SwiftUI

struct SettingsView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    var body: some View {
        List {
            Section("السيرفر") {
                HStack {
                    Text("السيرفر المتصل")
                        .foregroundColor(palette.muted)
                    Spacer()
                    Text(appState.currentSourceDisplayLabel)
                        .foregroundColor(palette.ivory)
                        .lineLimit(1)
                }
                .listRowBackground(palette.surface)

                Button {
                    Task { await appState.loadCategories() }
                } label: {
                    Label("تحديث الأقسام والمكتبة", systemImage: "arrow.clockwise")
                        .foregroundColor(palette.primary)
                }
                .listRowBackground(palette.surface)

                Button(role: .destructive) {
                    appState.disconnectSource()
                } label: {
                    Label("تغيير السيرفر", systemImage: "rectangle.portrait.and.arrow.right")
                        .foregroundColor(palette.danger)
                }
                .listRowBackground(palette.surface)
            }

            Section("حول المشغّل") {
                HStack {
                    Text("الإصدار")
                        .foregroundColor(palette.muted)
                    Spacer()
                    Text(AppConfig.appVersion)
                        .foregroundColor(palette.ivory)
                }
                .listRowBackground(palette.surface)

                NavigationLink {
                    OpenSourceLicensesView(palette: palette)
                } label: {
                    Label("تراخيص مفتوحة المصدر", systemImage: "doc.badge.gearshape")
                        .foregroundColor(palette.ivory)
                }
                .listRowBackground(palette.surface)

                Link(destination: AppConfig.privacyURL) {
                    Label("سياسة الخصوصية", systemImage: "hand.raised")
                        .foregroundColor(palette.ivory)
                }
                .listRowBackground(palette.surface)

                Link(destination: AppConfig.termsURL) {
                    Label("شروط الاستخدام", systemImage: "doc.text")
                        .foregroundColor(palette.ivory)
                }
                .listRowBackground(palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("الإعدادات")
    }
}

private struct OpenSourceLicensesView: View {
    let palette: OnyxPalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                LicenseCard(
                    name: "MobileVLCKit (LGPL-2.1)",
                    owner: "VideoLAN",
                    summary: "يُستخدم MobileVLCKit كإطار عمل ديناميكي (Dynamic XCFramework) لتشغيل صيغ الفيديو والصوت الإضافية مثل MKV وAVI وAC3 بموجب رخصة GNU Lesser General Public License v2.1 (LGPL-2.1).",
                    sourceURL: URL(string: "https://code.videolan.org/videolan/VLCKit")!,
                    palette: palette
                )

                LicenseCard(
                    name: "FFmpeg / libvlc (LGPL-2.1)",
                    owner: "FFmpeg & VideoLAN Contributors",
                    summary: "مكتبات فك الترميز المضمّنة ضمن حزمة MobileVLCKit مرخّصة بموجب LGPL-2.1 مع إتاحة إعادة ربط المكتبة الديناميكية ومصدرها الرسمي عبر مستودع VideoLAN.",
                    sourceURL: URL(string: "https://www.videolan.org/vlc/libvlc.html")!,
                    palette: palette
                )
            }
            .padding(16)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("تراخيص مفتوحة المصدر")
    }
}

private struct LicenseCard: View {
    let name: String
    let owner: String
    let summary: String
    let sourceURL: URL
    let palette: OnyxPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.headline)
                .foregroundColor(palette.primary)
            Text(owner)
                .font(.caption.weight(.semibold))
                .foregroundColor(palette.muted)
            Text(summary)
                .font(.footnote)
                .foregroundColor(palette.ivory)
            Link("الكود المصدري والرخصة الرسمية", destination: sourceURL)
                .font(.caption.bold())
                .foregroundColor(palette.accent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
    }
}
