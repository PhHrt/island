import AVFoundation
import AppKit
import IslandCore
import SwiftUI

/// Boutons micro et caméra de la ligne d'état. Micro orange : une app l'écoute ; barré rouge : coupé par Phare.
/// Caméra verte : une app l'utilise ; un clic ouvre ou ferme l'aperçu.
struct CallButtons: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        let state = model.callDevices
        Button { model.toggleMicMute() } label: {
            Image(systemName: state.micMuted ? "mic.slash.fill" : "mic.fill")
                .foregroundStyle(state.micMuted ? .red : (state.micInUse ? .orange : .secondary))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .help(state.micMuted ? "Micro coupé : clic pour le rallumer"
              : (state.micInUse ? "Micro utilisé par une app : clic pour le couper" : "Couper le micro"))
        Button { model.cameraPreviewOn.toggle() } label: {
            Image(systemName: model.cameraPreviewOn ? "video.fill" : "video")
                .foregroundStyle(state.cameraInUseByOthers ? .green : (model.cameraPreviewOn ? .primary : .secondary))
        }
        .buttonStyle(.plain)
        .help(state.cameraInUseByOthers ? "Caméra utilisée par une app" : (model.cameraPreviewOn ? "Fermer l'aperçu" : "Aperçu de la caméra"))
    }
}

/// Rappel sous l'encoche quand le micro est coupé et qu'une app écoute.
struct CompactMutedView: View {
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
                .frame(width: Layout.compactWing)
            Spacer(minLength: notchWidth)
            Text("Muet")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.red)
                .frame(width: Layout.compactWing)
        }
    }
}

/// Aperçu de la caméra, en miroir, pour vérifier son cadrage avant un oral ou une visio.
struct CameraPreviewBlock: View {
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        Group {
            switch access {
            case .authorized:
                CameraPreviewView()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            case .notDetermined:
                Text("Autorisation de la caméra demandée…").font(.system(size: 12)).foregroundStyle(.secondary)
                    .task {
                        _ = await AVCaptureDevice.requestAccess(for: .video)
                        access = AVCaptureDevice.authorizationStatus(for: .video)
                    }
            default:
                Button("Phare n'a pas accès à la caméra : ouvrir les Réglages") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            }
        }
        .frame(width: Layout.cameraPreview * 16 / 9, height: Layout.cameraPreview - 10)
        .frame(maxWidth: .infinity)
    }
}

/// Session de capture vivant le temps de la vue : la caméra s'éteint quand l'aperçu disparaît.
struct CameraPreviewView: NSViewRepresentable {
    func makeNSView(context: Context) -> PreviewNSView { PreviewNSView() }
    func updateNSView(_ nsView: PreviewNSView, context: Context) {}
    static func dismantleNSView(_ nsView: PreviewNSView, coordinator: ()) { nsView.stop() }

    final class PreviewNSView: NSView {
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "io.github.phhrt.phare.camera")

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            session.sessionPreset = .medium
            if let device = AVCaptureDevice.default(for: .video),
               let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
            }
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = bounds
            preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            layer?.addSublayer(preview)
            let session = self.session
            queue.async { session.startRunning() }
            DebugLog.write("caméra: aperçu ouvert")
        }

        required init?(coder: NSCoder) { nil }

        func stop() {
            let session = self.session
            queue.async { session.stopRunning() }
            DebugLog.write("caméra: aperçu fermé")
        }
    }
}
