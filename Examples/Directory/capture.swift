// macOS 15+: swift capture.swift <window-owner-pid> <new.mp4> [seconds]
import AppKit
import AVFoundation
import Foundation
import ScreenCaptureKit

final class Recording: NSObject, SCRecordingOutputDelegate {
    let finished: AsyncThrowingStream<Void, Error>
    private let continuation: AsyncThrowingStream<Void, Error>.Continuation
    override init() {
        (finished, continuation) = AsyncThrowingStream.makeStream()
        super.init()
    }
    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) { continuation.finish() }
    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
        continuation.finish(throwing: error)
    }
}

NSApplication.shared.setActivationPolicy(.prohibited)
let args = CommandLine.arguments
guard args.count >= 3, let pid = pid_t(args[1]),
      let seconds = Int(args.count > 3 ? args[3] : "12"), (1...600).contains(seconds) else {
    fatalError("Expected the window owner's PID, a new .mp4 file, and optionally 1–600 seconds.")
}
let url = URL(fileURLWithPath: args[2])
guard !FileManager.default.fileExists(atPath: url.path) else { fatalError("Choose a new output file.") }
let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
guard let window = content.windows.first(where: {
    $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 500 && !($0.title ?? "").isEmpty
}) else { fatalError("Open the window you want to record first.") }
let filter = SCContentFilter(desktopIndependentWindow: window)
let configuration = SCStreamConfiguration()
let scale = CGFloat(filter.pointPixelScale)
configuration.width = Int(window.frame.width * scale) / 2 * 2
configuration.height = Int(window.frame.height * scale) / 2 * 2
configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
configuration.showsCursor = true
configuration.includeChildWindows = true
configuration.ignoreShadowsSingleWindow = true
let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
let settings = SCRecordingOutputConfiguration()
settings.outputURL = url
settings.outputFileType = .mp4
let delegate = Recording()
let output = SCRecordingOutput(configuration: settings, delegate: delegate)
try stream.addRecordingOutput(output)
try await withCheckedThrowingContinuation { (completed: CheckedContinuation<Void, Error>) in
    stream.startCapture { error in
        if let error { completed.resume(throwing: error) } else { completed.resume() }
    }
}
print("Recording the selected window.")
try await Task.sleep(for: .seconds(seconds))
try await withCheckedThrowingContinuation { (completed: CheckedContinuation<Void, Error>) in
    stream.stopCapture { error in
        if let error { completed.resume(throwing: error) } else { completed.resume() }
    }
}
for try await _ in delegate.finished {}
