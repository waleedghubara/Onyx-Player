import AVFoundation
import SwiftUI

@main
struct OnyxPlayerApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            RootContentView(appState: appState)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        appState.startTelemetry()
                        Task {
                            await appState.configStore.refreshCurrentTenant()
                            await appState.recheckSessionIfNeeded()
                        }
                    } else if phase == .background {
                        appState.telemetry.stopHeartbeat()
                    }
                }
                .onAppear {
                    appState.startTelemetry()
                }
        }
    }
}

private struct RootContentView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var configStore: RemoteConfigStore

    init(appState: AppState) {
        self.appState = appState
        self._configStore = ObservedObject(wrappedValue: appState.configStore)
    }

    var body: some View {
        let palette = OnyxPalette.from(brand: configStore.config?.tenant)

        Group {
            if let inactiveMsg = configStore.inactiveMessage {
                TenantInactiveGateView(
                    message: inactiveMsg,
                    palette: palette,
                    onRetry: {
                        Task { await configStore.refreshCurrentTenant() }
                    },
                    onSwitchServer: {
                        appState.disconnectSource()
                    }
                )
            } else if configStore.config?.maintenance.on == true {
                MaintenanceGateView(
                    message: configStore.config?.maintenance.message ?? "",
                    palette: palette,
                    onRetry: {
                        Task { await configStore.refreshCurrentTenant() }
                    }
                )
            } else if let expiredMsg = appState.accountExpiredMessage {
                AccountExpiredGateView(
                    message: expiredMsg,
                    palette: palette,
                    onRelogin: {
                        appState.dismissExpiredGateToLogin()
                    }
                )
            } else if !appState.isAuthenticated {
                OnboardingSourceView(appState: appState, palette: palette)
            } else {
                MainShellView(appState: appState, palette: palette)
            }
        }
        .fullScreenCover(item: $appState.activePlayback) { playback in
            OnyxPlayerScreen(
                request: playback,
                palette: palette,
                onProgress: { pos, dur in
                    appState.recordPlaybackProgress(seed: playback.resumeSeed, positionSeconds: pos, durationSeconds: dur)
                },
                onClose: {
                    appState.activePlayback = nil
                }
            )
            .environment(\.layoutDirection, .rightToLeft)
        }
    }
}
