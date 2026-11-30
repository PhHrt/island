import Testing
@testable import IslandCore

@Suite("Micro et caméra")
struct CallDevicesTests {
    @Test func compactMutedOnlyWhileAnAppListens() {
        #expect(CallDevices(micInUse: true, micMuted: true).showsMutedInCompact)
        #expect(!CallDevices(micInUse: false, micMuted: true).showsMutedInCompact)
        #expect(!CallDevices(micInUse: true, micMuted: false).showsMutedInCompact)
    }

    @Test func ownPreviewIsNotAnotherApp() {
        #expect(CallDevices(cameraRunning: true).cameraInUseByOthers)
        #expect(!CallDevices(cameraRunning: true, ownPreview: true).cameraInUseByOthers)
    }

    @Test func restoresPreviousVolumeOrSafeDefault() {
        #expect(CallDevices.volumeToRestore(saved: 0.4) == 0.4)
        #expect(CallDevices.volumeToRestore(saved: 0) == 0.75)
        #expect(CallDevices.volumeToRestore(saved: nil) == 0.75)
        #expect(CallDevices.volumeToRestore(saved: 3) == 1)
    }
}
