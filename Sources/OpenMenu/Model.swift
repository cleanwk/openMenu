import AppKit
import SwiftUI

@MainActor final class Model: ObservableObject {
  @Published private(set) var library = Library()
  @Published private(set) var results = [Entry]()
  @Published var selected: UUID?
  @Published var query = "" { didSet { if oldValue != query { refresh() } } }
  @Published var scope = Scope() { didSet { if oldValue != scope { refresh() } } }
  @Published var draft: Entry?
  @Published var managing = false
  @Published var problem: String?
  @Published var focus = 0
  @Published var shortcutActive = false
  var dismiss: () -> Void = {}
  var copied: () -> Void = {}
  var pasteboard: NSPasteboard = .general
  var current: Entry? { results.first { $0.id == selected } }
  private var index = SearchIndex()
  private let url: URL?
  private var writable = true

  init(
    file: URL? = URL.applicationSupportDirectory.appending(path: "OpenMenu/library.json"),
    initial: Library = Library()
  ) {
    url = file
    do {
      if let file, FileManager.default.fileExists(atPath: file.path) {
        library = try Library.load(file)
      } else {
        library = initial
      }
    } catch {
      writable = false
      problem = "无法读取本地收藏，已暂停写入以保护原文件。\n\(error.localizedDescription)"
    }
    index.update(library.entries)
    refresh()
  }

  func refresh(keeping id: UUID? = nil) {
    results = index.search(query, scope)
    selected = results.contains(where: { $0.id == id }) ? id : results.first?.id
  }
  func reset() {
    if draft == nil && !managing {
      query = ""
      scope = Scope()
      refresh()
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
      problem = "收藏文件不可读，未覆盖原文件。"
      return false
    }
    var next = library
    body(&next)
    do {
      if let url {
        if FileManager.default.fileExists(atPath: url.path) {
          try library.write(url.deletingLastPathComponent().appending(path: "previous.json"))
        }
        try next.write(url)
      }
      library = next
      index.update(next.entries)
      refresh(keeping: selected)
      return true
    } catch {
      problem = "保存失败。\(error.localizedDescription)"
      return false
    }
  }

  func new(_ kind: Kind) {
    draft = Entry(kind: kind, category: scope.category ?? "")
  }

  func save(_ item: Entry) {
    guard item.valid else { return }
    if item.kind == .link,
      let duplicate = library.entries.first(where: { $0.id != item.id && $0.url == item.url })
    {
      problem =
        "链接已收藏在「\(duplicate.category.isEmpty ? "未分类" : duplicate.category)」中，标题为「\(duplicate.title)」。"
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
        problem = "无法打开这个网址。"
        return
      }
      dismiss()
    } else {
      pasteboard.clearContents()
      guard pasteboard.setString(entry.content, forType: .string) else {
        problem = "写入剪贴板失败，请重试。"
        return
      }
      copied()
    }
  }
}
