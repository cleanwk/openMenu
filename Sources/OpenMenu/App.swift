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

private final class Panel: NSWindow {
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
  private var favorites: FavoritesMenu!
  private var model: Model!
  private var toolbar: MenuToolbar!
  private var pendingRoute: Launcher.Route?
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
        Timer.scheduledTimer(withTimeInterval: 0.85, repeats: false) { _ in
          MainActor.assumeIsolated { self.smoke() }
        }
      }
    #endif
    if model == nil { model = Model() }
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.button?.image = icon
    panel = Panel(
      contentRect: NSRect(x: 0, y: 0, width: 526, height: 465),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    panel.minSize = NSSize(width: 510, height: 370)
    panel.isReleasedWhenClosed = false
    panel.delegate = self
    toolbar = MenuToolbar(model)
    toolbar.attach(panel)
    panel.center()
    panel.setFrameAutosaveName("Organizer")
    let host = NSHostingView(rootView: Organizer(model: model))
    host.sizingOptions = []
    panel.contentView = host
    panel.handle = { [weak self] event in self?.handle(event) ?? false }
    model.dismiss = { [weak self] in self?.hide() }
    model.copied = { [weak self] in
      guard let self else { return }
      if model.draft == nil && !model.managing { hide() }
      status.button?.image = NSImage(
        systemSymbolName: "checkmark.circle.fill", accessibilityDescription: L("已复制"))
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
        self.status.button?.image = self.icon
      }
    }
    model.languageChanged = { [weak self] in
      guard let self else { return }
      self.localizeMenus()
      self.toolbar.attach(self.panel)
    }
    localizeMenus()
    favorites = FavoritesMenu(model: model, willOpen: {}) {
      [weak self] command in
      self?.handleMenu(command)
    }
    status.menu = favorites.root
    #if DEBUG
      if CommandLine.arguments.contains("--smoke") {
        if panel.isVisible || status.menu !== favorites.root { exit(1) }
        print("PASS native status menu, panel hidden")
        show()
      }
    #endif
    if let route = pendingRoute {
      handleRoute(route)
      pendingRoute = nil
    } else if model.problem != nil {
      show()
    }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard let url = urls.first, let route = Launcher.Route(url) else { return }
    if panel == nil { pendingRoute = route } else { handleRoute(route) }
  }

  private func handleRoute(_ route: Launcher.Route) {
    favorites.root.cancelTracking()
    if model.draft != nil || model.managing {
      show()
      return
    }
    switch route {
    case .create(let kind): handleMenu(.add(kind))
    case .manage: show()
    case .show(let id):
      show()
      if let item = model.library.entries.first(where: { $0.id == id }) {
        model.selected = id
        model.draft = item
      } else {
        model.problem = L("收藏已更改，请重新搜索。")
      }
    }
  }

  #if DEBUG
    func smoke() {
      func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
      func send(_ code: Int, _ value: String, cmd: Bool = false) {
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: cmd ? .command : [],
          timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: (panel.attachedSheet ?? panel).windowNumber,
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
      toolbar.toggleSearch()
      settle()
      settle()
      send(kVK_ANSI_A, "a")
      check(model.query == "a", "search focus")
      model.query = ""
      handleMenu(.add(.prompt))
      settle()
      check(model.draft != nil, "new")
      let sample = "  商务邮件润色\n\n    你好，Alice\n"
      (panel.attachedSheet?.firstResponder as? NSTextView)?.insertText(
        sample, replacementRange: NSRange(location: NSNotFound, length: 0))
      settle()
      panel.attachedSheet?.defaultButtonCell?.performClick(nil)
      settle()
      settle()
      check(model.current?.content == sample, "edit and save")
      check(model.draft == nil, "close editor")
      send(kVK_ANSI_A, "a")
      check(model.query == "a", "search")
      send(kVK_Return, "\r")
      check(model.pasteboard.string(forType: .string) == sample, "return copies exactly")
      check(!panel.isVisible, "dismiss")
      show()
      settle()
      check(panel.isKeyWindow && model.query.isEmpty && !model.showSearch, "reopen organizer")
      handleMenu(.add(.link))
      settle()
      check(model.draft?.kind == .link, "new link")
      panel.attachedSheet?.cancelOperation(nil)
      settle()
      check(model.draft == nil, "cancel")
      hide()
      model.save(Entry(title: "中英互译", content: "请翻译以下文字。", category: "写作"))
      model.save(Entry(kind: .link, title: "GitHub", content: "https://github.com", category: "开发"))
      model.save(Entry(title: "代码审查", content: "列出回归风险。", category: "开发"))
      model.save(Entry(title: "会议纪要", content: "提取决定和待办。", pinned: true))
      // Run a real status item tracking cycle with only synthetic local data.
      let timer = Timer(timeInterval: 0.32, repeats: false) { _ in
        MainActor.assumeIsolated {
          if let window = NSApp.windows.first(where: {
            $0.isVisible && $0 !== self.panel && $0.frame.height > 140
          }),
            let view = window.contentView,
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
          {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(
              to: URL(fileURLWithPath: ".build/menu.png"))
          }
          self.favorites.root.cancelTracking()
        }
      }
      RunLoop.main.add(timer, forMode: .eventTracking)
      status.button?.performClick(nil)
      settle()
      let rows = favorites.root.items
      check(
        rows.contains(where: { $0.isSectionHeader && $0.title == Kind.prompt.label }),
        "prompt group")
      if let index = rows.firstIndex(where: { ($0.representedObject as? Entry)?.content == sample })
      {
        model.pasteboard.clearContents()
        favorites.root.performActionForItem(at: index)
        check(
          model.pasteboard.string(forType: .string) == sample && !panel.isVisible,
          "menu copies without opening panel")
      } else {
        check(false, "missing prompt item")
      }
      if let more = rows.last?.submenu,
        let i = more.items.firstIndex(where: { $0.title == L("管理菜单…") })
      {
        more.performActionForItem(at: i)
        settle()
        check(panel.isVisible && panel.toolbar != nil, "menu opens organizer")
      } else {
        check(false, "missing manager item")
      }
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
    status.button?.toolTip = "OpenMenu"
  }

  func windowDidBecomeKey(_ notification: Notification) {
    model.reloadIfNeeded()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return false
  }
  private func handleMenu(_ command: FavoritesMenu.Command) {
    switch command {
    case .use(let entry, let copy):
      model.use(entry, copy: copy)
      if model.problem != nil { show() }
    case .quit: NSApp.terminate(nil)
    case .add, .manage:
      // Wait for the status item to return key focus before opening an editor.
      DispatchQueue.main.async { [self] in
        show()
        if case .add(let kind) = command, model.draft == nil && !model.managing {
          model.new(kind)
        }
      }
    }
  }
  func hide() { panel.orderOut(nil) }
  func show() {
    model.reloadIfNeeded()
    if !panel.isVisible {
      model.reset()
      model.showSearch = false
    }
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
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
          if model.showSearch {
            model.showSearch = false
          } else if model.scope.category != nil {
            model.scope = Scope()
          } else {
            hide()
          }
        } else {
          model.query = ""
          model.focus += 1
        }
      case kVK_DownArrow:
        guard model.showSearch else { return false }
        model.move(1)
      case kVK_UpArrow:
        guard model.showSearch else { return false }
        model.move(-1)
      case kVK_Return, kVK_ANSI_KeypadEnter:
        guard model.showSearch else { return false }
        if let entry = model.current { model.use(entry) }
      default: return false
      }
      return true
    }
    return false
  }
}

@main struct Main {
  @MainActor static func main() {
    let arguments = CommandLine.arguments
    if (arguments[0] as NSString).lastPathComponent == "om" {
      exit(CLI.run(Array(arguments.dropFirst())))
    }
    if arguments.dropFirst().first == "--cli" {
      exit(CLI.run(Array(arguments.dropFirst(2))))
    }
    if arguments.dropFirst().first == "--launcher" {
      exit(Launcher.run(Array(arguments.dropFirst(2))))
    }
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}
