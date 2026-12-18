import SwiftUI
import UniformTypeIdentifiers

// USB HID Keyboard/Keypad usage page 0x07.
struct KeyBinding: Codable, Identifiable {
    var id = UUID()
    var source: Int
    var destination: Int

    static let keys: [(Int, String)] = [
        (0xe7,"右 ⌘ Command"), (0xe6,"右 ⌥ Option"), (0xe5,"右 Shift"), (0xe4,"右 Control"),
        (0xe3,"左 ⌘ Command"), (0xe2,"左 ⌥ Option"), (0xe1,"左 Shift"), (0xe0,"左 Control"),
        (0x4b,"Page Up"), (0x4e,"Page Down"), (0x4a,"Home"), (0x4d,"End"),
        (0x50,"←"), (0x4f,"→"), (0x52,"↑"), (0x51,"↓"), (0x39,"Caps Lock"),
        (0x28,"Return"), (0x29,"Escape"), (0x2a,"Delete"), (0x2b,"Tab"),
        (0x2c,"Space"), (0x4c,"Forward Delete")
    ] + (1...12).map { (0x39 + $0, "F\($0)") }

    var description: String {
        func name(_ code: Int) -> String {
            Self.keys.first { $0.0 == code }?.1 ?? "?"
        }
        return "\(name(source)) → \(name(destination))"
    }
}

struct Settings {
    var showIcon = false
    var hudEnabled = true
    var notifyOnLeave = false
    var targets = ["com.microsoft.rdc.macos"]
    var bindings = [KeyBinding(source: 0xe7, destination: 0x4b),
                    KeyBinding(source: 0xe6, destination: 0x4e)]

    var valid: Bool {
        let keys = Set(KeyBinding.keys.map { $0.0 })
        return Set(bindings.map(\.source)).count == bindings.count &&
            bindings.allSatisfy { keys.contains($0.source) && keys.contains($0.destination) && $0.source != $0.destination }
    }

    static func load(_ defaults: UserDefaults = .standard) -> Settings {
        var value = Settings()
        value.showIcon = defaults.bool(forKey: "showIcon")
        value.hudEnabled = defaults.object(forKey: "hudEnabled") as? Bool ?? true
        value.notifyOnLeave = defaults.bool(forKey: "notifyOnLeave")
        if let targets = defaults.stringArray(forKey: "targets") { value.targets = targets }
        if let data = defaults.data(forKey: "bindings"),
           let saved = try? JSONDecoder().decode([KeyBinding].self, from: data) {
            value.bindings = saved
            if !value.valid { value.bindings = Settings().bindings }
        }
        return value
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(showIcon, forKey: "showIcon")
        defaults.set(hudEnabled, forKey: "hudEnabled")
        defaults.set(notifyOnLeave, forKey: "notifyOnLeave")
        defaults.set(targets, forKey: "targets")
        defaults.set(try? JSONEncoder().encode(bindings), forKey: "bindings")
        defaults.set(true, forKey: "configured")
    }

    var mapping: String {
        let rows = bindings.map { binding in
            let page = 0x700000000
            return "{\"HIDKeyboardModifierMappingSrc\":\(page + binding.source),\"HIDKeyboardModifierMappingDst\":\(page + binding.destination)}"
        }
        return "{\"UserKeyMapping\":[\(rows.joined(separator: ","))]}"
    }

    var summary: String {
        if bindings.isEmpty { return "未设置按键绑定" }
        return bindings.prefix(2).map(\.description).joined(separator: "\n") +
            (bindings.count > 2 ? " 等 \(bindings.count) 条" : "")
    }
}

struct SettingsView: View {
    @State var draft: Settings
    var preview: (Settings) -> Void
    var save: (Settings) -> Void
    var cancel: () -> Void

    private var unusedKey: Int? {
        KeyBinding.keys.first { key in !draft.bindings.contains { $0.source == key.0 } }?.0
    }

    private func addApplications() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                  !draft.targets.contains(id) else { continue }
            draft.targets.append(id)
        }
    }

    private func picker(_ title: String, _ code: Binding<Int>) -> some View {
        Picker(title, selection: code) {
            ForEach(KeyBinding.keys, id: \.0) { key in Text(key.1).tag(key.0) }
        }.labelsHidden()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("在菜单栏显示 PageKey 图标", isOn: $draft.showIcon)
            Text("隐藏图标后，再次打开 PageKey 即可修改设置或退出。")
                .font(.callout).foregroundColor(.secondary)
            HStack {
                Toggle("显示切换提示条", isOn: $draft.hudEnabled)
                Toggle("切走时也提示", isOn: $draft.notifyOnLeave).disabled(!draft.hudEnabled)
                Spacer()
                Button("预览提示条") { preview(draft) }
            }
            Divider()
            HStack {
                Text("目标程序").font(.headline)
                Spacer()
                Button("＋ 添加程序…", action: addApplications)
            }
            List {
                if draft.targets.isEmpty { Text("添加程序后，切到该程序时自动启用绑定。").foregroundColor(.secondary) }
                ForEach(draft.targets, id: \.self) { id in
                    HStack {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
                            Text(url.deletingPathExtension().lastPathComponent).lineLimit(1)
                        }
                        Text(id).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle).help(id)
                        Spacer()
                        Button("移除") { draft.targets.removeAll { $0 == id } }.buttonStyle(.borderless)
                    }
                }
            }.frame(height: 96).listStyle(.bordered)
            HStack {
                Text("按键绑定").font(.headline)
                Text("所有目标程序共用").foregroundColor(.secondary)
                Spacer()
                Button("＋ 添加绑定") {
                    if let key = unusedKey {
                        draft.bindings.append(KeyBinding(source: key, destination: key == 0x4b ? 0x4e : 0x4b))
                    }
                }.disabled(unusedKey == nil)
            }
            List {
                if draft.bindings.isEmpty { Text("没有绑定时保留原键位。").foregroundColor(.secondary) }
                ForEach($draft.bindings) { $row in
                    HStack {
                        picker("原按键", $row.source)
                        Text("→")
                        picker("映射为", $row.destination)
                        Button("移除") { draft.bindings.removeAll { $0.id == row.id } }.buttonStyle(.borderless)
                    }
                }
            }.frame(height: 120).listStyle(.bordered)
            if !draft.valid {
                Text("原按键不能重复，也不能映射到自身。").foregroundColor(.red)
            }
            Divider()
            HStack {
                Button("退出 PageKey") { NSApp.terminate(nil) }
                Button("恢复默认") { draft = Settings() }
                Spacer()
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                Button("OK") { save(draft) }.keyboardShortcut(.defaultAction).disabled(!draft.valid)
            }
        }.padding(20).frame(width: 530)
    }
}
