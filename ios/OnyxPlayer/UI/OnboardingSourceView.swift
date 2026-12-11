import SwiftUI

struct OnboardingSourceView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @State private var serverCodeInput = ""
    @State private var isCheckingCode = false
    @State private var usernameInput = ""
    @State private var passwordInput = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 32)

                BrandLogoView(brand: appState.configStore.config?.tenant, palette: palette, size: 78)

                Text(appState.configStore.activeTenantCode == nil
                     ? "أدخل كود السيرفر للمتابعة"
                     : "سجّل الدخول بحسابك")
                    .font(.subheadline)
                    .foregroundColor(palette.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(spacing: 14) {
                    if let activeCode = appState.configStore.activeTenantCode {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("السيرفر المختار")
                                    .font(.caption)
                                    .foregroundColor(palette.muted)
                                Text("\(appState.configStore.config?.tenant?.displayName ?? activeCode) (\(activeCode))")
                                    .font(.headline)
                                    .foregroundColor(palette.ivory)
                            }
                            Spacer()
                            Button("تغيير السيرفر") {
                                appState.disconnectSource()
                                usernameInput = ""
                                passwordInput = ""
                                errorMessage = nil
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.surfaceElevated)
                            .foregroundColor(palette.primary)
                            .clipShape(Capsule())
                        }
                        .padding(12)
                        .background(palette.background)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        OnyxTextField(title: "اسم المستخدم", placeholder: "Username", text: $usernameInput, palette: palette)
                        OnyxSecureField(title: "كلمة المرور", placeholder: "Password", text: $passwordInput, palette: palette)

                        Button {
                            Task { await submitLogin(code: activeCode) }
                        } label: {
                            buttonLabel("دخول", loading: isSubmitting)
                        }
                        .disabled(isSubmitting)
                    } else {
                        OnyxTextField(title: "كود السيرفر", placeholder: "أدخل كود السيرفر", text: $serverCodeInput, palette: palette)

                        Button {
                            Task { await verifyCode() }
                        } label: {
                            buttonLabel("متابعة", loading: isCheckingCode)
                        }
                        .disabled(isCheckingCode)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundColor(palette.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(20)
                .background(palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(palette.border, lineWidth: 1))

                HStack(spacing: 18) {
                    Link("سياسة الخصوصية", destination: AppConfig.privacyURL)
                    Text("·").foregroundColor(palette.muted)
                    Link("شروط الاستخدام", destination: AppConfig.termsURL)
                }
                .font(.caption)
                .foregroundColor(palette.muted)
                .padding(.top, 8)
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func buttonLabel(_ title: String, loading: Bool) -> some View {
        HStack(spacing: 8) {
            if loading {
                ProgressView().tint(.black)
            }
            Text(loading ? "جاري التحقق..." : title)
                .font(.headline.bold())
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(palette.primary)
        .foregroundColor(.black)
        .clipShape(Capsule())
    }

    private func verifyCode() async {
        errorMessage = nil
        isCheckingCode = true
        let result = await appState.configStore.selectTenantCode(serverCodeInput)
        isCheckingCode = false
        if case .failure(let err) = result {
            errorMessage = err.messageAr
        }
    }

    private func submitLogin(code: String) async {
        let u = usernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = passwordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !p.isEmpty else {
            errorMessage = "يرجى إدخال اسم المستخدم وكلمة المرور"
            return
        }
        errorMessage = nil
        isSubmitting = true
        errorMessage = await appState.connectServerCodeAccount(tenantCode: code, username: u, password: p)
        isSubmitting = false
    }
}

private struct OnyxTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let palette: OnyxPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(palette.muted)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .keyboardType(.asciiCapable)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(palette.background)
                .foregroundColor(palette.ivory)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1))
        }
    }
}

private struct OnyxSecureField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let palette: OnyxPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(palette.muted)
            SecureField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(palette.background)
                .foregroundColor(palette.ivory)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1))
        }
    }
}
