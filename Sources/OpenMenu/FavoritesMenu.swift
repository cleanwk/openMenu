import AppKit
import ServiceManagement

/// A status-bar menu independent of the panel's current search and filters.
@MainActor final class FavoritesMenu: NSObject, NSMenuDelegate {
  enum Command: Equatable {
    case use(Entry, copy: Bool)
    case add(Kind)
    case manage
    case quit
  }

  private struct Section {
    let title: String
    let entries: [Entry]
    var submenu = false
  }

  let root = NSMenu(title: "OpenMenu")
  private let model: Model
  private let perform: (Command) -> Void
  private let willOpen: () -> Void
  private var pages: [ObjectIdentifier: ArraySlice<Entry>] = [:]
  private var revision: Int?
  private var hasEditor = false
  private var locale: Language?

  init(model: Model, willOpen: @escaping () -> Void, perform: @escaping (Command) -> Void) {
    self.model = model
    self.perform = perform
    self.willOpen = willOpen
    super.init()
    root.autoenablesItems = false
    root.minimumWidth = 220
    root.delegate = self
    updateRoot()
  }

  func menuWillOpen(_ menu: NSMenu) {
    if menu === root { willOpen() }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu === root {
      updateRoot()
    } else if let page = pages.removeValue(forKey: ObjectIdentifier(menu)) {
      populate(menu, page)
    }
  }

  private func sections() -> [Section] {
    let library = model.library
    var groups = [Section]()
    let pinned = library.entries.filter(\.pinned)
    if !pinned.isEmpty {
      groups.append(Section(title: L("置顶"), entries: pinned))
    }
    let remaining = Dictionary(grouping: library.entries.lazy.filter { !$0.pinned }, by: \.category)
    for category in library.categories {
      if let rows = remaining[category] {
        groups.append(
          Section(
            title: category, entries: rows, submenu: library.submenus?.contains(category) == true))
      }
    }
    for kind in Kind.allCases {
      let rows = remaining[""]?.filter { $0.kind == kind } ?? []
      if !rows.isEmpty { groups.append(Section(title: kind.label, entries: rows)) }
    }
    return groups
  }

  private func updateRoot() {
    model.reloadIfNeeded()
    let editing = model.draft != nil || model.managing
    guard revision != model.revision || locale != model.language || editing != hasEditor else {
      return
    }
    hasEditor = editing
    locale = model.language
    revision = model.revision
    root.removeAllItems()
    pages.removeAll()
    let groups = sections()
    // Small collections are immediately usable. Large ones keep the same
    // category order, with native submenus materialized only on hover.
    if groups.isEmpty && !editing {
      for kind in Kind.allCases {
        if root.numberOfItems > 0 { root.addItem(.separator()) }
        root.addItem(.sectionHeader(title: kind.label))
        addNew(kind, to: root)
      }
    } else {
      let limit = groups.count <= 3 ? 7 : 4
      for (index, group) in groups.enumerated() {
        if group.submenu {
          branch(group.title, rows: group.entries[...], in: root)
        } else if index < 5 {
          if index > 0 { root.addItem(.separator()) }
          root.addItem(.sectionHeader(title: compact(group.title)))
          let rows = group.entries[...]
          let count = rows.count <= limit + 1 ? rows.count : limit
          populate(root, rows.prefix(count))
          if count < rows.count { branch(L("更多"), rows: rows.dropFirst(count), in: root) }
        } else {
          if index == 5 { root.addItem(.separator()) }
          branch(group.title, rows: group.entries[...], in: root)
        }
      }
    }
    if root.numberOfItems > 0 { root.addItem(.separator()) }
    let more = NSMenu()
    more.autoenablesItems = false
    let actions = groups.isEmpty ? root : more
    item(
      editing ? L("继续编辑") : L("管理菜单…"), symbol: "list.bullet", to: actions,
      action: #selector(manage))
    if !groups.isEmpty && !editing { for kind in Kind.allCases { addNew(kind, to: more) } }
    actions.addItem(.separator())
    let languages = NSMenu()
    languages.autoenablesItems = false
    for language in Language.allCases {
      let option = NSMenuItem(
        title: language.name, action: #selector(language(_:)), keyEquivalent: "")
      option.representedObject = language
      option.target = self
      option.state = model.language == language ? .on : .off
      languages.addItem(option)
    }
    let title = model.language.resolved == .english ? "Language" : L("语言") + " / Language"
    item(title, symbol: "globe", to: actions, action: nil).submenu = languages
    let login = item(L("登录时打开"), symbol: "power", to: actions, action: #selector(toggleLogin))
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    actions.addItem(.separator())
    item(
      L("退出 OpenMenu"), symbol: "rectangle.portrait.and.arrow.right", to: actions,
      action: #selector(quit))
    if !groups.isEmpty {
      let parent = item("", symbol: "ellipsis", to: root, action: nil)
      parent.setAccessibilityLabel(L("更多"))
      parent.submenu = more
    }
  }

  @objc private func language(_ sender: NSMenuItem) {
    if let language = sender.representedObject as? Language { model.language = language }
  }
  @objc private func toggleLogin() {
    do {
      let service = SMAppService.mainApp
      if service.status == .enabled {
        try service.unregister()
      } else {
        try service.register()
        if service.status != .enabled { SMAppService.openSystemSettingsLoginItems() }
      }
      revision = nil
    } catch {
      model.problem = error.localizedDescription
      perform(.manage)
    }
  }

  private func compact(_ title: String) -> String {
    let prefix = String(title.prefix(60)).split(whereSeparator: \.isWhitespace).joined(
      separator: " ")
    var text = ""
    var width: CGFloat = 0
    let font = NSFont.menuFont(ofSize: 0)
    for c in prefix {
      width += (String(c) as NSString).size(withAttributes: [.font: font]).width
      if width > 248 { return text + "…" }
      text.append(c)
    }
    return title.prefix(61).count > 60 ? text + "…" : text
  }

  @discardableResult private func item(
    _ title: String, symbol: String, to menu: NSMenu, action: Selector?
  ) -> NSMenuItem {
    let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
    result.target = self
    result.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    menu.addItem(result)
    return result
  }

  private func addNew(_ kind: Kind, to menu: NSMenu) {
    let row = item(
      kind == .prompt ? L("新建提示词") : L("收藏链接"), symbol: kind.symbol, to: menu,
      action: #selector(add(_:)))
    row.representedObject = kind
  }

  private func branch(_ title: String, rows: ArraySlice<Entry>, in menu: NSMenu) {
    let parent = item(compact(title), symbol: "folder", to: menu, action: nil)
    let child = NSMenu(title: parent.title)
    child.delegate = self
    child.autoenablesItems = false
    pages[ObjectIdentifier(child)] = rows
    parent.submenu = child
  }

  private func populate(_ menu: NSMenu, _ rows: ArraySlice<Entry>) {
    if rows.count > 32 {
      let size = max(32, (rows.count + 31) / 32)
      for offset in stride(from: 0, to: rows.count, by: size) {
        let slice = rows.dropFirst(offset).prefix(size)
        branch("\(slice.startIndex+1)–\(slice.endIndex)", rows: slice, in: menu)
      }
      return
    }
    for entry in rows {
      let row = item(
        compact(entry.title), symbol: entry.kind.symbol, to: menu,
        action: #selector(selectEntry(_:)))
      row.representedObject = entry
      let excerpt = String(entry.content.prefix(320))
      row.toolTip =
        entry.title + "\n" + excerpt + (entry.content.prefix(321).count > 320 ? "…" : "")
    }
  }

  @objc private func selectEntry(_ sender: NSMenuItem) {
    guard let entry = sender.representedObject as? Entry else { return }
    let alternate = NSApp.currentEvent?.modifierFlags.contains(.option) == true
    perform(.use(entry, copy: entry.kind == .link && alternate))
  }

  @objc private func add(_ sender: NSMenuItem) {
    if let kind = sender.representedObject as? Kind { perform(.add(kind)) }
  }

  @objc private func manage() { perform(.manage) }
  @objc private func quit() { perform(.quit) }
}
