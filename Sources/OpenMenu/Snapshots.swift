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
      library.save(
        Entry(kind: .link, title: "Apple Developer", content: "https://developer.apple.com"))
      library.save(Entry(title: "英文邮件校对", content: "检查这封邮件的语法和语气。"))
      library.save(Entry(title: "生成提交说明", content: "概括本次变更。"))
      library.save(Entry(kind: .link, title: "Swift.org", content: "https://swift.org"))
      NSApp.activate(ignoringOtherApps: true)
      for name in ["light", "dark", "empty", "editor", "new", "link", "night", "group"] {
        let model = Model(file: nil, initial: name == "empty" ? Library() : library)
        let window = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: 526, height: 465),
          styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered,
          defer: false)
        let toolbar = MenuToolbar(model)
        window.appearance = NSAppearance(
          named: name == "dark" || name == "night" ? .darkAqua : .aqua)
        let view: NSView
        if ["light", "dark", "empty"].contains(name) {
          toolbar.attach(window)
          window.contentView = NSHostingView(rootView: Organizer(model: model))
          view = window.contentView!.superview!
        } else {
          let host: NSView
          if name == "group" {
            host = NSHostingView(rootView: GroupEditor(model, name: "写作"))
          } else {
            let entry =
              name == "new" ? Entry() : name == "link" ? Entry(kind: .link) : model.current!
            host = NSHostingView(rootView: Editor(model: model, start: entry))
          }
          window.contentView = host
          window.setContentSize(host.fittingSize)
          view = host.superview!
        }
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.display()
        RunLoop.current.run(until: Date().addingTimeInterval(0.20))
        withExtendedLifetime(toolbar) {
          if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(
              to: URL(fileURLWithPath: ".build/\(name).png"))
          }
        }
        window.orderOut(nil)
      }
      NSApp.terminate(nil)
    }
  }
#endif
