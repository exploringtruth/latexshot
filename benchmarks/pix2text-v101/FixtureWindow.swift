import AppKit

struct Sample: Decodable {
    let id: String
    let image: String
}

struct RecordedSuite: Decodable {
    let results: [Sample]
}

struct Region: Encodable {
    let id: String
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
}

@MainActor
func showFixtures() throws {
    let arguments = CommandLine.arguments
    let root = URL(fileURLWithPath: arguments[1])
    let data = try Data(contentsOf: root.appendingPathComponent("pix2text-v1/printed-results.json"))
    let suite = try JSONDecoder().decode(RecordedSuite.self, from: data)
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let screen = NSScreen.screens.last!
    let scale = screen.backingScaleFactor
    let visible = screen.visibleFrame
    let frame = visible.insetBy(dx: 20, dy: 20)
    let window = NSWindow(
        contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false
    )
    window.backgroundColor = .white
    window.level = .floating
    window.ignoresMouseEvents = true
    let content = window.contentView!
    let loaded = try suite.results.map { sample in
        guard let image = NSImage(contentsOf: root.appendingPathComponent(sample.image)),
              let pixels = image.representations.first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let size = CGSize(width: CGFloat(pixels.pixelsWide) / scale, height: CGFloat(pixels.pixelsHigh) / scale)
        return (sample, image, size)
    }
    var x: CGFloat = 5
    var top = frame.height - 5
    var rowHeight: CGFloat = 0
    var regions: [String: Region] = [:]
    for (sample, image, size) in loaded.sorted(by: { $0.2.height > $1.2.height }) {
        if x + size.width + 5 > frame.width {
            x = 5
            top -= rowHeight + 5
            rowHeight = 0
        }
        if x + size.width + 5 > frame.width || top - size.height < 5 {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        let rect = CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
        let view = NSImageView(frame: rect)
        view.image = image
        view.imageScaling = .scaleAxesIndependently
        content.addSubview(view)
        let screenRect = window.convertToScreen(rect)
        regions[sample.id] = Region(
            id: sample.id, x: screenRect.minX, y: screenRect.minY,
            width: screenRect.width, height: screenRect.height
        )
        x += size.width + 5
        rowHeight = max(rowHeight, size.height)
    }

    window.orderFrontRegardless()
    window.displayIfNeeded()
    // Use a short crop for the immediate first capture. Time every frozen crop in
    // original order once the worker has warmed.
    let warm = suite.results.map { regions[$0.id]! }
    let cold = regions["small-type-02"]!
    let cases = try JSONEncoder().encode([cold] + warm)
    try cases.write(to: URL(fileURLWithPath: arguments[2]), options: .atomic)
    withExtendedLifetime(window) { app.run() }
}

try showFixtures()
