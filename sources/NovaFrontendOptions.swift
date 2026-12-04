//
//  NovaFrontendOptions.swift
//  Squirrel
//
//  设置面板里由前端自己处理、不是 Rime 开关的选项。yaml 里有对应项的，面板里没动过时照旧按 yaml，
//  动过以后按面板（值为 nil 表示没动过）：
//  - 内嵌候选（nova-macos#26）：首选直接显示在输入框里，代替全角空格占位。style/inline_candidate。
//  - 内联预编辑：拼音直接写进输入框。style/inline_preedit，默认关（输入框里只留全角空格占位）。
//    app_options 里按应用设的 inline / no_inline 照旧优先。
//  - 字母行：有词块或候选时面板里画不画拼音字母行。style/show_letters，默认画。只在拼音内联显示时才能关
//    （NovaPanel.pinyinInline），不然拼音哪儿都看不到。
//  - 候选布局：stacked 是 Nova 的词块树（翻页打开的列表竖排）；linear 是列表模式，打字时不显示树，直接显示
//    横排的候选列表，数字键直接选（Rime 选项 list_mode）。style/candidate_list_layout。
//  - 每页候选数：menu/page_size。Rime 只在编译方案时读它，所以写进用户目录的 nova_settings.yaml
//    （nova.schema.yaml 用 __patch 引用），面板里改完停一秒自动重新加载设置。
//  - 大写锁定时单按 Shift 关大写、切中文（nova-macos#27，NovaCapsShift.swift）。默认关。
//  以上切换马上生效，都记在 UserDefaults，和 NovaOptions 其他选择一样。
//  「始终展开当前词的备选」是 Rime 选项 expand_alts（lua/nova_sentences.lua），「在候选旁显示辅助码」是 aux_hints
//  （lua/nova_aux_hints.lua），和其他开关一起在 NovaOptions.all 里设。
//

import AppKit
import SwiftUI

extension NovaOptions {
  private static let inlineCandidateKey = "NovaInlineCandidate"
  private static let inlinePreeditKey = "NovaInlinePreedit"
  private static let showLettersKey = "NovaShowLetters"
  private static let candidateListLayoutKey = "NovaCandidateListLayout"
  private static let pageSizeKey = "NovaPageSize"
  private static let capsShiftKey = "NovaCapsShiftToChinese"
  private static let shiftSwitchKey = "NovaShiftNoSwitch"

  // style/candidate_list_layout 的两个值。
  static let stackedLayout = "stacked"
  static let linearLayout = "linear"
  // 每页候选数的范围：数字键 1–9 选候选，超过 9 个就有选不到的。
  static let pageSizes = 1...9
  // Rime 选项名，和 lua/nova_sentences.lua 的 EXPAND_OPTION 一致。
  static let expandAltsOption = "expand_alts"
  // Rime 选项名，和 lua/nova_aux_hints.lua 的 OPTION 一致：单字候选旁显示辅助码。
  static let auxHintsOption = "aux_hints"
  // Rime 选项名，和 lua/nova_tree_keys.lua 的 LIST_MODE 一致：横排时为真，不显示树、直接显示候选列表。
  static let listModeOption = "list_mode"
  // 用户目录里设置面板写的 Rime 补丁，nova.schema.yaml 的 __patch 引用它（nova_settings:/patch?）。
  static let rimeSettingsFile = "nova_settings.yaml"

  private static func storedBool(_ key: String) -> Bool? {
    UserDefaults.standard.object(forKey: key) == nil ? nil : UserDefaults.standard.bool(forKey: key)
  }

  private static func store(_ value: Any?, _ key: String) {
    if let value {
      UserDefaults.standard.set(value, forKey: key)
    } else {
      UserDefaults.standard.removeObject(forKey: key)
    }
    NotificationCenter.default.post(name: changed, object: nil)
  }

  // nil：面板里没设过，按 yaml 的 style/inline_candidate。
  static var inlineCandidate: Bool? {
    get { storedBool(inlineCandidateKey) }
    set { store(newValue, inlineCandidateKey) }
  }

  // nil：按 yaml 的 style/inline_preedit。
  static var inlinePreedit: Bool? {
    get { storedBool(inlinePreeditKey) }
    set { store(newValue, inlinePreeditKey) }
  }

  // nil：按 yaml 的 style/show_letters。
  static var showLetters: Bool? {
    get { storedBool(showLettersKey) }
    set { store(newValue, showLettersKey) }
  }

  // nil：按 yaml 的 style/candidate_list_layout。只认 stackedLayout、linearLayout。
  static var candidateListLayout: String? {
    get {
      let value = UserDefaults.standard.string(forKey: candidateListLayoutKey)
      return value == stackedLayout || value == linearLayout ? value : nil
    }
    set { store(newValue, candidateListLayoutKey) }
  }

  // nil：按方案里的 menu/page_size（default.yaml 是 5，nova.custom.yaml 可以改）。
  static var pageSize: Int? {
    get {
      guard UserDefaults.standard.object(forKey: pageSizeKey) != nil else { return nil }
      return min(max(UserDefaults.standard.integer(forKey: pageSizeKey), pageSizes.lowerBound), pageSizes.upperBound)
    }
    set {
      UserDefaults.standard.set(newValue.map { min(max($0, pageSizes.lowerBound), pageSizes.upperBound) }, forKey: pageSizeKey)
      writeRimeSettings()
    }
  }

  // 方案编译好的 menu/page_size，也就是现在实际的每页候选数。
  static var rimePageSize: Int {
    let config = SquirrelConfig()
    defer { config.close() }
    guard config.open(schemaID: "nova", baseConfig: nil), let value = config.getDouble("menu/page_size") else { return 5 }
    return Int(value)
  }

  static var expandAlts: Bool {
    get { toggle(expandAltsOption) }
    set { setToggle(expandAltsOption, newValue) }
  }

  static var auxHints: Bool {
    get { toggle(auxHintsOption) }
    set { setToggle(auxHintsOption, newValue) }
  }

  // 单按 Shift 切换中英（默认开）。存的是「关掉」，没设过就是开。关掉后 Shift 只用来打大写和符号。
  static var shiftSwitchesMode: Bool {
    get { !UserDefaults.standard.bool(forKey: shiftSwitchKey) }
    set { UserDefaults.standard.set(!newValue, forKey: shiftSwitchKey) }
  }

  static var capsShiftToChinese: Bool {
    get { UserDefaults.standard.bool(forKey: capsShiftKey) }
    set { UserDefaults.standard.set(newValue, forKey: capsShiftKey) }
  }

  // 把要 Rime 编译方案时才读的选项写进 nova_settings.yaml。面板里没设过的项不写，都没设过就删掉文件，
  // 回到 default.yaml / nova.custom.yaml 的值。重新加载设置（deploy）之前也调一次，文件被删了能补回来。
  // 返回文件是否变了：变了要重新加载设置才生效。
  @discardableResult
  static func writeRimeSettings() -> Bool {
    let url = SquirrelApp.userDir.appending(component: rimeSettingsFile)
    var patch = [String]()
    if let pageSize { patch.append("  menu/page_size: \(pageSize)") }
    let text: String? = patch.isEmpty ? nil : """
      # 由 Nova 设置面板生成，改设置时会整个重写，不要手改。想自己改方案请写 nova.custom.yaml。
      patch:
      \(patch.joined(separator: "\n"))

      """
    let old = try? String(contentsOf: url, encoding: .utf8)
    guard old != text else { return false }
    do {
      if let text {
        try text.write(to: url, atomically: true, encoding: .utf8)
      } else {
        try FileManager.default.removeItem(at: url)
      }
    } catch {
      print("nova settings: cannot write \(url.path): \(error)")
    }
    return true
  }
}

struct NovaFrontendSection: View {
  @State private var inlineCandidate = NovaOptions.inlineCandidate
    ?? (NSApp.squirrelAppDelegate.panel?.inlineCandidate ?? false)
  @State private var capsShift = NovaOptions.capsShiftToChinese
  @State private var shiftSwitch = NovaOptions.shiftSwitchesMode

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("输入框与按键").font(.headline)
      Toggle("内嵌候选：首选直接显示在输入框里（代替全角空格占位）", isOn: Binding(
        get: { inlineCandidate },
        set: {
          inlineCandidate = $0
          NovaOptions.inlineCandidate = $0
        }))
      Toggle("单按 Shift 切换中英文", isOn: Binding(
        get: { shiftSwitch },
        set: {
          shiftSwitch = $0
          NovaOptions.shiftSwitchesMode = $0
        }))
      Text("关掉后单按 Shift 不再切换，Shift 只用来打大写字母和符号。切换中英文可以用大写锁定（系统设置里没让它切换输入法时），或者切到别的输入法。")
        .font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
      Toggle("大写锁定时单按 Shift：关掉大写锁定，切回中文", isOn: Binding(
        get: { capsShift },
        set: {
          capsShift = $0
          NovaOptions.capsShiftToChinese = $0
        }))
    }
  }
}

// 外观页里和候选面板布局有关的选项。onChange：面板选项变了，外观页据此重画预览。
struct NovaPanelSection: View {
  var onChange: () -> Void = {}
  @State private var inlinePreedit = NovaOptions.inlinePreedit
    ?? (NSApp.squirrelAppDelegate.panel?.inlinePreedit ?? false)
  @State private var showLetters = NovaOptions.showLetters
    ?? (NSApp.squirrelAppDelegate.panel?.configShowLetters ?? true)
  @State private var layout = NovaOptions.candidateListLayout
    ?? ((NSApp.squirrelAppDelegate.panel?.configLinear ?? false) ? NovaOptions.linearLayout : NovaOptions.stackedLayout)
  @State private var pageSize = NovaOptions.pageSize ?? NovaOptions.rimePageSize
  // 每页候选数要 Rime 重新编译方案才生效：停手一会儿后自动重新加载，连按几下只加载一次。
  @State private var pageSizeReload: DispatchWorkItem?
  @State private var pageSizeApplied = false
  @State private var expandAlts = NovaOptions.expandAlts
  @State private var auxHints = NovaOptions.auxHints

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("候选面板").font(.headline)
      Toggle("拼音直接在输入框内联显示", isOn: Binding(
        get: { inlinePreedit },
        set: {
          inlinePreedit = $0
          NovaOptions.inlinePreedit = $0
          onChange()
        }))
      note("关着时输入框里只留一个全角空格占位，拼音在面板的字母行里。有的应用不支持内联预编辑，打开后显示异常就关掉。终端等应用按应用单独设置，不受这项影响。")
      Toggle("在候选面板中显示拼音字母行", isOn: Binding(
        get: { showLetters || !inlinePreedit },
        set: {
          showLetters = $0
          NovaOptions.showLetters = $0
          onChange()
        }))
      .disabled(!inlinePreedit)
      .padding(.leading, 20)
      note(inlinePreedit
           ? "输入框里已经有拼音，关掉字母行可以省一行，面板只剩词块和备选；只打了一个字母时仍然显示。"
           : "拼音不在输入框里内联显示时，字母行是唯一能看到拼音的地方，所以一直显示。")
        .padding(.leading, 20)
      HStack {
        Text("候选布局").frame(width: 90, alignment: .leading)
        Picker("", selection: Binding(
          get: { layout },
          set: {
            layout = $0
            NovaOptions.candidateListLayout = $0
            onChange()
          })) {
          Text("堆叠").tag(NovaOptions.stackedLayout)
          Text("横排").tag(NovaOptions.linearLayout)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 160)
      }
      note(layout == NovaOptions.linearLayout
           ? "横排：打字时直接显示一行候选（放不下时折行），数字键选、= / - 翻页，和常见输入法一样。不显示词块，也就没有逐词改错、颜色提示和展开备选。"
           : "堆叠：Nova 的词块树，逐词显示、标色、改错；按 = 打开的候选列表一项一行。")
      HStack {
        Text("每页候选数").frame(width: 90, alignment: .leading)
        Stepper(value: Binding(
          get: { pageSize },
          set: {
            pageSize = $0
            NovaOptions.pageSize = $0
            pageSizeApplied = false
            pageSizeReload?.cancel()
            let work = DispatchWorkItem {
              NSApp.squirrelAppDelegate.deploy()
              pageSizeApplied = true
            }
            pageSizeReload = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.reloadDelay, execute: work)
          }), in: NovaOptions.pageSizes) {
          Text("\(pageSize)").monospacedDigit().frame(width: 20, alignment: .trailing)
        }
        .fixedSize()
        if pageSizeApplied {
          Text("已生效").font(.callout).foregroundColor(.secondary)
        }
      }
      note("候选列表每页几项（横排时就是打字时那一行），= / - 或 PageUp / PageDown 按这个数翻页。词块的备选每页固定 6 个，不受影响。")
      Toggle("始终展开当前词的备选", isOn: Binding(
        get: { expandAlts },
        set: {
          expandAlts = $0
          NovaOptions.expandAlts = $0
        }))
      .disabled(layout == NovaOptions.linearLayout)
      note(layout == NovaOptions.linearLayout
           ? "只用于堆叠（词块树），横排时所有候选已经直接列出。"
           : "打字时最后一个词直接列出备选，按数字键就能换，不用每次先按 Tab。关着时只在拿不准的词下面列出备选。")
      Toggle("在候选旁显示辅助码", isOn: Binding(
        get: { auxHints },
        set: {
          auxHints = $0
          NovaOptions.auxHints = $0
        }))
      note("单字后面用小字标出它的辅助码（字形的两个字母，如「咁」是 口 + 甘 = KG）。打拼音后加大写字母就能直接选到这个字：gjK 或 gjKG 只剩「咁」。全拼、双拼都一样。")
    }
  }

  private static let reloadDelay: TimeInterval = 1

  private func note(_ text: String) -> some View {
    Text(text).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
  }
}
