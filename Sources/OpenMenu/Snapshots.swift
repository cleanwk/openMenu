#if DEBUG
  import SwiftUI

  extension App {
    func snapshots() {
      var library = Library()
      for i in 0..<4 {
        library.save(
          Entry(
            kind: .link, title: ["Swift 官方文档", "Apple 设计指南", "GitHub", "Swift Package Index"][i],
            content: [
              "https://www.swift.org/documentation/", "https://developer.apple.com/design/",
              "https://github.com", "https://swiftpackageindex.com",
            ][i], category: "开发"))
      }
      library.save(Entry(title: "提炼会议纪要", content: "请整理下列会议录音的转写内容，提取关键决定和待办事项。", category: "日常工作"))
      library.save(Entry(title: "代码审查", content: "先阅读变更，列出可能的回归风险和验证办法。", category: "开发"))
      library.save(
        Entry(
          title: "中文润色",
          content:
            "请帮我润色下面的文字，保留作者原有的语气。\n\n具体要求\n1. 保留原文中的事实、数字和专有名词。\n2. 拆分过长的句子，删去重复表达。\n3. 遇到含义不清的地方，单独列出需要确认的问题。\n\n先给出修改后的完整版本，再简要说明关键改动。\n\n原文：\n",
          category: "写作", pinned: true))
      for name in ["light", "dark", "empty", "editor"] {
        let model = Model(file: nil, initial: name == "empty" ? Library() : library)
        model.shortcutActive = true
        if name == "editor" { model.draft = model.current }
        let view = NSHostingView(rootView: Palette(model: model))
        let window = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: 754, height: 490), styleMask: .borderless,
          backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
        window.contentView = view
        view.frame = window.contentLayoutRect
        window.display()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
          view.cacheDisplay(in: view.bounds, to: rep)
          try? rep.representation(using: .png, properties: [:])?.write(
            to: URL(fileURLWithPath: ".build/\(name).png"))
        }
      }
      NSApp.terminate(nil)
    }
  }
#endif
