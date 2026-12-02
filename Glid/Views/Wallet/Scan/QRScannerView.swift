//
//  QRScannerView.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI
import AVFoundation

/// A live back-camera preview that reports every QR code it sees (once per distinct code in a row).
/// Without a camera (e.g. the simulator) it stays empty.
struct QRScannerView: UIViewRepresentable {
    /// Called with the text of a QR code the moment it is first seen.
    var onCode: (String) -> Void
    /// Called when the person has not allowed camera access.
    var onAccessDenied: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        context.coordinator.onCode = onCode
        context.coordinator.onAccessDenied = onAccessDenied
        context.coordinator.start(previewing: view)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.onCode = onCode
        context.coordinator.onAccessDenied = onAccessDenied
    }

    static func dismantleUIView(_ uiView: PreviewView, coordinator: Coordinator) {
        coordinator.stop()
    }

    // MARK: - Preview

    /// A view whose backing layer is the camera preview.
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var previewLayer: AVCaptureVideoPreviewLayer {
            unsafeDowncast(layer, to: AVCaptureVideoPreviewLayer.self)
        }
    }

    // MARK: - Capture

    /// Owns the capture session and receives the detected codes.
    final class Coordinator: NSObject, nonisolated AVCaptureMetadataOutputObjectsDelegate {
        var onCode: (String) -> Void = { _ in }
        var onAccessDenied: () -> Void = {}

        private let session = AVCaptureSession()
        /// Configuring, starting and stopping a session block, so they happen off the main thread, in order on this queue.
        private let sessionQueue = DispatchQueue(label: "QRScannerView.session")
        private var lastCode: String?
        /// Waiting for camera permission, then setting up. Cancelled by `stop()`, so a scanner closed before the
        /// permission answer arrives doesn't start the camera afterwards.
        private var startTask: Task<Void, Never>?

        func start(previewing view: PreviewView) {
            view.previewLayer.session = session
            view.previewLayer.videoGravity = .resizeAspectFill

            startTask = Task {
                let hasAccess = await Self.hasCameraAccess()
                guard !Task.isCancelled else { return }
                guard hasAccess else {
                    onAccessDenied()
                    return
                }
                configureAndRun()
            }
        }

        func stop() {
            startTask?.cancel()
            let session = session
            sessionQueue.async { session.stopRunning() }
        }

        private static func hasCameraAccess() async -> Bool {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: true
            case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
            default: false
            }
        }

        private func configureAndRun() {
            let session = session
            sessionQueue.async { [self] in
                guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: camera),
                      session.canAddInput(input) else { return }

                let output = AVCaptureMetadataOutput()
                guard session.canAddOutput(output) else { return }

                session.beginConfiguration()
                session.addInput(input)
                session.addOutput(output)
                session.commitConfiguration()

                output.setMetadataObjectsDelegate(self, queue: .main)
                // The output only accepts a type once it is part of the session.
                output.metadataObjectTypes = [.qr]

                session.startRunning()
            }
        }

        /// Called on the main queue (see `configureAndRun`), so it can use the coordinator's state.
        nonisolated func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            MainActor.assumeIsolated {
                guard let code = (metadataObjects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else {
                    // Nothing in view, so the same code can be reported again once it comes back.
                    lastCode = nil
                    return
                }
                guard code != lastCode else { return }
                lastCode = code
                onCode(code)
            }
        }
    }
}
