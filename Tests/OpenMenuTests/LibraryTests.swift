import AppKit
import Foundation
import Testing

@testable import OpenMenu

@Test func retrieval() {
  let a = Entry(title: "中文润色", content: "请整理会议记录和代码", category: "写作")
  let b = Entry(title: "代码", content: "先分析", pinned: true)
  let link = Entry(kind: .link, title: "Docs", content: "https://Swift.org/test", category: "开发")
  var index = SearchIndex()
  index.update([a, b, link])
  #expect(index.search("写作 记录") == [a])
  #expect(index.search("zwrs") == [a])
  #expect(index.search("zhongwen") == [a])
  #expect(index.search("SWIFT") == [link])
  #expect(index.search("代码") == [b, a])
  #expect(index.search("代码", Scope(kind: .prompt, category: "写作")) == [a])
  #expect(index.search("", Scope(kind: .link)) == [link])
  #expect(index.search("").first == b)
  index.update([link])
  #expect(index.search("记录").isEmpty)
}

@Test func categoriesAndStorage() throws {
  let path = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: path) }
  let file = path.appending(path: "test.json")
  var library = Library()
  let original = "  你好！\n\n    {x} \t\n💡\n"
  let item = Entry(content: original, category: " 临时 ")
  library.save(item)
  #expect(library.entries.first?.title == "你好！")
  library.rename("临时", to: "常用")
  #expect(library.entries.first?.category == "常用")
  library.rename("常用", to: "")
  #expect(library.categories.isEmpty)
  #expect(library.entries.first?.category == "")
  try library.write(file)
  #expect(try Library.load(file).entries.first?.content == original)
  #expect(
    try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
  library.remove(item.id)
  try library.write(file)
  #expect(try Library.load(file).entries.isEmpty)
}

@Test func rejectsUnsafeLinks() {
  for value in [
    "javascript:alert(1)", "file:///etc/hosts", "https://", " ", "mailto:hi", "example.com",
  ] {
    #expect(!Entry(kind: .link, content: value).valid)
  }
  #expect(Entry(kind: .link, content: "https://example.com/path?q=检索").valid)
  #expect(!Entry(content: " \n ").valid)
}

@Test @MainActor func modelWorkflow() throws {
  let path = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: path) }
  let file = path.appending(path: "test.json")
  let model = Model(file: file)
  let entry = Entry(title: "项目", content: "first")
  model.save(entry)
  var second = entry
  second.content = "second"
  model.save(second)
  #expect(model.results == [second])
  #expect(try Library.load(path.appending(path: "previous.json")).entries == [entry])
  let link = Entry(kind: .link, content: "https://example.org")
  model.save(link)
  model.save(Entry(kind: .link, content: link.content))
  #expect(model.problem != nil)
  #expect(model.results.count == 2)
  model.move(1)
  #expect(model.current == second)
  model.query = "example"
  #expect(model.current?.id == link.id)
  try Data("bad".utf8).write(to: file)
  let broken = Model(file: file)
  broken.save(entry)
  #expect(broken.results.isEmpty)
  #expect(try String(contentsOf: file, encoding: .utf8) == "bad")
}

@Test func benchmark() throws {
  guard ProcessInfo.processInfo.environment["OPENMENU_BENCH"] == "1" else { return }
  let items = (0..<10000).map { i in
    Entry(
      title: "Project \(i)", content: String(repeating: "请保留原文中的事实和数值。", count: 20) + "引用编号 \(i)")
  }
  var index = SearchIndex()
  let start = CFAbsoluteTimeGetCurrent()
  index.update(items)
  print("Build 10000: \(CFAbsoluteTimeGetCurrent()-start)s")
  var times = [Double]()
  for i in 0..<110 {
    let query = "\(8000+i)"
    let now = CFAbsoluteTimeGetCurrent()
    let matches = index.search(query)
    let ms = (CFAbsoluteTimeGetCurrent() - now) * 1000
    if i >= 10 { times.append(ms) }
    #expect(matches.count == 1)
  }
  for query in ["事实", "请保留 8001", "不存在", "编号", "数值", "Project 900"] {
    var durations = [Double]()
    var total = 0
    for _ in 0..<50 {
      let now = CFAbsoluteTimeGetCurrent()
      total += index.search(query).count
      durations.append((CFAbsoluteTimeGetCurrent() - now) * 1000)
    }
    print(
      "query \(query) count \(total/50) p50 \(durations.sorted()[24]) p95 \(durations.sorted()[47])"
    )
  }
  print("Search 10000, ms p50 \(times.sorted()[49]) p95 \(times.sorted()[94])")
}

@Test func postingsMatchSmallLibrary() {
  var small = SearchIndex()
  var large = SearchIndex()
  let examples = [
    Entry(title: "Ｃａｆé", content: "通常\n 😀"), Entry(title: "Swift", content: "swift 你好"),
    Entry(title: "🔔", content: "Hi"),
  ]
  small.update(examples)
  large.update(examples + (0..<600).map { Entry(title: "\($0)", content: "-") })
  for q in ["cafe", "常", "😀", "Swift 好", "你好", "h", "i", "🔔", "通常", "好 Sw", "000zzz"] {
    #expect(large.search(q) == small.search(q))
  }
}
