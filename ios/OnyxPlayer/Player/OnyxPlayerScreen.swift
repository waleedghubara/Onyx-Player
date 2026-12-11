import AVFoundation
import AVKit
import MobileVLCKit
import SwiftUI

struct AirPlayRoutePickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.activeTintColor = UIColor(red: 0.788, green: 0.663, blue: 0.431, alpha: 1)
        picker.tintColor = UIColor.white
        picker.prioritizesVideoDevices = true
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct OnyxPlayerScreen: View {
    let request: PlaybackRequest
    let palette: OnyxPalette
    let onProgress: (Double, Double) -> Void
    let onClose: () -> Void

    @State private var candidateIndex: Int = 0
    @State private var forceVLC: Bool = false
    @State private var errorMessage: String?

    private var currentURL: URL? {
        guard candidateIndex >= 0, candidateIndex < request.candidateURLs.count else { return nil }
        return request.candidateURLs[candidateIndex]
    }

    private func shouldUseVLCFirst(for url: URL) -> Bool {
        if forceVLC { return true }
        let ext = url.pathExtension.lowercased()
        let vlcFirstExtensions: Set<String> = ["mkv", "avi", "flv", "wmv", "ts", "divx", "rmvb"]
        return vlcFirstExtensions.contains(ext)
    }

    private func handleAVPlayerFailure() {
        if !forceVLC, let url = currentURL, url.pathExtension.lowercased() != "ts" {
            forceVLC = true
            return
        }
        advanceCandidate()
    }

    private func advanceCandidate() {
        let next = candidateIndex + 1
        if next < request.candidateURLs.count {
            forceVLC = false
            candidateIndex = next
        } else {
            errorMessage = "تعذر الاتصال بالسيرفر"
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let errorMessage {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 42))
                        .foregroundColor(palette.primary)
                    Text(errorMessage)
                        .font(.headline)
                        .foregroundColor(.white)
                    Button("إغلاق", action: onClose)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 10)
                        .background(palette.primary)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let url = currentURL {
                if shouldUseVLCFirst(for: url) {
                    VLCPlayerView(
                        url: url,
                        title: request.title,
                        isLive: request.kind == .live,
                        startPositionSeconds: request.startPositionSeconds,
                        palette: palette,
                        onProgress: onProgress,
                        onClose: onClose,
                        onError: advanceCandidate
                    )
                    .id("vlc_\(candidateIndex)")
                    .ignoresSafeArea()
                } else {
                    AVPlayerContainerView(
                        url: url,
                        startPositionSeconds: request.startPositionSeconds,
                        onProgress: onProgress,
                        onClose: onClose,
                        onFailure: handleAVPlayerFailure
                    )
                    .id("av_\(candidateIndex)")
                    .ignoresSafeArea()
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
    }
}

private final class NativeAVPlayerVC: AVPlayerViewController {
    var onUserDismiss: (() -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed {
            onUserDismiss?()
        }
    }
}

private final class AVPlayerHostViewController: UIViewController, AVPlayerViewControllerDelegate {
    var url: URL?
    var startPositionSeconds: Double = 0
    var onProgress: ((Double, Double) -> Void)?
    var onClose: (() -> Void)?
    var onFailure: (() -> Void)?

    private var didPresent = false
    private var statusObservation: NSKeyValueObservation?
    private var failedObserver: NSObjectProtocol?
    private var timeObserver: Any?
    private weak var boundPlayer: AVPlayer?
    private weak var presentedAVVC: NativeAVPlayerVC?
    private var didTriggerFailure = false
    private var didInitialSeek = false
    private var isPictureInPictureActive = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didPresent, let url else { return }
        didPresent = true

        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.allowsExternalPlayback = true
        boundPlayer = player

        let avVC = NativeAVPlayerVC()
        avVC.player = player
        avVC.delegate = self
        avVC.allowsPictureInPicturePlayback = true
        avVC.canStartPictureInPictureAutomaticallyFromInline = true
        avVC.entersFullScreenWhenPlaybackBegins = false
        avVC.exitsFullScreenWhenPlaybackEnds = false
        avVC.showsPlaybackControls = true
        avVC.modalPresentationStyle = .fullScreen
        avVC.onUserDismiss = { [weak self] in
            guard let self, !self.isPictureInPictureActive else { return }
            self.reportCurrentProgress()
            self.cleanup()
            self.onClose?()
        }
        presentedAVVC = avVC

        observe(item: item, player: player)
        present(avVC, animated: false) {
            player.play()
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if (isBeingDismissed || isMovingFromParent) && !isPictureInPictureActive {
            cleanup()
        }
    }

    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
        isPictureInPictureActive = true
    }

    func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
        isPictureInPictureActive = true
    }

    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
        isPictureInPictureActive = false
        if presentedAVVC?.presentingViewController == nil {
            reportCurrentProgress()
            cleanup()
            onClose?()
        }
    }

    func playerViewController(
        _ playerViewController: AVPlayerViewController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        if playerViewController.presentingViewController == nil {
            present(playerViewController, animated: true) {
                completionHandler(true)
            }
        } else {
            completionHandler(true)
        }
    }

    private func observe(item: AVPlayerItem, player: AVPlayer) {
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if observedItem.status == .readyToPlay && !self.didInitialSeek && self.startPositionSeconds > 5 {
                    self.didInitialSeek = true
                    let target = CMTime(seconds: self.startPositionSeconds, preferredTimescale: 600)
                    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
                } else if observedItem.status == .failed {
                    self.triggerFailureOnce()
                }
            }
        }
        failedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.triggerFailureOnce()
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 5, preferredTimescale: 1),
            queue: .main
        ) { [weak self] _ in
            self?.reportCurrentProgress()
        }
    }

    private func reportCurrentProgress() {
        guard let player = boundPlayer, let item = player.currentItem else { return }
        let pos = player.currentTime().seconds
        let dur = item.duration.seconds
        if pos.isFinite && dur.isFinite && dur > 0 {
            onProgress?(pos, dur)
        }
    }

    private func triggerFailureOnce() {
        guard !didTriggerFailure else { return }
        didTriggerFailure = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.cleanup()
            if let avVC = self.presentedAVVC, avVC.presentingViewController != nil {
                avVC.onUserDismiss = nil
                avVC.dismiss(animated: false) {
                    self.onFailure?()
                }
            } else {
                self.onFailure?()
            }
        }
    }

    func cleanup() {
        statusObservation?.invalidate()
        statusObservation = nil
        if let failedObserver {
            NotificationCenter.default.removeObserver(failedObserver)
            self.failedObserver = nil
        }
        if let timeObserver, let boundPlayer {
            boundPlayer.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        boundPlayer?.pause()
    }
}

private struct AVPlayerContainerView: UIViewControllerRepresentable {
    let url: URL
    let startPositionSeconds: Double
    let onProgress: (Double, Double) -> Void
    let onClose: () -> Void
    let onFailure: () -> Void

    func makeUIViewController(context: Context) -> AVPlayerHostViewController {
        let host = AVPlayerHostViewController()
        host.url = url
        host.startPositionSeconds = startPositionSeconds
        host.onProgress = onProgress
        host.onClose = onClose
        host.onFailure = onFailure
        return host
    }

    func updateUIViewController(_ uiViewController: AVPlayerHostViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerHostViewController, coordinator: ()) {
        uiViewController.cleanup()
    }
}

private final class VLCSurfaceModel: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let player = VLCMediaPlayer()

    @Published var isPlaying = true
    @Published var isBuffering = true
    @Published var position: Float = 0
    @Published var currentTimeText = "00:00"
    @Published var durationText = "--:--"
    @Published var hasDuration = false
    @Published var audioTracks: [(index: Int32, name: String)] = []
    @Published var subtitleTracks: [(index: Int32, name: String)] = []
    @Published var selectedAudioIndex: Int32 = -1
    @Published var selectedSubtitleIndex: Int32 = -1

    private var onError: (() -> Void)?
    private var onProgress: ((Double, Double) -> Void)?
    private var startPositionSeconds: Double = 0
    private var didInitialSeek = false
    private var currentURL: URL?
    private var lastProgressSentAt: TimeInterval = 0

    override init() {
        super.init()
        player.delegate = self
    }

    func start(
        url: URL,
        startPositionSeconds: Double,
        onProgress: @escaping (Double, Double) -> Void,
        onError: @escaping () -> Void
    ) {
        self.onError = onError
        self.onProgress = onProgress
        self.startPositionSeconds = startPositionSeconds
        guard currentURL != url else { return }
        currentURL = url
        didInitialSeek = false
        player.stop()
        let media = VLCMedia(url: url)
        media.addOption(":network-caching=1500")
        player.media = media
        player.play()
        isPlaying = true
        isBuffering = true
    }

    func togglePlayPause() {
        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    func seek(to fraction: Float) {
        player.position = max(0, min(1, fraction))
    }

    func skipBy(seconds: Double) {
        guard let totalMs = player.media?.length.intValue, totalMs > 0 else { return }
        let currentSec = Double(player.time.intValue) / 1000.0
        let totalSec = Double(totalMs) / 1000.0
        let targetFraction = Float(max(0, min(totalSec - 1, currentSec + seconds)) / totalSec)
        player.position = targetFraction
    }

    func selectAudio(index: Int32) {
        player.currentAudioTrackIndex = index
        selectedAudioIndex = index
    }

    func selectSubtitle(index: Int32) {
        player.currentVideoSubTitleIndex = index
        selectedSubtitleIndex = index
    }

    func flushProgress() {
        let durMs = player.media?.length.intValue ?? 0
        let posMs = player.time.intValue
        if durMs > 0 && posMs > 0 {
            onProgress?(Double(posMs) / 1000.0, Double(durMs) / 1000.0)
        }
    }

    func stop() {
        flushProgress()
        player.delegate = nil
        player.stop()
    }

    func mediaPlayerStateChanged(_ aNotification: Notification) {
        DispatchQueue.main.async {
            switch self.player.state {
            case .buffering, .opening:
                self.isBuffering = true
            case .playing:
                self.isBuffering = false
                self.isPlaying = true
                self.refreshTracks()
                if !self.didInitialSeek && self.startPositionSeconds > 5,
                   let totalMs = self.player.media?.length.intValue, totalMs > 0 {
                    self.didInitialSeek = true
                    self.player.position = Float(min(0.94, self.startPositionSeconds / (Double(totalMs) / 1000.0)))
                }
            case .paused:
                self.isBuffering = false
                self.isPlaying = false
            case .error:
                self.isBuffering = false
                self.onError?()
            default:
                break
            }
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification) {
        DispatchQueue.main.async {
            self.isBuffering = false
            self.position = self.player.position
            self.currentTimeText = self.player.time.stringValue
            let total = self.player.media?.length
            if let total, total.intValue > 0 {
                self.hasDuration = true
                self.durationText = total.stringValue
                if !self.didInitialSeek && self.startPositionSeconds > 5 {
                    self.didInitialSeek = true
                    self.player.position = Float(min(0.94, self.startPositionSeconds / (Double(total.intValue) / 1000.0)))
                }
                let now = Date().timeIntervalSince1970
                if now - self.lastProgressSentAt >= 5 {
                    self.lastProgressSentAt = now
                    self.flushProgress()
                }
            }
            if self.audioTracks.isEmpty && self.subtitleTracks.isEmpty {
                self.refreshTracks()
            }
        }
    }

    private func refreshTracks() {
        if let names = player.audioTrackNames as? [String],
           let indexes = player.audioTrackIndexes as? [NSNumber] {
            audioTracks = zip(indexes, names).map { ($0.int32Value, $1) }
            selectedAudioIndex = player.currentAudioTrackIndex
        }
        if let names = player.videoSubTitlesNames as? [String],
           let indexes = player.videoSubTitlesIndexes as? [NSNumber] {
            subtitleTracks = zip(indexes, names).map { ($0.int32Value, $1) }
            selectedSubtitleIndex = player.currentVideoSubTitleIndex
        }
    }
}

private struct VLCVideoSurfaceRepresentable: UIViewRepresentable {
    let model: VLCSurfaceModel
    let url: URL
    let startPositionSeconds: Double
    let onProgress: (Double, Double) -> Void
    let onError: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        model.player.drawable = view
        model.start(url: url, startPositionSeconds: startPositionSeconds, onProgress: onProgress, onError: onError)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        model.player.drawable = uiView
        model.start(url: url, startPositionSeconds: startPositionSeconds, onProgress: onProgress, onError: onError)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {}
}

private struct VLCPlayerView: View {
    let url: URL
    let title: String
    let isLive: Bool
    let startPositionSeconds: Double
    let palette: OnyxPalette
    let onProgress: (Double, Double) -> Void
    let onClose: () -> Void
    let onError: () -> Void

    @StateObject private var model = VLCSurfaceModel()
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?

    private func scheduleAutoHide() {
        hideTask?.cancel()
        guard showControls else { return }
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls = false
                    }
                }
            }
        }
    }

    var body: some View {
        ZStack {
            VLCVideoSurfaceRepresentable(
                model: model,
                url: url,
                startPositionSeconds: startPositionSeconds,
                onProgress: onProgress,
                onError: onError
            )
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls.toggle()
                }
                scheduleAutoHide()
            }

            if model.isBuffering {
                ProgressView()
                    .tint(palette.primary)
                    .scaleEffect(1.4)
            }

            if showControls {
                VStack {
                    HStack(spacing: 12) {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.body.bold())
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(.black.opacity(0.65))
                                .clipShape(Circle())
                        }

                        Text(title)
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Spacer()

                        if !model.audioTracks.isEmpty {
                            Menu {
                                ForEach(model.audioTracks, id: \.index) { track in
                                    Button {
                                        model.selectAudio(index: track.index)
                                        scheduleAutoHide()
                                    } label: {
                                        if track.index == model.selectedAudioIndex {
                                            Label(track.name, systemImage: "checkmark")
                                        } else {
                                            Text(track.name)
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(.black.opacity(0.65))
                                    .clipShape(Circle())
                            }
                        }

                        if !model.subtitleTracks.isEmpty {
                            Menu {
                                ForEach(model.subtitleTracks, id: \.index) { sub in
                                    Button {
                                        model.selectSubtitle(index: sub.index)
                                        scheduleAutoHide()
                                    } label: {
                                        if sub.index == model.selectedSubtitleIndex {
                                            Label(sub.name, systemImage: "checkmark")
                                        } else {
                                            Text(sub.name)
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "captions.bubble.fill")
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(.black.opacity(0.65))
                                    .clipShape(Circle())
                            }
                        }

                        AirPlayRoutePickerView()
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.65))
                            .clipShape(Circle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Spacer()

                    HStack(spacing: 32) {
                        if !isLive && model.hasDuration {
                            Button {
                                model.skipBy(seconds: -10)
                                scheduleAutoHide()
                            } label: {
                                Image(systemName: "gobackward.10")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                    .frame(width: 52, height: 52)
                                    .background(.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                        }

                        Button {
                            model.togglePlayPause()
                            scheduleAutoHide()
                        } label: {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title.bold())
                                .foregroundColor(.black)
                                .frame(width: 64, height: 64)
                                .background(palette.primary)
                                .clipShape(Circle())
                        }

                        if !isLive && model.hasDuration {
                            Button {
                                model.skipBy(seconds: 10)
                                scheduleAutoHide()
                            } label: {
                                Image(systemName: "goforward.10")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                    .frame(width: 52, height: 52)
                                    .background(.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                        }
                    }

                    Spacer()

                    if model.hasDuration {
                        VStack(spacing: 4) {
                            Slider(
                                value: Binding(
                                    get: { Double(model.position) },
                                    set: {
                                        model.seek(to: Float($0))
                                        scheduleAutoHide()
                                    }
                                ),
                                in: 0...1
                            )
                            .tint(palette.primary)

                            HStack {
                                Text(model.currentTimeText)
                                Spacer()
                                Text(model.durationText)
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.85))
                        }
                        .padding(14)
                        .background(.black.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
        }
        .onAppear {
            scheduleAutoHide()
        }
        .onDisappear {
            hideTask?.cancel()
            model.stop()
        }
    }
}
