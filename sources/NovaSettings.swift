//
//  NovaSettings.swift
//  Squirrel
//
//  Nova 的设置面板：输入方式、开关、使用说明、高级（设置文件夹、重新加载）。Rime 的方案选单不再露出来（Nova 只有一个方案），
//  原来放在选单里的开关都在这里改。
//
//  面板里的选择记在 UserDefaults，是唯一的来源：每个会话建好时、面板里改了之后，都按它设 Rime 的选项
//  （SquirrelInputController.applyNovaOptions）。第一次切到 Nova 时自动打开面板，先选输入方式。
//  高级用户照旧可以在用户目录里写 nova.custom.yaml，「重新加载设置」之后生效。
//

import AppKit
import SwiftUI

enum NovaOptions {
  static let changed = Notification.Name("NovaOptionsChanged")
  private static let layoutKey = "NovaLayout"
  private static let chosenKey = "NovaLayoutChosen"

  // 和 nova.schema.yaml 里那组单选开关的 options 一致，顺序也一致。
  static let layouts: [(id: String, name: String, hint: String)] = [
    ("zrm", "自然码双拼", "Nova 的原生方案"),
    ("flypy", "小鹤双拼", ""),
    ("mspy", "微软双拼", "ing 是 ;"),
    ("sogou", "搜狗双拼", "ing 是 ;"),
    ("quanpin", "全拼", "可以只打声母，没打完也出候选")
  ]

  // 面板里的开关：Rime 选项名、说明。
  static let toggles: [(id: String, name: String)] = [
    ("full_shape", "全角字符"),
    ("ascii_punct", "中文状态下用英文标点"),
    ("english", "中英混输：打英文单词出英文（github、readme）"),
    ("quanpin_partial", "全拼补全：没打完也出候选"),
    ("fuzzy_zcs", "模糊音：平翘舌（zh/z、ch/c、sh/s）"),
    ("fuzzy_nasal", "模糊音：前后鼻音（an/ang、en/eng、in/ing、ian/iang、uan/uang）"),
    ("fuzzy_nl", "模糊音：n/l"),
    ("fuzzy_fh", "模糊音：f/h"),
    ("fuzzy_rl", "模糊音：r/l")
  ]

  // 只用来分组显示；模糊音和全拼补全都默认关，用户在设置里打开。
  private static let fuzzyToggles: Set<String> = ["fuzzy_zcs", "fuzzy_nasal", "fuzzy_nl", "fuzzy_fh", "fuzzy_rl"]

  static func isFuzzy(_ id: String) -> Bool { fuzzyToggles.contains(id) }

  static var layout: String {
    get { UserDefaults.standard.string(forKey: layoutKey) ?? "zrm" }
    set {
      UserDefaults.standard.set(newValue, forKey: layoutKey)
      UserDefaults.standard.set(true, forKey: chosenKey)
      NotificationCenter.default.post(name: changed, object: nil)
    }
  }

  static var layoutChosen: Bool { UserDefaults.standard.bool(forKey: chosenKey) }

  // 没设过时默认开的开关。其余没设过就是关。
  private static let defaultOn: Set<String> = ["english"]

  static func toggle(_ id: String) -> Bool {
    let key = "NovaOption.\(id)"
    guard UserDefaults.standard.object(forKey: key) != nil else { return defaultOn.contains(id) }
    return UserDefaults.standard.bool(forKey: key)
  }

  static func setToggle(_ id: String, _ value: Bool) {
    UserDefaults.standard.set(value, forKey: "NovaOption.\(id)")
    NotificationCenter.default.post(name: changed, object: nil)
  }

  // 候选里的光标移动：每个动作从几组键里选一组，存在 NovaHotkey.<动作>，设给 Rime 的是 kb_<动作>_<预设>，
  // 见 lua/nova_hotkeys.lua。不提供 Control+←/→：macOS 用它切桌面。
  struct HotkeyAction {
    let id: String
    let name: String
    let presets: [(id: String, name: String)]
    let fallback: String
    // lua 认的全部预设（包括这里不提供的），没选的都设成假，Rime 才不会用 lua 里的默认。
    let rimePresets: [String]
  }

  static let hotkeyActions: [HotkeyAction] = [
    HotkeyAction(id: "letter", name: "移一个字母",
                 presets: [("plain", "← →"), ("alt", "⌥← ⌥→"), ("shift", "⇧← ⇧→")],
                 fallback: "plain", rimePresets: ["plain", "alt", "ctrl", "shift"]),
    HotkeyAction(id: "syllable", name: "移一个音节",
                 presets: [("plain", "← →"), ("alt", "⌥← ⌥→"), ("shift", "⇧← ⇧→")],
                 fallback: "alt", rimePresets: ["plain", "alt", "ctrl", "shift"]),
    HotkeyAction(id: "focus", name: "移到后一个 / 前一个词",
                 presets: [("tab", "Tab ⇧Tab"), ("plain", "→ ←"), ("alt", "⌥→ ⌥←"), ("shift", "⇧→ ⇧←")],
                 fallback: "tab", rimePresets: ["tab", "shift", "alt", "ctrl", "plain"]),
    HotkeyAction(id: "resize", name: "候选列中词组切分调整",
                 presets: [("brackets", "[ ]"), ("comma", ", .（这时 , . 不翻页）")],
                 fallback: "brackets", rimePresets: ["brackets", "comma", "shift"])
  ]

  // 几组方向键之间会撞：plain、alt、shift 是同一组键时不能分给两个动作。
  static func hotkey(_ action: String) -> String {
    guard let item = hotkeyActions.first(where: { $0.id == action }) else { return "" }
    let saved = UserDefaults.standard.string(forKey: "NovaHotkey.\(action)") ?? ""
    return item.presets.contains { $0.id == saved } ? saved : item.fallback
  }

  // 被别的动作占着时返回那个动作的名字，不改。
  @discardableResult
  static func setHotkey(_ action: String, _ preset: String) -> String? {
    if let other = hotkeyActions.first(where: { $0.id != action && hotkey($0.id) == preset }) {
      return other.name
    }
    UserDefaults.standard.set(preset, forKey: "NovaHotkey.\(action)")
    NotificationCenter.default.post(name: changed, object: nil)
    return nil
  }

  static func hotkeyName(_ action: String, _ preset: String) -> String {
    hotkeyActions.first { $0.id == action }?.presets.first { $0.id == preset }?.name ?? preset
  }

  // 要设给 Rime 的所有选项。单选组每一项都设，选中的为真。
  static var all: [(String, Bool)] {
    let current = layout
    let keys = hotkeyActions.flatMap { item in
      let chosen = hotkey(item.id)
      return item.rimePresets.map { ("kb_\(item.id)_\($0)", $0 == chosen) }
    }
    return layouts.map { ($0.id, $0.id == current) } + toggles.map { ($0.id, toggle($0.id)) } + keys
      + [(expandAltsOption, expandAlts), (auxHintsOption, auxHints)]
  }
}

final class NovaSettingsWindow: NSObject, NSWindowDelegate {
  static let shared = NovaSettingsWindow()
  private var window: NSWindow?

  func show(tab: NovaSettingsView.Tab = .layout) {
    if window == nil {
      let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
                            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
      window.title = "Nova 设置"
      window.isReleasedWhenClosed = false
      window.delegate = self
      window.level = .floating
      self.window = window
    }
    window?.contentView = NSHostingView(rootView: NovaSettingsView(tab: tab))
    window?.center()
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    // 第一次打开时没选就关掉，也算选了默认的自然码，不再每次弹。
    if !NovaOptions.layoutChosen { NovaOptions.layout = NovaOptions.layout }
  }
}

struct NovaSettingsView: View {
  enum Tab: Hashable { case layout, options, appearance, phrases, help, advanced }
  @State var tab: Tab

  var body: some View {
    TabView(selection: $tab) {
      LayoutTab().tabItem { Text("输入方式") }.tag(Tab.layout)
      OptionsTab().tabItem { Text("选项") }.tag(Tab.options)
      NovaAppearanceTab().tabItem { Text("外观") }.tag(Tab.appearance)
      NovaUserDictTab().tabItem { Text("用户词库") }.tag(Tab.phrases)
      HelpTab().tabItem { Text("使用说明") }.tag(Tab.help)
      AdvancedTab().tabItem { Text("高级") }.tag(Tab.advanced)
    }
    .padding(16)
    .frame(width: 600, height: 560)
  }
}

private struct LayoutTab: View {
  @State private var layout = NovaOptions.layout
  private let firstRun = !NovaOptions.layoutChosen

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if firstRun {
        Text("欢迎使用 Nova").font(.title2).bold()
        Text("先选你习惯的打法。以后随时可以在菜单栏的 Nova 菜单 → 设置里改。")
          .foregroundColor(.secondary)
      }
      Picker("", selection: $layout) {
        ForEach(NovaOptions.layouts, id: \.id) { item in
          HStack {
            Text(item.name)
            if !item.hint.isEmpty { Text(item.hint).foregroundColor(.secondary) }
          }.tag(item.id)
        }
      }
      .pickerStyle(.radioGroup)
      .labelsHidden()
      .onChange(of: layout) { NovaOptions.layout = $0 }
      Text("试一下：选好后打「你好世界」。双拼和全拼学到的词互通，切换不会丢。")
        .foregroundColor(.secondary)
      Spacer()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(8)
  }
}

private struct OptionsTab: View {
  @State private var values = Dictionary(uniqueKeysWithValues: NovaOptions.toggles.map { ($0.id, NovaOptions.toggle($0.id)) })

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        ForEach(NovaOptions.toggles.indices, id: \.self) { index in
          if NovaOptions.isFuzzy(NovaOptions.toggles[index].id)
            && (index == 0 || !NovaOptions.isFuzzy(NovaOptions.toggles[index - 1].id)) {
            Text("模糊音（全拼）").font(.headline).padding(.top, 4)
          }
          Toggle(NovaOptions.toggles[index].name, isOn: Binding(
            get: { values[NovaOptions.toggles[index].id] ?? false },
            set: {
              values[NovaOptions.toggles[index].id] = $0
              NovaOptions.setToggle(NovaOptions.toggles[index].id, $0)
            }))
        }
        Divider()
        NovaHotkeySection()
        Divider()
        Text("中英切换：单按 Shift。").foregroundColor(.secondary)
        Divider()
        NovaAuxSection()
        Divider()
        NovaFrontendSection()
        Spacer()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(8)
    }
  }
}

// 候选里的光标移动：每个动作一个下拉菜单。两个动作不能用同一组键，被占着的选项变灰，
// 选了也不生效并提示。
private struct NovaHotkeySection: View {
  @State private var chosen = Dictionary(uniqueKeysWithValues: NovaOptions.hotkeyActions.map { ($0.id, NovaOptions.hotkey($0.id)) })
  @State private var warning = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("候选里的光标移动").font(.headline)
      ForEach(NovaOptions.hotkeyActions, id: \.id) { action in
        HStack {
          Text(action.name).frame(width: 190, alignment: .leading)
          NovaPopUp(items: action.presets.map { preset in
            (preset.id, preset.name,
             !NovaOptions.hotkeyActions.contains { $0.id != action.id && chosen[$0.id] == preset.id })
          }, selection: chosen[action.id] ?? action.fallback) { preset in
            if let other = NovaOptions.setHotkey(action.id, preset) {
              warning = "「\(NovaOptions.hotkeyName(action.id, preset))」已经用于「\(other)」，先给那一项换一组键。"
            } else {
              warning = ""
            }
            chosen[action.id] = NovaOptions.hotkey(action.id)
          }
          .frame(width: 220)
        }
      }
      if !warning.isEmpty { Text(warning).foregroundColor(.orange) }
      Text("光标停在拼音中间时，删字母、补字母都会按新拼音重新出字。")
        .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }
}

// 定宽下拉菜单。SwiftUI 的 Picker 按最长的选项定宽，几行对不齐，所以用 NSPopUpButton。
// items 是 (id, 显示名, 可选)，被别的动作占着的项变灰。
private struct NovaPopUp: NSViewRepresentable {
  let items: [(id: String, name: String, enabled: Bool)]
  let selection: String
  let onChange: (String) -> Void

  func makeNSView(context: Context) -> NSPopUpButton {
    let button = NSPopUpButton(frame: .zero, pullsDown: false)
    button.autoenablesItems = false
    button.target = context.coordinator
    button.action = #selector(Coordinator.changed(_:))
    return button
  }

  func updateNSView(_ button: NSPopUpButton, context: Context) {
    context.coordinator.parent = self
    button.removeAllItems()
    for item in items {
      button.addItem(withTitle: item.name)
      button.lastItem?.representedObject = item.id
      button.lastItem?.isEnabled = item.enabled || item.id == selection
    }
    if let index = items.firstIndex(where: { $0.id == selection }) { button.selectItem(at: index) }
  }

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  final class Coordinator: NSObject {
    var parent: NovaPopUp
    init(_ parent: NovaPopUp) { self.parent = parent }
    @objc func changed(_ button: NSPopUpButton) {
      guard let id = button.selectedItem?.representedObject as? String else { return }
      parent.onChange(id)
    }
  }
}

private struct HelpTab: View {
  private let sections: [(String, [(String, String)])] = [
    ("打字", [
      ("整句", "连着打，空格整句上屏。输入框里是首选整句，面板里是原始字母。"),
      ("没打完的音节", "全拼在设置 → 选项打开「全拼补全」后，可以只打一半：m、muq、zhon 都出候选，空格直接上屏补全结果。双拼仍按完整音节。"),
      ("模糊音", "全拼支持平翘舌、前后鼻音、n/l、f/h、r/l，在设置 → 选项里可以打开。"),
      ("中英切换", "单按 Shift。以大写字母开头直接打英文。"),
      ("邮箱、网址", "照常打 abc@qq.com、www.x.cn，整段原样上屏。")
    ]),
    ("改错", [
      ("橙色、紫色的词", "紫色是 Nova 替你改过的词，橙色多是打错了键。备选在下面，按数字改；; 等于 1。"),
      ("移到某个词", "←/→ 逐个字母，⌥←/⌥→ 按音节跳，Tab 往后跳一个词，Shift+Tab 往前。焦点词是黄底。这些键可以在「选项」里换。"),
      ("换焦点词", "↓/↑ 换成下一个、上一个备选；-/= 或滚轮翻页。"),
      ("切分错了", "焦点词上按 [ 让出最后一个字给右边，按 ] 把右边第一个字并进来（可在「选项」里换成 , .）。"),
      ("打错键", "编码不成立时，卡住的那段显示成橙色字母，备选是改一个键后的写法。"),
      ("删掉学错的词", "焦点词上按 Shift+Delete 或 Control+K。")
    ]),
    ("面板和输入框", [
      ("拼音字母行", "设置 → 外观。面板顶上（面板在光标上方时是底下）那行字母，带光标和每个词的下划线，可以点着移光标。只有打开「拼音直接在输入框内联显示」后才能关掉它（输入框里已经有拼音了），省一行；只打了一个字母时照旧显示。"),
      ("候选布局", "设置 → 外观。堆叠是 Nova 的词块树：逐词显示、标色，可以逐词改错。横排像常见输入法：打字时直接显示一行候选，数字键选、= / - 翻页，没有词块和逐词改错。"),
      ("每页候选数", "设置 → 外观，1 到 9。候选列表每页几项，= / - 翻页。改完自动重新加载，一秒左右生效。词块的备选每页固定 6 个。"),
      ("始终展开备选", "设置 → 外观。最后打的词直接列出备选，按数字就能换，适合常要改最后一个词的人；关着时按 Tab 再看备选，面板更矮。"),
      ("内联显示拼音", "设置 → 外观。拼音直接写进输入框，像系统输入法那样。有的应用不支持，显示错乱时关掉，回到输入框里留一个全角空格、拼音在面板里的样子。")
    ]),
    ("快捷输入", [
      ("日期、时间、星期", "orq、osj、oxq"),
      ("表情", "obq"),
      ("符号", "o 加类别名，如 ofh、osx、ojt；也可以打 /fh、/sx。"),
      ("辅助码", "音节后面打大写字母（形码），筛同音字；也可以先按 ` 再打两个小写字母，ni`re 和 niRE 一样。默认自然码形码，可在「选项」里换成小鹤或墨奇。")
    ]),
    ("反馈问题", [
      ("导出日志", "设置 → 高级 →「导出日志」，桌面上会多一个「Nova-日志-日期.zip」，提 GitHub issue 时附上。"),
      ("zip 里有什么", "最近 7 天的日志（部署、加载、报错），和一份 info.txt：Nova 和 macOS 版本、芯片、内存、显示器、深浅色、双拼方案和各项设置、输入法状态。"),
      ("会抹掉的", "日志里出现的词和编码、家目录路径、机器名和用户名、installation id。"),
      ("不导出的", "用户词库、nova_picked、nova_pairs 和用户文件夹里的其他文件；按键和上屏的文字本来就不进日志。发之前可以先解压看一遍。")
    ]),
    ("颜色", [
      ("蓝", "有把握"),
      ("橙", "没把握，多在打错键时出现"),
      ("紫", "Nova 结合上下文改过的词，值得看一眼"),
      ("绿", "你选过的词，还能再改"),
      ("黄底", "当前焦点")
    ])
  ]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        ForEach(sections, id: \.0) { section in
          VStack(alignment: .leading, spacing: 6) {
            Text(section.0).font(.headline)
            ForEach(section.1, id: \.0) { row in
              HStack(alignment: .top, spacing: 12) {
                Text(row.0).frame(width: 110, alignment: .leading).foregroundColor(.secondary)
                Text(row.1).fixedSize(horizontal: false, vertical: true)
              }
            }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(8)
    }
  }
}

// MARK: - 自定义短语

// 用户目录的 nova_phrases.txt，lua/nova_phrases.lua 读：每行 `内容<Tab>编码`，编码只能是小写字母，
// 整段输入正好等于编码时这条排第一。第三列（权重）可有可无。# 开头的行是注释。
// Lua 打字时最多每 2 秒看一次文件，存完不用重新部署。
enum NovaPhrases {
  struct Entry: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var code: String
    // 编码后面原有的内容（`\t权重`），原样写回。
    var rest = ""

    var codeValid: Bool { !code.isEmpty && code.allSatisfy { ("a"..."z").contains($0) } }
    var textValid: Bool { !text.isEmpty && !text.contains("\t") && !text.contains("\n") && !text.hasPrefix("#") }
    var valid: Bool { codeValid && textValid }
  }

  static var url: URL { SquirrelApp.userDir.appending(component: "nova_phrases.txt") }

  // 不是短语的行（注释、写错的行）留在 others，存的时候放在最前面，不丢。
  static func load() -> (entries: [Entry], others: [String]) {
    guard let content = try? String(contentsOf: url, encoding: .utf8) else { return ([], []) }
    var entries = [Entry](), others = [String]()
    for line in content.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r" }).map(String.init) {
      let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
      var entry = Entry(text: parts.first ?? "", code: parts.count > 1 ? parts[1] : "")
      if parts.count > 2 { entry.rest = "\t" + parts[2] }
      if !line.hasPrefix("#") && parts.count >= 2 && entry.valid {
        entries.append(entry)
      } else {
        others.append(line)
      }
    }
    return (entries, others)
  }

  static func save(_ entries: [Entry], others: [String]) throws {
    let lines = others + entries.filter(\.valid).map { $0.text + "\t" + $0.code + $0.rest }
    try FileManager.default.createDirectory(at: SquirrelApp.userDir, withIntermediateDirectories: true)
    try (lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
  }
}

extension NovaPhrases {
  // 英文词组的编码：去掉空格和标点，只留小写字母（import wizard → importwizard）。中文内容得不到编码，返回空。
  static func code(for text: String) -> String {
    text.lowercased().filter { ("a"..."z").contains($0) }
  }
}

// MARK: - 学过的词

// 用户目录的 nova_picked.txt（lua/nova_picked.lua 记）：用户在词块或列表里改选过的词（每行一个词）和单字
// （`编码<Tab>字`，编码是内部的自然码双拼）。后记的在后面，最多 5000 条。整句里同样编码的块优先用最近选的。
// 这里只列出和删除。删的时候重读文件再写，Lua 那边改之前也会重读，两边不会互相覆盖。
enum NovaPicked {
  struct Item: Identifiable, Hashable {
    let line: String
    var id: String { line }
    var text: String { line.split(separator: "\t").last.map(String.init) ?? line }
    var code: String? { line.contains("\t") ? line.split(separator: "\t").first.map(String.init) : nil }
  }

  static var url: URL { SquirrelApp.userDir.appending(component: "nova_picked.txt") }

  private static func lines() -> [String] {
    guard let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    return content.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r" }).map(String.init)
  }

  // 最近选的在前。
  static func load() -> [Item] { lines().reversed().map(Item.init) }

  static func remove(_ removed: Set<String>) throws {
    let kept = lines().filter { !removed.contains($0) }
    try (kept.isEmpty ? "" : kept.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
  }
}

// MARK: - 用户词库页

struct NovaUserDictTab: View {
  enum Pane: Hashable { case added, learned }
  @State var pane = Pane.added

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Picker("", selection: $pane) {
        Text("我加的词").tag(Pane.added)
        Text("学过的词").tag(Pane.learned)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .frame(width: 240)
      switch pane {
      case .added: NovaPhrasesPane()
      case .learned: NovaPickedPane()
      }
    }
    .padding(8)
  }
}

private struct NovaPhrasesPane: View {
  @State private var entries = [NovaPhrases.Entry]()
  @State private var others = [String]()
  @State private var saved = [NovaPhrases.Entry]()
  @State private var message = ""
  @State private var loaded = false
  // 快速添加：编码跟着内容自动生成，用户改过编码就不再跟。
  @State private var newText = ""
  @State private var newCode = ""
  @State private var codeEdited = false

  private var dirty: Bool { entries.map { [$0.text, $0.code] } != saved.map { [$0.text, $0.code] } }
  private var invalidCount: Int { entries.filter { !$0.valid && !($0.text.isEmpty && $0.code.isEmpty) }.count }
  private var newEntry: NovaPhrases.Entry { .init(text: newText.trimmingCharacters(in: .whitespaces), code: newCode) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("打出编码（就是你按的字母），内容排在候选第一位，空格上屏。英文词组只填内容，编码自动生成：import wizard 的编码是 importwizard，连着打完这串字母就出来，大小写和空格照内容上屏。中文词、邮箱、地址这类要自己填编码（小写字母），比如 wdgs。")
        .fixedSize(horizontal: false, vertical: true).foregroundColor(.secondary)
      HStack {
        TextField("添加词组，比如 import wizard", text: Binding(
          get: { newText },
          set: {
            newText = $0
            if !codeEdited { newCode = NovaPhrases.code(for: $0) }
          }))
          .textFieldStyle(.roundedBorder)
          .onSubmit(add)
        TextField("编码", text: Binding(
          get: { newCode },
          set: {
            newCode = $0
            codeEdited = !$0.isEmpty && $0 != NovaPhrases.code(for: newText)
          }))
          .textFieldStyle(.roundedBorder)
          .frame(width: 140)
          .foregroundColor(newCode.isEmpty || newEntry.codeValid ? .primary : .red)
          .onSubmit(add)
        Button("添加", action: add).disabled(!newEntry.valid)
      }
      Divider()
      HStack {
        Text("内容").frame(maxWidth: .infinity, alignment: .leading)
        Text("编码").frame(width: 140, alignment: .leading)
        Spacer().frame(width: 24)
      }
      .font(.callout).foregroundColor(.secondary)
      ScrollView {
        VStack(spacing: 6) {
          ForEach($entries) { $entry in
            HStack {
              TextField("内容", text: $entry.text)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: .infinity)
              TextField("编码", text: $entry.code)
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)
                .foregroundColor(entry.code.isEmpty || entry.codeValid ? .primary : .red)
              Button {
                entries.removeAll { $0.id == entry.id }
              } label: {
                Image(systemName: "minus.circle")
              }
              .buttonStyle(.borderless)
              .help("删除这条")
              .frame(width: 24)
            }
          }
          if entries.isEmpty {
            Text("还没有加过词。在上面填好点「添加」。").foregroundColor(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
          }
        }
        .padding(.vertical, 2)
      }
      if invalidCount > 0 {
        Text("有 \(invalidCount) 条没填完或编码不是小写字母，保存时会跳过。内容不能有 Tab，也不能以 # 开头。")
          .font(.callout).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Button("保存修改") { save() }.keyboardShortcut("s", modifiers: .command).disabled(!dirty)
        Button("还原") { reload() }.disabled(!dirty)
        Spacer()
        Text(dirty ? "有改动未保存" : message).font(.callout).foregroundColor(.secondary)
      }
    }
    .onAppear { if !loaded { reload(); loaded = true } }
  }

  // 快速添加直接存盘：不用再点保存。列表里没保存的改动一起存。
  private func add() {
    guard newEntry.valid else { return }
    entries.append(newEntry)
    newText = ""
    newCode = ""
    codeEdited = false
    save()
  }

  private func reload() {
    let result = NovaPhrases.load()
    entries = result.entries
    saved = result.entries
    others = result.others
    message = ""
  }

  private func save() {
    do {
      try NovaPhrases.save(entries, others: others)
      entries = entries.filter { $0.valid }
      saved = entries
      message = "已保存，打字时一两秒内生效"
    } catch {
      message = "保存失败：\(error.localizedDescription)"
    }
  }
}

private struct NovaPickedPane: View {
  @State private var items = [NovaPicked.Item]()
  @State private var query = ""
  @State private var message = ""
  @State private var loaded = false

  private var shown: [NovaPicked.Item] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    return q.isEmpty ? items : items.filter { $0.text.lowercased().contains(q) || ($0.code ?? "").hasPrefix(q) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("你在词块或候选列表里改选过的词和字。下次打同样的拼音，整句里直接用最近选的写法。删掉一条，就照词库原来的排序。单字后面的字母是它的编码（内部按自然码双拼记）。")
        .fixedSize(horizontal: false, vertical: true).foregroundColor(.secondary)
      HStack {
        TextField("搜索", text: $query).textFieldStyle(.roundedBorder).frame(width: 220)
        Spacer()
        Text("共 \(items.count) 条").font(.callout).foregroundColor(.secondary)
        Button("刷新") { reload() }
      }
      // List 只画看得见的行，几千条也不卡。
      List(shown) { item in
        HStack {
          Text(item.text)
          if let code = item.code { Text(code).font(.callout).foregroundColor(.secondary) }
          Spacer()
          Button {
            remove(item)
          } label: {
            Image(systemName: "minus.circle")
          }
          .buttonStyle(.borderless)
          .help("删掉，不再优先")
        }
      }
      .overlay {
        if shown.isEmpty {
          Text(items.isEmpty ? "还没有学过的词。打字时在词块或列表里改选一个词，它就会出现在这里。" : "没有找到")
            .foregroundColor(.secondary).padding()
        }
      }
      if !message.isEmpty { Text(message).font(.callout).foregroundColor(.secondary) }
    }
    .onAppear { if !loaded { reload(); loaded = true } }
  }

  private func reload() {
    items = NovaPicked.load()
    message = ""
  }

  private func remove(_ item: NovaPicked.Item) {
    do {
      try NovaPicked.remove([item.line])
      items.removeAll { $0 == item }
      message = "已删掉「\(item.text)」，打字时几秒内生效"
    } catch {
      message = "删除失败：\(error.localizedDescription)"
    }
  }
}

private struct AdvancedTab: View {
  @State private var exporting = false
  @State private var exportMessage = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      GroupBox("自定义") {
        VStack(alignment: .leading, spacing: 8) {
          Text("设置文件夹里的 nova.custom.yaml 可以覆盖方案的任何设置，改完点「重新加载设置」。自己加的词和学过的词在「用户词库」页里（文件是 nova_phrases.txt、nova_picked.txt）。")
            .fixedSize(horizontal: false, vertical: true).foregroundColor(.secondary)
          HStack {
            Button("打开设置文件夹") { NSWorkspace.shared.open(SquirrelApp.userDir) }
            Button("重新加载设置") { NSApp.squirrelAppDelegate.deploy() }
            Button("打开日志") { NSWorkspace.shared.open(SquirrelApp.logDir) }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
      }
      GroupBox("反馈问题") {
        VStack(alignment: .leading, spacing: 8) {
          Text("把最近 7 天的日志和系统信息（版本、显示器、各项设置）打成一个 zip 放到桌面。日志里出现的词、家目录路径和机器名会被抹掉；用户词库和打过的字不导出。发之前可以先解压看一遍。")
            .fixedSize(horizontal: false, vertical: true).foregroundColor(.secondary)
          HStack {
            Button("导出日志") { exportLogs() }.disabled(exporting)
          }
          if !exportMessage.isEmpty {
            Text(exportMessage).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
      }
      Spacer()
    }
    .padding(8)
  }

  // 日志一般只有几百 KB，直接在主线程做（要读 NSScreen），按钮按下到出结果不到一秒。
  private func exportLogs() {
    exporting = true
    defer { exporting = false }
    do {
      let result = try NovaLogExport.export()
      NSWorkspace.shared.activateFileViewerSelecting([result.zip])
      exportMessage = "已导出到桌面：\(result.zip.lastPathComponent)。提 GitHub issue 时把它拖进去作附件。"
    } catch {
      exportMessage = error.localizedDescription
    }
  }
}
