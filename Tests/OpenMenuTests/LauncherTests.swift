import Foundation
import Testing

@testable import OpenMenu

@Test func launcherParity() throws {
  let prompt = Entry(
    title: "中文润色", content: "  你好\n\n  `$HOME` '🧭' / {x}\n", category: "写作", pinned: true)
  let link = Entry(
    kind: .link, title: "文档", content: "https://example.com/?q=swift&x=1", category: "写作")
  var library = Library()
  library.save(prompt)
  library.save(link)
  library.save(Entry(title: "无分类", content: "原文"))
  var index = SearchIndex()
  index.update(library.entries)
  for q in ["", "zwrs", "你好 写作", "swift", "'🧭'", "none"] {
    for category in [nil, "", "写作"] {
      let result = Launcher.Result(library, query: q, category: category)
      #expect(result.matches == index.search(q, Scope(category: category)))
    }
  }
  let hits = Launcher.Result(library, query: "写作")
  struct Ray: Decodable {
    let items: [Entry]
    let total: Int
    let categories: [String]
  }
  let ray = try JSONDecoder().decode(Ray.self, from: Launcher.raycast(hits))
  #expect(ray.items == [prompt, link])
  #expect(ray.categories == ["写作"] && ray.total == 2)
  struct Alfred: Decodable {
    struct Item: Decodable {
      let arg: String
      let text: [String: String]?
      let action: [String: String]?
    }
    let items: [Item]
  }
  let data = try Launcher.alfred(hits, query: "写作")
  let alfred = try JSONDecoder().decode(Alfred.self, from: data)
  #expect(
    alfred.items.map(\.arg) == [
      "use/" + prompt.id.uuidString, "use/" + link.id.uuidString, "new/prompt", "new/link",
      "manage",
    ])
  #expect(alfred.items.first?.text?["copy"] == prompt.content)
  #expect(alfred.items.first?.text?["largetype"] == prompt.content)
  #expect(alfred.items[1].action?["url"] == link.content)
}

@Test func limitedLauncherResults() {
  var library = Library()
  for i in 0..<120 { library.save(Entry(title: "Test \(i)", content: "Hello", pinned: i == 0)) }
  let result = Launcher.Result(library, query: "")
  #expect(result.total == 120 && result.matches.count == 80)
  #expect(result.matches.first?.title == "Test 0")
  var index = SearchIndex()
  index.update(library.entries)
  let ui = index.search("Test 17")
  #expect(ui.first?.title == "Test 17")
  #expect(Launcher.Result(library, query: "Test 17").matches == ui)
}

@Test func launcherNavigation() throws {
  let id = UUID()
  #expect(Launcher.Route(URL(string: "openmenu://show/" + id.uuidString)!) == .show(id))
  #expect(Launcher.Route(URL(string: "openmenu://manage")!) == .manage)
  #expect(Launcher.Route(URL(string: "openmenu://new/link")!) == .create(.link))
  #expect(Launcher.Route(URL(string: "openmenu://new/prompt")!) == .create(.prompt))
  for value in [
    "https://manage", "openmenu://new/delete", "openmenu://use/" + id.uuidString,
    "openmenu://show/foo", "openmenu://new/prompt?body=test", "openmenu://me@manage",
    "openmenu://manage:8080", "openmenu://manage#x",
  ] {
    #expect(Launcher.Route(try #require(URL(string: value))) == nil)
  }
}
