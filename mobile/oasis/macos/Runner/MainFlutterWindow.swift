import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Launch with a comfortable desktop size (1280×820), clamped to the active screen.
    let targetSize = NSSize(width: 1280, height: 820)
    let visible = (self.screen ?? NSScreen.main)?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let width = min(targetSize.width, visible.width * 0.92)
    let height = min(targetSize.height, visible.height * 0.90)
    let originX = visible.origin.x + (visible.width - width) / 2.0
    let originY = visible.origin.y + (visible.height - height) / 2.0
    self.setFrame(
      NSRect(x: originX, y: originY, width: width, height: height),
      display: true
    )
    self.contentMinSize = NSSize(width: 900, height: 640)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
