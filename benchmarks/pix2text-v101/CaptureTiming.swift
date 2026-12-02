import AppKit
import EquationRecognition
import Testing
@testable import LaTeXShotApp

private struct CaptureCase: Decodable {
    let id: String
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
}

private actor MeasuredRecognizer: EquationRecognizing {
    private let worker: OfflineEquationRecognizer
    private var initialRequest = true
    private(set) var readyAt: TimeInterval?

    init(python: String, model: String) {
        worker = OfflineEquationRecognizer(
            python: URL(fileURLWithPath: python), model: URL(fileURLWithPath: model)
        )
    }

    func recognize(_ crop: CGImage) async throws -> String {
        let warmup = initialRequest
        initialRequest = false
        let body = try await worker.recognize(crop)
        if warmup { readyAt = ProcessInfo.processInfo.systemUptime }
        return body
    }
}

struct CaptureTiming {
    @MainActor
    @Test func measuresMouseUpToPasteboard() async throws {
        let environment = ProcessInfo.processInfo.environment
        let input = try #require(environment["LATEXSHOT_TIMING_CASES"])
        let cases = try JSONDecoder().decode([CaptureCase].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
        try #require(cases.count > 1)
        try #require(CGPreflightScreenCaptureAccess(), "The timing runner needs Screen Recording permission")

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let domain = "LaTeXShotTiming.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let preferences = Preferences(defaults: defaults)
        preferences.dismissedFirstRunHint = true
        preferences.configuredLoginItem = true
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let recognizer = MeasuredRecognizer(
            python: try #require(environment["LATEXSHOT_RECOGNITION_PYTHON"]),
            model: try #require(environment["LATEXSHOT_MODEL_DIRECTORY"])
        )

        let launch = ProcessInfo.processInfo.systemUptime
        let runtime = AppRuntime(recognizer: recognizer, preferences: preferences, pasteboard: pasteboard)
        runtime.start()
        var durations: [TimeInterval] = []
        var failedCaptures = 0
        for (index, sample) in cases.enumerated() {
            let start = CGPoint(x: sample.x, y: sample.y)
            let end = CGPoint(x: sample.x + sample.width, y: sample.y + sample.height)
            pasteboard.clearContents()
            runtime.captureEquation()
            let overlayDeadline = ProcessInfo.processInfo.systemUptime + 3
            while !app.windows.contains(where: { $0.isVisible && $0 is CapturePanel }) {
                try #require(ProcessInfo.processInfo.systemUptime < overlayDeadline, "Capture overlay did not open")
                try await Task.sleep(for: .milliseconds(2))
            }
            let panel = try #require(app.windows.first(where: {
                $0.isVisible && $0 is CapturePanel && $0.frame.contains(start) && $0.frame.contains(end)
            }))
            let view = try #require(panel.contentView as? SelectionView)
            let down = try event(.leftMouseDown, at: start, in: panel)
            let drag = try event(.leftMouseDragged, at: end, in: panel)
            view.mouseDown(with: down)
            view.mouseDragged(with: drag)
            let up = try event(.leftMouseUp, at: end, in: panel)
            let mouseUp = up.timestamp
            view.mouseUp(with: up)
            var copied: String?
            while ProcessInfo.processInfo.systemUptime - mouseUp < 25 {
                copied = pasteboard.string(forType: .string)
                if copied != nil { break }
                try await Task.sleep(for: .milliseconds(2))
            }
            let seconds = ProcessInfo.processInfo.systemUptime - mouseUp
            let readyAt = try #require(await recognizer.readyAt, "Warmup did not complete successfully")
            if index == 0 {
                print("LAUNCH_HOOK_TO_READY_SECONDS \(readyAt - launch)")
                print("FIRST_MOUSE_UP_AFTER_LAUNCH_HOOK_SECONDS \(mouseUp - launch)")
                print("FIRST_MOUSE_UP_BEFORE_READY_SECONDS \(readyAt - mouseUp)")
                try #require(readyAt > mouseUp, "First mouse-up occurred after model readiness")
            }
            if let copied, !copied.isEmpty {
                durations.append(seconds)
                print("CAPTURE \(index) \(sample.id) \(seconds) \(copied.debugDescription)")
                if index == 0 { print("FIRST_CAPTURE_SECONDS \(seconds)") }
            } else {
                failedCaptures += 1
                print("CAPTURE_FAILED \(index) \(sample.id) \(seconds)")
                try #require(index > 0, "The first capture did not write a formula")
            }
            fflush(nil)
        }
        let warm = durations.dropFirst().sorted()
        let warmCount = cases.count - 1
        let p95Index = Int(ceil(0.95 * Double(warmCount))) - 1
        // Timeouts are right-censored and sort after successful copies measured
        // below the timeout. Do not drop them from the percentile denominator.
        if p95Index < warm.count {
            print("WARM_P95_SECONDS \(warm[p95Index]) N \(warmCount)")
        } else {
            print("WARM_P95_SECONDS >=25 N \(warmCount)")
        }
        try #require(failedCaptures == 0, "Some captures did not write a formula")
    }

    @MainActor
    private func event(_ type: NSEvent.EventType, at screenPoint: CGPoint, in panel: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: screenPoint), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }
}
