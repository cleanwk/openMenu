import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor enum Artwork {
  static let icon: NSImage = {
    if let url = Bundle.main.url(forResource: "OpenMenu", withExtension: "icns"),
      let image = NSImage(contentsOf: url)
    {
      return image
    }
    #if SWIFT_PACKAGE
      if let url = Bundle.module.url(forResource: "R2", withExtension: "png"),
        let image = NSImage(contentsOf: url)
      {
        return image
      }
    #endif
    return NSApp.applicationIconImage
  }()
}

private final class Panel: NSPanel {
  override var canBecomeKey: Bool { true }
  var handle: (NSEvent) -> Bool = { _ in false }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, attachedSheet == nil,
      (firstResponder as? NSTextView)?.hasMarkedText() != true,
      handle(event)
    {
      return
    }
    super.sendEvent(event)
  }
}

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var status: NSStatusItem!
  private var panel: Panel!
  private var model: Model!
  private var key: EventHotKeyRef?
  private var eventHandler: EventHandlerRef?
  private lazy var icon: NSImage = {
    let image = Artwork.icon.copy() as! NSImage
    image.size = NSSize(width: 20, height: 20)
    image.isTemplate = false
    image.accessibilityDescription = "OpenMenu"
    return image
  }()

  func applicationDidFinishLaunching(_ notification: Notification) {
    #if DEBUG
      if CommandLine.arguments.contains("--snapshots") {
        snapshots()
        return
      }
    #endif
    #if DEBUG
      if CommandLine.arguments.contains("--smoke") {
        model = Model(file: nil)
        model.pasteboard = NSPasteboard.withUniqueName()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.smoke() }
      }
    #endif
    if model == nil { model = Model() }
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.button?.image = icon
    status.button?.target = self
    status.button?.action = #selector(toggle)
    panel = Panel(
      contentRect: NSRect(x: 0, y: 0, width: 754, height: 490),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.level = .popUpMenu
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.delegate = self
    let host = NSHostingView(rootView: Palette(model: model))
    host.sizingOptions = []
    panel.contentView = host
    panel.handle = { [weak self] event in self?.handle(event) ?? false }
    model.dismiss = { [weak self] in self?.hide() }
    model.copied = { [weak self] in
      guard let self else { return }
      hide()
      status.button?.image = NSImage(
        systemSymbolName: "checkmark.circle.fill", accessibilityDescription: L("已复制"))
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
        self.status.button?.image = self.icon
      }
    }
    registerShortcut()
    model.languageChanged = { [weak self] in self?.localizeMenus() }
    localizeMenus()
    if model.library.entries.isEmpty { show(atIcon: true) }
  }

  #if DEBUG
    func smoke() {
      func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
      func send(_ code: Int, _ value: String, cmd: Bool = false) {
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: cmd ? .command : [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
          context: nil, characters: value, charactersIgnoringModifiers: value, isARepeat: false,
          keyCode: UInt16(code))!
        NSApp.sendEvent(event)
        settle()
      }
      var failed = false
      func check(_ value: Bool, _ label: String) {
        if !value { failed = true }
        print(value ? "PASS" : "FAIL", label)
      }
      check(panel.isKeyWindow, "key panel")
      send(kVK_ANSI_A, "a")
      check(model.query == "a", "initial focus")
      model.query = ""
      send(kVK_ANSI_N, "n", cmd: true)
      check(model.draft != nil, "new")
      let sample = "  A “B”\n\n    你好\n"
      (panel.firstResponder as? NSTextView)?.insertText(
        sample, replacementRange: NSRange(location: NSNotFound, length: 0))
      settle()
      send(kVK_ANSI_S, "s", cmd: true)
      check(model.current?.content == sample, "edit and save")
      check(model.draft == nil, "close editor")
      send(kVK_ANSI_A, "a")
      check(model.query == "a", "search")
      send(kVK_Return, "\r")
      check(model.pasteboard.string(forType: .string) == sample, "return copies exactly")
      check(!panel.isVisible, "dismiss")
      hotkey()
      settle()
      check(
        panel.isKeyWindow && model.query.isEmpty && panel.firstResponder is NSTextView,
        "reopen and focus")
      send(kVK_ANSI_L, "l", cmd: true)
      check(model.draft?.kind == .link, "new link")
      send(kVK_Escape, "\u{1B}")
      check(model.draft == nil, "cancel")
      model.pasteboard.releaseGlobally()
      if failed { exit(1) }
      NSApp.terminate(nil)
    }
  #endif

  func localizeMenus() {
    let menu = NSMenu()
    let edit = NSMenu()
    for (name, action, letter) in [
      (L("撤销"), "undo:", "z"), (L("重做"), "redo:", "Z"), (L("剪切"), "cut:", "x"),
      (L("复制"), "copy:", "c"),
      (L("粘贴"), "paste:", "v"), (L("全选"), "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: letter)
    }
    menu.addItem(withTitle: L("编辑"), action: nil, keyEquivalent: "").submenu = edit
    NSApp.mainMenu = menu
    status.button?.toolTip = model.shortcutActive ? L("OpenMenu  ⌃⌥空格") : "OpenMenu"
  }

  func registerShortcut() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let result = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let context, let event else { return OSStatus(eventNotHandledErr) }
        var pressed = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &pressed) == noErr,
          pressed.signature == 0x4f4d_4e55
        else { return OSStatus(eventNotHandledErr) }
        let app = Unmanaged<App>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async { app.hotkey() }
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
    guard result == noErr else { return }
    model.shortcutActive =
      RegisterEventHotKey(
        UInt32(kVK_Space), UInt32(controlKey | optionKey),
        EventHotKeyID(signature: 0x4f4d_4e55, id: 1), GetApplicationEventTarget(), 0, &key) == noErr
  }

  func windowDidResignKey(_ notification: Notification) {
    guard panel.attachedSheet == nil else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self, !panel.isKeyWindow, panel.attachedSheet == nil else { return }
      hide()
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show(atIcon: false)
    return false
  }
  @objc func toggle() {
    if panel.isVisible { hide() } else { show(atIcon: true) }
  }
  func hotkey() {
    if panel.isVisible { hide() } else { show(atIcon: false) }
  }
  func hide() { panel.orderOut(nil) }
  func show(atIcon: Bool) {
    let button = status.button?.window
    let screen =
      atIcon ? button?.screen : NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
    guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
    let size = NSSize(width: min(754, visible.width - 24), height: min(490, visible.height - 24))
    let ideal = (atIcon ? button?.frame.midX ?? visible.midX : visible.midX) - size.width / 2
    let x = min(max(ideal, visible.minX + 12), visible.maxX - size.width - 12)
    let y =
      visible.maxY - size.height - (atIcon ? 8 : max(12, (visible.height - size.height) * 0.34))
    panel.setFrame(
      NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size), display: false)
    model.reset()
    panel.makeKeyAndOrderFront(nil)
    DispatchQueue.main.async {
      self.model.focus += 1
      if self.model.draft == nil && !self.model.managing {
        self.focusSearch()
      }
    }
  }

  private func focusSearch() {
    func field(in root: NSView) -> NSTextField? {
      if let input = root as? NSTextField, input.isEditable { return input }
      for view in root.subviews { if let input = field(in: view) { return input } }
      return nil
    }
    if let root = panel.contentView, let input = field(in: root) { panel.makeFirstResponder(input) }
  }

  private func handle(_ event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
    let letter = event.charactersIgnoringModifiers?.lowercased()
    if flags == .command && letter == "q" {
      NSApp.terminate(nil)
      return true
    }
    guard model.draft == nil && !model.managing else { return false }
    if flags.isEmpty {
      switch Int(event.keyCode) {
      case kVK_Escape:
        if model.query.isEmpty {
          hide()
        } else {
          model.query = ""
          model.focus += 1
        }
      case kVK_DownArrow: model.move(1)
      case kVK_UpArrow: model.move(-1)
      case kVK_Return, kVK_ANSI_KeypadEnter: if let entry = model.current { model.use(entry) }
      default: return false
      }
      return true
    }
    if flags == .command {
      switch letter {
      case "c":
        if let view = panel.firstResponder as? NSTextView, view.selectedRange().length > 0 {
          return false
        }
        if let entry = model.current { model.use(entry, copy: true) }
      case "e": model.draft = model.current
      case "n": model.new(.prompt)
      case "l": model.new(.link)
      case "f":
        focusSearch()
        model.focus += 1
      case "w": hide()
      default: return false
      }
      return true
    }
    return false
  }
}

@main struct Main {
  @MainActor static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}
