import AppKit
import SwiftUI

@MainActor final class Model: ObservableObject {
  private(set) var counts: [String: Int] = [:]
  @Published private(set) var library = Library() {
    didSet { counts = library.entries.reduce(into: [:]) { $0[$1.category, default: 0] += 1 } }
  }
  @Published private(set) var results = [Entry]()
  @Published var selected: UUID?
  @Published var query = "" { didSet { if oldValue != query { refresh() } } }
  @Published var scope = Scope() { didSet { if oldValue != scope { refresh() } } }
  @Published var draft: Entry?
  @Published var groupName: String?
  @Published var showSearch = false
  var managing: Bool { groupName != nil }
  @Published var problem: String?
  @Published var focus = 0
  @Published var language = Language.saved {
    didSet {
      Language.table = language.load()
      UserDefaults.standard.set(language.rawValue, forKey: "interfaceLanguage")
      languageChanged()
      focus += 1
    }
  }
  var languageChanged: () -> Void = {}
  var dismiss: () -> Void = {}
  var copied: () -> Void = {}
  var pasteboard: NSPasteboard = .general
  var current: Entry? { results.first { $0.id == selected } }
  private(set) var revision = 0
  private var index = SearchIndex()
  private let url: URL?
  private var writable = true
  private var diskRevision = "empty"
  private var lastFile: Date?
  private func stamp(_ url: URL) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
  }

  func reloadIfNeeded(force: Bool = false) {
    guard let url, (draft == nil && !managing) || force else { return }
    let stamp = stamp(url)
    guard force || stamp != lastFile else { return }
    do {
      let state = try Store.read(url)
      lastFile = stamp
      writable = true
      guard diskRevision != state.revision else { return }
      diskRevision = state.revision
      library = state.library
      revision += 1
      index.update(library.entries)
      if let name = scope.category, !name.isEmpty, !library.categories.contains(name) {
        scope.category = nil
      }
      refresh(keeping: selected)
    } catch {
      writable = false
      problem = L("无法读取本地收藏，已暂停写入以保护原文件。")
    }
  }

  init(
    file: URL? = Library.location,
    initial: Library = Library()
  ) {
    url = file
    do {
      if let file {
        lastFile = stamp(file)
        let state = try Store.read(file)
        diskRevision = state.revision
        library = state.library
      } else {
        library = initial
      }
    } catch {
      writable = false
      problem = L("无法读取本地收藏，已暂停写入以保护原文件。") + "\n" + error.localizedDescription
    }
    counts = library.entries.reduce(into: [:]) { $0[$1.category, default: 0] += 1 }
    index.update(library.entries)
    refresh()
  }

  func refresh(keeping id: UUID? = nil) {
    results = index.search(query, scope)
    if let id, results.contains(where: { $0.id == id }) {
      selected = id
    } else {
      selected = results.first?.id
    }
  }
  func reset() {
    if draft == nil && !managing {
      query = ""
      scope = Scope()
      selected = results.first?.id
      focus += 1
    }
  }

  func move(_ delta: Int) {
    guard !results.isEmpty else { return }
    let i = results.firstIndex(where: { $0.id == selected }) ?? 0
    selected = results[min(max(0, i + delta), results.count - 1)].id
  }

  @discardableResult func change(_ body: (inout Library) -> Void) -> Bool {
    guard writable else {
      problem = L("收藏文件不可读，未覆盖原文件。")
      return false
    }
    var next = library
    body(&next)
    do {
      if let url {
        diskRevision = try Store.commit(next, to: url, expected: diskRevision)
        lastFile = nil
      }
      library = next
      revision += 1
      index.update(next.entries)
      refresh(keeping: selected)
      return true
    } catch Store.Failure.conflict {
      reloadIfNeeded(force: true)
      problem = L("收藏已更改，请重新搜索。")
      return false
    } catch {
      problem = L("保存失败。") + "\n" + error.localizedDescription
      return false
    }
  }

  func addLinks(_ urls: [URL], category: String) -> Bool {
    var known = Set(library.entries.compactMap(\.url))
    let links = urls.compactMap { url -> Entry? in
      let row = Entry(kind: .link, content: url.absoluteString, category: category)
      return row.valid && known.insert(url).inserted ? row : nil
    }
    guard !links.isEmpty else { return false }
    return change { collection in
      for item in links.reversed() { collection.save(item) }
    }
  }

  func new(_ kind: Kind) {
    draft = Entry(kind: kind, category: scope.category ?? "")
  }

  func save(_ input: Entry) {
    var item = input
    if let original = draft, original.id == item.id,
      let current = library.entries.first(where: { $0.id == item.id }), original != current
    {
      // Keep concurrent reorganization when the draft only changed its body.
      if item.category == original.category { item.category = current.category }
      if item.title == original.title { item.title = current.title }
      if item.pinned == original.pinned { item.pinned = current.pinned }
    }
    guard item.valid else { return }
    if item.kind == .link,
      let duplicate = library.entries.first(where: { $0.id != item.id && $0.url == item.url })
    {
      problem =
        String(format: L("链接已收藏在「%@」中，标题为「%@」。"), duplicate.folder, duplicate.title)
      return
    }
    guard change({ $0.save(item) }) else { return }
    draft = nil
    if !results.contains(where: { $0.id == item.id }) {
      query = ""
      scope = Scope()
    }
    selected = item.id
    focus += 1
  }

  func use(_ entry: Entry, copy: Bool = false) {
    if entry.kind == .link && !copy {
      guard let url = entry.url, NSWorkspace.shared.open(url) else {
        problem = L("无法打开这个网址。")
        return
      }
      dismiss()
    } else {
      pasteboard.clearContents()
      guard pasteboard.setString(entry.content, forType: .string) else {
        problem = L("写入剪贴板失败，请重试。")
        return
      }
      copied()
    }
  }
}
