import SwiftUI

struct Editor: View {
  @ObservedObject var model: Model
  let start: Entry
  @State private var item: Entry
  @State private var confirm = false
  @State private var creating = false
  @State private var name = ""
  @FocusState private var focus: Field?
  enum Field { case body, group }
  init(model: Model, start: Entry) {
    self.model = model
    self.start = start
    _item = State(initialValue: start)
  }
  var editing: Bool { model.library.entries.contains { $0.id == item.id } }
  var prompt: Bool { item.kind == .prompt }
  var title: String {
    prompt ? (editing ? L("编辑提示词") : L("新建提示词")) : (editing ? L("编辑链接") : L("收藏链接"))
  }
  func cancel() {
    if item != start || (creating && !name.isEmpty) { confirm = true } else { model.draft = nil }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(title).font(.headline)
      Form {
        TextField(
          L("名称"), text: $item.title,
          prompt: Text(item.suggestedTitle.isEmpty ? L("标题（可留空）") : item.suggestedTitle))
        if !prompt {
          TextField(L("网址"), text: $item.content, prompt: Text("https://example.com")).focused(
            $focus, equals: .body)
          if !item.content.isEmpty && item.url == nil {
            LabeledContent("") {
              Text(L("请输入有效的 http 或 https 网址")).foregroundStyle(.red).font(.callout)
            }
          }
        }
        Picker(
          L("分类"),
          selection: Binding(
            get: { creating ? nil : Optional(item.category) },
            set: { value in
              creating = value == nil
              if let value { item.category = value }
            })
        ) {
          Text(L("未分类")).tag(Optional(""))
          ForEach(model.library.categories, id: \.self) { Text($0).tag(Optional($0)) }
          Divider()
          Text(L("新建分类…")).tag(nil as String?)
        }
        if creating {
          TextField(L("分类名称"), text: $name).focused($focus, equals: .group).onAppear {
            focus = .group
          }
        }
      }.formStyle(.columns).textFieldStyle(.roundedBorder)
      if prompt {
        VStack(alignment: .leading, spacing: 6) {
          Text(L("正文")).font(.body)
          TextEditor(text: $item.content)
            .font(.system(size: 14)).lineSpacing(4).focused($focus, equals: .body)
            .scrollContentBackground(.hidden).padding(7).frame(height: 184)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.quaternary))
            .accessibilityLabel(L("正文"))
        }
      }
      HStack {
        Spacer()
        Button(L("取消"), action: cancel).keyboardShortcut(.cancelAction)
        Button(editing ? L("保存") : L("添加")) {
          var updated = item
          if creating { updated.category = name.trim }
          model.save(updated)
        }.keyboardShortcut(.defaultAction).disabled(!item.valid || (creating && name.trim.isEmpty))
      }
    }.frame(width: 438).padding(20).autocorrectionDisabled()
      .onAppear { focus = .body }
      .interactiveDismissDisabled()
      .alert(L("放弃未保存的修改？"), isPresented: $confirm) {
        Button(L("继续编辑"), role: .cancel) {}
        Button(L("放弃"), role: .destructive) { model.draft = nil }
      }
      .problemAlert(model)
  }
}

struct GroupEditor: View {
  @ObservedObject var model: Model
  let original: String
  @State private var name: String
  @State private var submenu: Bool
  init(_ model: Model, name: String) {
    self.model = model
    self.original = name
    _name = State(initialValue: name)
    _submenu = State(initialValue: model.library.submenus?.contains(name) == true)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text(original.isEmpty ? L("新建分组") : L("编辑分组")).font(.headline)
      Form {
        TextField(L("名称"), text: $name)
        Picker(L("显示为"), selection: $submenu) {
          Text(L("分区")).tag(false)
          Text(L("子菜单")).tag(true)
        }
      }.formStyle(.columns).textFieldStyle(.roundedBorder)
      HStack {
        Spacer()
        Button(L("取消")) { model.groupName = nil }.keyboardShortcut(.cancelAction)
        Button(original.isEmpty ? L("添加") : L("保存")) {
          if model.change({ $0.setGroup(original, name: name, submenu: submenu) }) {
            if model.scope.category == original { model.scope.category = name.trim }
            model.groupName = nil
          }
        }.keyboardShortcut(.defaultAction).disabled(
          name.trim.isEmpty
            || (name.trim != original && model.library.categories.contains(name.trim)))
      }
    }.frame(width: 326).padding(20).problemAlert(model)
  }
}
