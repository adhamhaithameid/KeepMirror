import AppKit
import AVFoundation
import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - MirrorToast

struct MirrorToast: Equatable {
    let text: String
    let symbol: String
    let file: URL?
}

// MARK: - MirrorController

@MainActor
final class MirrorController: ObservableObject {

    let settings: MirrorSettings
    let cameraManager: CameraManager

    /// Injected after construction by AppEnvironment so settings can drive hotkey changes.
    weak var hotkeyManager: GlobalHotkeyManager?

    private let windowManager: SettingsWindowManaging
    private let launchAtLoginManager: LaunchAtLoginManaging
    private let linkOpener: LinkOpening
    private var cancellables: Set<AnyCancellable> = []

    @Published var selectedTab: AppTab = .settings
    @Published private(set) var stats: UsageStats
    /// Short message shown over the mirror (saved photo, new achievement).
    @Published var toast: MirrorToast?

    // MARK: Init

    init(
        settings: MirrorSettings,
        cameraManager: CameraManager,
        windowManager: SettingsWindowManaging,
        launchAtLoginManager: LaunchAtLoginManaging,
        linkOpener: LinkOpening
    ) {
        self.settings = settings
        self.cameraManager = cameraManager
        self.windowManager = windowManager
        self.launchAtLoginManager = launchAtLoginManager
        self.linkOpener = linkOpener
        self.stats = UsageStats.load(from: settings.defaults)

        settings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        cameraManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Launch

    func handleLaunch() async {
        if settings.startAtLogin != launchAtLoginManager.isEnabled {
            launchAtLoginManager.isEnabled = settings.startAtLogin
        }
        seedDefaultDevicesIfNeeded()
        if !settings.hasCompletedOnboarding {
            openSettings(tab: .onboarding)
            return
        }

        _ = await cameraManager.requestCameraPermission()

        // Auto-enable mic check the first time mic permission is granted
        // (so users see the meter without manually finding the toggle)
        if !settings.hasAutoEnabledMic {
            let micGranted = await cameraManager.requestMicPermission()
            if micGranted {
                settings.micCheckEnabled  = true
                settings.hasAutoEnabledMic = true
            }
        }
    }

    func completeOnboarding() {
        settings.hasCompletedOnboarding = true
        selectedTab = .settings
    }

    private func seedDefaultDevicesIfNeeded() {
        cameraManager.enumerateDevices()
        if settings.selectedCameraID.isEmpty {
            settings.selectedCameraID = cameraManager.defaultCameraID()
        }
        if settings.selectedMicID.isEmpty {
            settings.selectedMicID = cameraManager.defaultMicID()
        }
    }

    // MARK: - Launch at login

    var startAtLoginEnabled: Bool {
        get { launchAtLoginManager.isEnabled }
        set {
            launchAtLoginManager.isEnabled = newValue
            settings.startAtLogin = newValue
            objectWillChange.send()
        }
    }

    // MARK: - Settings window

    func openSettings(tab: AppTab = .settings) {
        selectedTab = tab
        windowManager.show(selectedTab: tab)
    }

    // MARK: - Camera lifecycle

    func startCamera() {
        seedDefaultDevicesIfNeeded()
        cameraManager.startSession(
            cameraID: settings.selectedCameraID,
            flipped: settings.isFlipped,
            quality: settings.sessionQuality.avPreset
        )
    }

    /// Synchronous stop — blocks until session is fully off.
    func stopCamera() {
        cameraManager.stopSessionSync()
    }

    // MARK: - Stats

    func recordOpen() {
        record(.open)
    }

    private func record(_ event: UsageStats.Event) {
        let unlocked = stats.record(event)
        stats.save(to: settings.defaults)
        for achievement in unlocked {
            toast = MirrorToast(text: "Unlocked: \(achievement.title)", symbol: achievement.symbol, file: nil)
            if settings.notificationsEnabled {
                NotificationManager.shared.post(title: "Achievement unlocked",
                                                body: "\(achievement.title): \(achievement.detail)")
            }
        }
    }

    // MARK: - Photo capture

    /// - Parameter silent: never show the save panel (used by Shortcuts and Siri).
    @discardableResult
    func capturePhoto(silent: Bool = false) async -> URL? {
        let image: NSImage? = await withCheckedContinuation { continuation in
            cameraManager.capturePhoto { continuation.resume(returning: $0) }
        }
        guard let image else { return nil }

        if settings.photoSaveBookmark == nil && !silent {
            return await showSavePanelAndSave(image)
        }
        let dir = settings.resolvedPhotoSaveURL
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("mirror_\(filenameTimestamp()).\(settings.captureFormat.fileExtension)")
        return finishCapture(image, at: fileURL)
    }

    /// Waits for the camera to start and settle, then captures without any UI.
    func captureWhenReady() async -> URL? {
        for _ in 0..<50 where !cameraManager.isRunning {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard cameraManager.isRunning else { return nil }
        // Give auto-exposure a moment so the first frame is not black.
        try? await Task.sleep(nanoseconds: 800_000_000)
        return await capturePhoto(silent: true)
    }

    private func finishCapture(_ image: NSImage, at url: URL) -> URL? {
        guard writeImage(image, to: url) else {
            toast = MirrorToast(text: "Could not save photo", symbol: "exclamationmark.triangle.fill", file: nil)
            return nil
        }
        toast = MirrorToast(text: "Saved \(url.lastPathComponent)", symbol: "checkmark.circle.fill", file: url)
        postCaptureActions(image: image, savedTo: url)
        record(.photo)
        return url
    }

    /// Presents NSSavePanel. On confirmation, bookmarks the folder for future saves.
    private func showSavePanelAndSave(_ image: NSImage) async -> URL? {
        await withCheckedContinuation { (continuation: CheckedContinuation<URL?, Never>) in
            let panel = NSSavePanel()
            panel.title   = "Save Mirror Photo"
            panel.message = "Choose where to save this photo. KeepMirror will remember for next time."
            panel.nameFieldStringValue = "mirror_\(filenameTimestamp()).\(settings.captureFormat.fileExtension)"
            panel.canCreateDirectories = true
            panel.isExtensionHidden = false

            panel.begin { [weak self] response in
                guard let self, response == .OK, let url = panel.url else {
                    continuation.resume(returning: nil)
                    return
                }

                // Persist the chosen folder as a security-scoped bookmark
                let dir = url.deletingLastPathComponent()
                if let bm = try? dir.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                ) {
                    Task { @MainActor in self.settings.photoSaveBookmark = bm }
                }
                continuation.resume(returning: self.finishCapture(image, at: url))
            }
        }
    }

    // MARK: - Save helpers

    private func filenameTimestamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f.string(from: Date())
    }

    private func writeImage(_ image: NSImage, to url: URL) -> Bool {
        guard let tiff = image.tiffRepresentation,
              let rep  = NSBitmapImageRep(data: tiff) else { return false }
        let data: Data?
        switch settings.captureFormat {
        case .png:  data = rep.representation(using: .png,  properties: [:])
        case .jpeg: data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
        case .heif: data = encodeHEIF(rep: rep)
        }
        guard let data else { return false }
        return (try? data.write(to: url)) != nil
    }

    private func postCaptureActions(image: NSImage, savedTo url: URL) {
        if settings.copyToClipboard {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
        if settings.revealInFinder {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        if settings.notificationsEnabled {
            NotificationManager.shared.post(title: "Photo saved", body: url.lastPathComponent, file: url)
        }
    }


    // MARK: - HEIF encoding (CGImageDestination — true HEIC, falls back to JPEG)

    private func encodeHEIF(rep: NSBitmapImageRep) -> Data? {
        guard let cgImage = rep.cgImage else { return rep.representation(using: .jpeg, properties: [:]) }
        let buffer = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            buffer as CFMutableData,
            UTType.heic.identifier as CFString,
            1, nil
        ) else { return rep.representation(using: .jpeg, properties: [:]) }
        CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return rep.representation(using: .jpeg, properties: [:]) }
        return buffer as Data
    }

    // MARK: - Live reconfiguration

    func applyFlipChange() {
        cameraManager.setMirroring(flipped: settings.isFlipped)
    }

    func applyCameraChange() {
        guard cameraManager.isRunning else { return }
        cameraManager.switchCamera(
            to: settings.selectedCameraID,
            flipped: settings.isFlipped,
            quality: settings.sessionQuality.avPreset
        )
    }

    // MARK: - Links

    func open(_ link: ExternalLink) { linkOpener.open(link.url) }
}
