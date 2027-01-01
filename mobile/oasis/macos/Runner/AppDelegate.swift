import Cocoa
import FlutterMacOS
import app_links

@main
class AppDelegate: FlutterAppDelegate {
  private var menuBarController: OasisMenuBarController?

  func attachMenuBar(messenger: FlutterBinaryMessenger) {
    if menuBarController == nil {
      menuBarController = OasisMenuBarController(messenger: messenger)
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      if let win = sender.windows.first(where: { $0.canBecomeMain }) {
        win.makeKeyAndOrderFront(nil)
      }
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.scheme == "oasis" {
      AppLinks.shared.handleLink(link: url.absoluteString)
    }
    super.application(application, open: urls)
  }
}

/// Native macOS menu bar mini-player (NSStatusItem + NSPopover).
/// Gives instant Prev / Play-Pause / Next / Like controls without switching windows.
private final class OasisMenuBarController: NSObject {
  private let channel: FlutterMethodChannel
  private let statusItem: NSStatusItem
  private let popover = NSPopover()
  private let viewController = OasisMenuBarPopoverViewController()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.oasis.music/menubar",
      binaryMessenger: messenger
    )
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    super.init()

    if let button = statusItem.button {
      if #available(macOS 11.0, *),
         let img = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Oasis") {
        img.isTemplate = true
        button.image = img
      } else {
        button.title = "♪"
      }
      button.toolTip = "Oasis"
      button.target = self
      button.action = #selector(togglePopover(_:))
    }

    popover.behavior = .transient
    popover.contentSize = NSSize(width: 284, height: 158)
    popover.contentViewController = viewController

    viewController.onAction = { [weak self] action in
      guard let self = self else { return }
      switch action {
      case "open":
        self.popover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeMain }) {
          win.makeKeyAndOrderFront(nil)
        }
      case "quit":
        NSApp.terminate(nil)
      default:
        self.channel.invokeMethod(action, arguments: nil)
      }
    }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      if call.method == "updateState", let args = call.arguments as? [String: Any] {
        let title = (args["title"] as? String) ?? ""
        let artist = (args["artist"] as? String) ?? ""
        let isPlaying = (args["isPlaying"] as? Bool) ?? false
        let isFavorite = (args["isFavorite"] as? Bool) ?? false
        DispatchQueue.main.async {
          self.viewController.update(
            title: title,
            artist: artist,
            isPlaying: isPlaying,
            isFavorite: isFavorite
          )
          if let button = self.statusItem.button {
            button.toolTip = title.isEmpty ? "Oasis" : "\(title) — \(artist)"
          }
        }
        result(true)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  @objc private func togglePopover(_ sender: AnyObject?) {
    guard let button = statusItem.button else { return }
    if popover.isShown {
      popover.performClose(sender)
    } else {
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
      popover.contentViewController?.view.window?.makeKey()
    }
  }
}

private final class OasisMenuBarPopoverViewController: NSViewController {
  var onAction: ((String) -> Void)?

  private let titleLabel = NSTextField(labelWithString: "Nothing playing")
  private let artistLabel = NSTextField(labelWithString: "Open Oasis to start listening")
  private let playButton = NSButton()
  private let favButton = NSButton()

  override func loadView() {
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 284, height: 158))
    self.view = root

    titleLabel.font = NSFont.systemFont(ofSize: 14, weight: .bold)
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.maximumNumberOfLines = 1

    artistLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
    artistLabel.textColor = .secondaryLabelColor
    artistLabel.lineBreakMode = .byTruncatingTail
    artistLabel.maximumNumberOfLines = 1

    let prevButton = makeIconButton(symbol: "backward.fill", fallback: "⏮", action: #selector(didTapPrev))
    configurePlayButton(isPlaying: false)
    playButton.target = self
    playButton.action = #selector(didTapPlayPause)
    let nextButton = makeIconButton(symbol: "forward.fill", fallback: "⏭", action: #selector(didTapNext))
    configureFavButton(isFavorite: false)
    favButton.target = self
    favButton.action = #selector(didTapFav)

    let controlsRow = NSStackView(views: [prevButton, playButton, nextButton, favButton])
    controlsRow.orientation = .horizontal
    controlsRow.alignment = .centerY
    controlsRow.distribution = .equalCentering
    controlsRow.spacing = 12

    let divider = NSBox()
    divider.boxType = .separator

    let openBtn = NSButton(title: "Open Oasis", target: self, action: #selector(didTapOpen))
    openBtn.bezelStyle = .rounded
    let quitBtn = NSButton(title: "Quit", target: self, action: #selector(didTapQuit))
    quitBtn.bezelStyle = .rounded

    let footerRow = NSStackView(views: [openBtn, quitBtn])
    footerRow.orientation = .horizontal
    footerRow.alignment = .centerY
    footerRow.spacing = 8

    let stack = NSStackView(views: [titleLabel, artistLabel, controlsRow, divider, footerRow])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.setCustomSpacing(3, after: titleLabel)
    stack.setCustomSpacing(14, after: artistLabel)

    root.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
      stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
      stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
      titleLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
      artistLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
      controlsRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
      divider.widthAnchor.constraint(equalTo: stack.widthAnchor),
    ])
  }

  private func makeIconButton(symbol: String, fallback: String, action: Selector) -> NSButton {
    let btn = NSButton()
    btn.isBordered = false
    btn.bezelStyle = .regularSquare
    btn.target = self
    btn.action = action
    if #available(macOS 11.0, *),
       let img = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol) {
      btn.image = img
      btn.imageScaling = .scaleProportionallyUpOrDown
    } else {
      btn.title = fallback
    }
    btn.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      btn.widthAnchor.constraint(equalToConstant: 32),
      btn.heightAnchor.constraint(equalToConstant: 30),
    ])
    return btn
  }

  private func configurePlayButton(isPlaying: Bool) {
    playButton.isBordered = false
    playButton.bezelStyle = .regularSquare
    if #available(macOS 11.0, *),
       let img = NSImage(
         systemSymbolName: isPlaying ? "pause.circle.fill" : "play.circle.fill",
         accessibilityDescription: isPlaying ? "Pause" : "Play"
       ) {
      playButton.image = img
      playButton.imageScaling = .scaleProportionallyUpOrDown
      playButton.contentTintColor = .labelColor
    } else {
      playButton.title = isPlaying ? "⏸" : "▶"
    }
    if playButton.constraints.isEmpty {
      playButton.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        playButton.widthAnchor.constraint(equalToConstant: 38),
        playButton.heightAnchor.constraint(equalToConstant: 38),
      ])
    }
  }

  private func configureFavButton(isFavorite: Bool) {
    favButton.isBordered = false
    favButton.bezelStyle = .regularSquare
    if #available(macOS 11.0, *),
       let img = NSImage(
         systemSymbolName: isFavorite ? "heart.fill" : "heart",
         accessibilityDescription: isFavorite ? "Unlike" : "Like"
       ) {
      favButton.image = img
      favButton.imageScaling = .scaleProportionallyUpOrDown
      favButton.contentTintColor = isFavorite ? .systemPink : .secondaryLabelColor
    } else {
      favButton.title = isFavorite ? "♥" : "♡"
    }
    if favButton.constraints.isEmpty {
      favButton.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        favButton.widthAnchor.constraint(equalToConstant: 30),
        favButton.heightAnchor.constraint(equalToConstant: 28),
      ])
    }
  }

  func update(title: String, artist: String, isPlaying: Bool, isFavorite: Bool) {
    titleLabel.stringValue = title.isEmpty ? "Nothing playing" : title
    artistLabel.stringValue = title.isEmpty ? "Open Oasis to start listening" : artist
    configurePlayButton(isPlaying: isPlaying)
    configureFavButton(isFavorite: isFavorite)
  }

  @objc private func didTapPrev() { onAction?("previous") }
  @objc private func didTapPlayPause() { onAction?("playPause") }
  @objc private func didTapNext() { onAction?("next") }
  @objc private func didTapFav() { onAction?("toggleFavorite") }
  @objc private func didTapOpen() { onAction?("open") }
  @objc private func didTapQuit() { onAction?("quit") }
}
