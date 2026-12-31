import AVFoundation
import AppKit
import Combine

// MARK: - CameraDevice / MicDevice

struct CameraDevice: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

struct MicDevice: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

// MARK: - CameraManager

/// Owns `AVCaptureSession`. NOT @MainActor.
/// All session ops run on `sessionQueue`. Published state is bridged to MainActor.
final class CameraManager: NSObject, ObservableObject, @unchecked Sendable {

    // MARK: Published (MainActor)

    @MainActor @Published private(set) var availableCameras: [CameraDevice] = []
    @MainActor @Published private(set) var availableMics:   [MicDevice]   = []
    @MainActor @Published private(set) var isRunning:       Bool           = false
    @MainActor @Published private(set) var permissionGranted:    Bool      = false
    @MainActor @Published private(set) var micPermissionGranted: Bool      = false

    // MARK: AV objects (sessionQueue only)

    nonisolated(unsafe) let session      = AVCaptureSession()
    let previewLayer: AVCaptureVideoPreviewLayer   // thread-safe for layer reads

    private let sessionQueue = DispatchQueue(
        label: "com.adhamhaithameid.keepmirror.session",
        qos: .userInitiated
    )

    private nonisolated(unsafe) var currentCameraInput:  AVCaptureDeviceInput?
    // Photo delegates kept alive until capture completes (max 10)
    private nonisolated(unsafe) var photoDelegates: [PhotoCaptureDelegate] = []
    private nonisolated(unsafe) let photoOutput = AVCapturePhotoOutput()

    private nonisolated(unsafe) var deviceObservers: [NSObjectProtocol] = []

    // MARK: Init

    override init() {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        super.init()
        enumerateDevices()
        observeDeviceChanges()
    }

    deinit {
        deviceObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Device enumeration

    func enumerateDevices() {
        let cameras = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .externalUnknown, .deskViewCamera],
            mediaType: .video, position: .unspecified
        ).devices.map { CameraDevice(id: $0.uniqueID, name: $0.localizedName) }

        let mics = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInMicrophone, .externalUnknown],
            mediaType: .audio, position: .unspecified
        ).devices.map { MicDevice(id: $0.uniqueID, name: $0.localizedName) }

        Task { @MainActor in
            self.availableCameras = cameras
            self.availableMics = mics
        }
    }

    private func observeDeviceChanges() {
        let center = NotificationCenter.default
        deviceObservers = [
            center.addObserver(forName: .AVCaptureDeviceWasConnected,    object: nil, queue: .main) { [weak self] _ in self?.enumerateDevices() },
            center.addObserver(forName: .AVCaptureDeviceWasDisconnected, object: nil, queue: .main) { [weak self] _ in self?.enumerateDevices() }
        ]
    }

    // MARK: - System defaults

    func defaultCameraID() -> String {
        if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) { return dev.uniqueID }
        if let dev = AVCaptureDevice.default(for: .video) { return dev.uniqueID }
        return AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .externalUnknown, .deskViewCamera],
                                                mediaType: .video, position: .unspecified).devices.first?.uniqueID ?? ""
    }

    func defaultMicID() -> String {
        if let dev = AVCaptureDevice.default(for: .audio) { return dev.uniqueID }
        return AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInMicrophone, .externalUnknown],
                                                mediaType: .audio, position: .unspecified).devices.first?.uniqueID ?? ""
    }

    // MARK: - Permissions

    func requestCameraPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            await MainActor.run { permissionGranted = true }; return true
        case .notDetermined:
            let ok = await AVCaptureDevice.requestAccess(for: .video)
            await MainActor.run { permissionGranted = ok }; return ok
        default:
            await MainActor.run { permissionGranted = false }; return false
        }
    }

    func requestMicPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            await MainActor.run { micPermissionGranted = true }; return true
        case .notDetermined:
            let ok = await AVCaptureDevice.requestAccess(for: .audio)
            await MainActor.run { micPermissionGranted = ok }; return ok
        default:
            await MainActor.run { micPermissionGranted = false }; return false
        }
    }

    // Re-check camera permission (poll after user returns from System Settings)
    func recheckCameraPermission() {
        let granted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        Task { @MainActor in self.permissionGranted = granted }
    }

    // Re-check mic permission (poll after user returns from System Settings)
    func recheckMicPermission() {
        let granted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        Task { @MainActor in self.micPermissionGranted = granted }
    }

    // MARK: - Session control

    /// Start the full session. Stops any running session first, then reconfigures.
    func startSession(cameraID: String, flipped: Bool, quality: AVCaptureSession.Preset) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
            self.configureSession(cameraID: cameraID, flipped: flipped, quality: quality)
            self.session.startRunning()
            Task { @MainActor in self.isRunning = true }
        }
    }

    /// Synchronous stop — blocks caller until session is fully stopped.
    /// Safe to call from main thread. Camera light turns off before returning.
    func stopSessionSync() {
        sessionQueue.sync { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
        Task { @MainActor in self.isRunning = false }
    }

    // MARK: - Configuration (sessionQueue only)

    private func configureSession(cameraID: String, flipped: Bool, quality: AVCaptureSession.Preset) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if session.canSetSessionPreset(quality) { session.sessionPreset = quality }

        // Clear all inputs and outputs completely
        session.inputs.forEach  { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        currentCameraInput = nil

        // ── Camera input ──────────────────────────────────────────────────
        let cam = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .externalUnknown, .deskViewCamera],
            mediaType: .video, position: .unspecified
        ).devices.first(where: { $0.uniqueID == cameraID })
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video)

        if let cam, let input = try? AVCaptureDeviceInput(device: cam),
           session.canAddInput(input) {
            session.addInput(input)
            currentCameraInput = input
        }

        // ── Photo output ──────────────────────────────────────────────────
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }

        // ── Mirroring ─────────────────────────────────────────────────────
        applyMirrorUnsafe(flipped: flipped)
    }

    private func applyMirrorUnsafe(flipped: Bool) {
        if let conn = previewLayer.connection, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = flipped
        }
        if let conn = photoOutput.connection(with: .video), conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = flipped
        }
    }

    // MARK: - Live reconfiguration

    func setMirroring(flipped: Bool) {
        sessionQueue.async { [weak self] in self?.applyMirrorUnsafe(flipped: flipped) }
    }

    func switchCamera(to cameraID: String, flipped: Bool, quality: AVCaptureSession.Preset) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            if let old = self.currentCameraInput { self.session.removeInput(old); self.currentCameraInput = nil }
            if let dev = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera, .externalUnknown, .deskViewCamera],
                mediaType: .video, position: .unspecified
            ).devices.first(where: { $0.uniqueID == cameraID }) ?? AVCaptureDevice.default(for: .video),
               let input = try? AVCaptureDeviceInput(device: dev),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.currentCameraInput = input
            }
            self.applyMirrorUnsafe(flipped: flipped)
            self.session.commitConfiguration()
        }
    }

    // MARK: - Photo capture

    func capturePhoto(completion: @escaping @Sendable (NSImage?) -> Void) {
        guard session.isRunning else { completion(nil); return }
        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        let delegate = PhotoCaptureDelegate { image in completion(image) }
        let ref = delegate
        delegate.onDone = { [weak self] in
            self?.photoDelegates.removeAll(where: { $0 === ref })
        }
        // Cap to 10 pending captures to avoid memory growth
        if photoDelegates.count > 10 { photoDelegates.removeFirst() }
        photoDelegates.append(delegate)
        photoOutput.capturePhoto(with: settings, delegate: delegate)
    }
}

// MARK: - PhotoCaptureDelegate

final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let completion: @Sendable (NSImage?) -> Void
    var onDone: (() -> Void)?
    init(completion: @escaping @Sendable (NSImage?) -> Void) { self.completion = completion }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let img = photo.fileDataRepresentation().flatMap { NSImage(data: $0) }
        let c = completion; let d = onDone
        DispatchQueue.main.async { c(img); d?() }
    }
}
