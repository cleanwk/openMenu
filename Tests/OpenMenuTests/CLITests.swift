import AppKit
import Testing

@testable import OpenMenu

private struct Fixture {
  let base = URL.temporaryDirectory.appending(path: UUID().uuidString)
  var file: URL { base.appending(path: "library.json") }
  func run(_ args: [String], _ data: Data = Data()) throws -> CLI.Object {
    try CLI.execute(args, file: file) { data }
  }
  func cleanup() { try? FileManager.default.removeItem(at: base) }
}

@Test func commandLineRoundTrip() throws {
  let f = Fixture()
  defer { f.cleanup() }
  let value = "  你好\n\n 🐈 \"$HOME\" \t\n"
  let result = try f.run(
    ["add", "prompt", "--category", "写作", "--title", "中文润色"], Data(value.utf8))
  let object = try #require(result["item"] as? CLI.Object)
  let id = try #require(object["id"] as? String)
  #expect(object["content"] == nil)
  let found = try f.run(["search", "zwrs", "--category", "写作", "--full"])
  #expect((found["items"] as? [CLI.Object])?.first?["content"] as? String == value)
  let _ = try f.run(["edit", id, "--pin", "--title", "新标题", "--category", ""])
  let item = try f.run(["get", id])
  #expect(item["content"] as? String == value)
  #expect(item["pinned"] as? Bool == true)
  #expect(item["category"] as? String == "")
  let _ = try f.run(["add", "link", "https://example.org"])
  #expect(throws: CLI.Usage.self) { try f.run(["add", "link", "https://example.org"]) }
  #expect(throws: CLI.Usage.self) { try f.run(["add", "link", "file:///tmp/test"]) }
  #expect(throws: CLI.Usage.self) { try f.run(["edit", id, "--unknown"]) }
}

@Test func batchIsAtomic() throws {
  let f = Fixture()
  defer { f.cleanup() }
  let _ = try f.run(["add", "prompt"], Data("Keep original\n".utf8))
  let before = try Data(contentsOf: f.file)
  let state = try Store.read(f.file)
  let id = try #require(state.library.entries.first?.id.uuidString)
  func plan(_ rows: [CLI.Object]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["revision": state.revision, "changes": rows])
  }
  let row: CLI.Object = ["id": id, "title": "Edited", "category": "Group"]
  let data = try plan([row])
  let preview = try f.run(["organize"], data)
  #expect(preview["applied"] as? Bool == false)
  for invalid in [
    try plan([row, row]), try plan([row, ["id": UUID().uuidString]]),
    try plan([["id": id, "content": "changed"]]), try plan([["id": id, "pinned": 1]]),
  ] {
    #expect(throws: CLI.Usage.self) { try f.run(["organize", "--apply"], invalid) }
  }
  #expect(try Data(contentsOf: f.file) == before)
  let result = try f.run(["organize", "--apply"], data)
  #expect(result["applied"] as? Bool == true)
  #expect(try Data(contentsOf: f.base.appending(path: "previous.json")) == before)
  #expect(throws: Store.Failure.self) { try f.run(["organize", "--apply"], data) }
  let after = try Library.load(f.file)
  #expect(after.entries.first?.content == "Keep original\n")
  #expect(after.categories == ["Group"])
}

@MainActor @Test func liveMenuAndDraftConflict() throws {
  _ = NSApplication.shared
  let f = Fixture()
  defer { f.cleanup() }
  let model = Model(file: f.file)
  let menu = FavoritesMenu(model: model, willOpen: {}) { _ in }
  let _ = try f.run(["add", "prompt", "--title", "From CLI"], Data("before".utf8))
  menu.menuNeedsUpdate(menu.root)
  #expect(menu.root.items.contains { $0.title == "From CLI" })
  var draft = try #require(model.library.entries.first)
  model.draft = draft
  draft.content = "after"
  let _ = try f.run(["edit", draft.id.uuidString, "--category", "Research", "--pin"])
  model.save(draft)
  #expect(model.problem != nil && model.draft != nil)
  #expect(try Library.load(f.file).entries.first?.content == "before")
  model.problem = nil
  model.save(draft)
  let saved = try #require(Library.load(f.file).entries.first)
  #expect(saved.content == "after" && saved.pinned && saved.category == "Research")
  #expect(model.draft == nil)
}

@MainActor @Test func submenuAndReorder() throws {
  _ = NSApplication.shared
  var lib = Library()
  lib.setGroup("", name: "First", submenu: true)
  lib.setGroup("", name: "Second", submenu: false)
  let a = Entry(title: "A", content: "a", category: "First")
  let b = Entry(title: "B", content: "b", category: "First")
  lib.save(a)
  lib.save(b)
  lib.reorder([b, a], from: IndexSet(integer: 1), to: 0)
  #expect(lib.entries == [a, b])
  lib.reorderGroups(IndexSet(integer: 1), to: 0)
  lib.rename("First", to: "Renamed")
  #expect(lib.categories == ["Second", "Renamed"])
  let model = Model(file: nil, initial: lib)
  let menu = FavoritesMenu(model: model, willOpen: {}) { _ in }
  let child = try #require(menu.root.items.first { $0.title == "Renamed" }?.submenu)
  menu.menuNeedsUpdate(child)
  #expect(child.items.map(\.title) == ["A", "B"])
}

@MainActor @Test func linkDrops() {
  let model = Model(file: nil)
  let good = URL(string: "https://example.org")!
  let file = URL(fileURLWithPath: "/tmp/local")
  #expect(model.addLinks([file, good, good], category: "Read"))
  #expect(model.library.entries.map(\.category) == ["Read"])
  #expect(!model.addLinks([good, file], category: "Other"))
}
