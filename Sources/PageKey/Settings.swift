import SwiftUI
import UniformTypeIdentifiers

// USB HID Keyboard/Keypad usage page 0x07.
struct KeyBinding: Codable, Identifiable {
    var id = UUID()
    var source: Int
    var destination: Int

    static let keys: [(code: Int, name: String, symbol: String)] = [
        (0xe7, "右 ⌘ Command", "⌘"), (0xe6, "右 ⌥ Option", "⌥"),
        (0xe5, "右 Shift", "⇧"), (0xe4, "右 Control", "⌃"),
        (0xe3, "左 ⌘ Command", "⌘"), (0xe2, "左 ⌥ Option", "⌥"),
        (0xe1, "左 Shift", "⇧"), (0xe0, "左 Control", "⌃"),
        (0x4b, "Page Up", "⇞"), (0x4e, "Page Down", "⇟"),
        (0x4a, "Home", "↖"), (0x4d, "End", "↘"),
        (0x50, "←", "←"), (0x4f, "→", "→"), (0x52, "↑", "↑"), (0x51, "↓", "↓"),
        (0x39, "Caps Lock", "⇪"), (0x28, "Return", "↩"), (0x29, "Escape", "⎋"),
        (0x2a, "Delete", "⌫"), (0x2b, "Tab", "⇥"), (0x2c, "Space", "␣"),
        (0x4c, "Forward Delete", "⌦")
    ] + (1...12).map { (0x39 + $0, "F\($0)", "F\($0)") }

    var description: String {
        func name(_ code: Int) -> String {
            Self.keys.first { $0.code == code }?.name ?? "?"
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
        let keys = Set(KeyBinding.keys.map { $0.code })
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
    @Environment(\.colorScheme) private var colorScheme
    @State var draft: Settings
    var preview: (Settings) -> Void
    var save: (Settings) -> Void
    var cancel: () -> Void

    private var unusedKey: Int? {
        KeyBinding.keys.first { key in !draft.bindings.contains { $0.source == key.code } }?.code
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

    var body: some View {
        VStack(spacing: 14) {
            header
            options
            applications
            keyBindings
            footer
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 18)
        .frame(width: 544)
        .background(
            Color(nsColor: .windowBackgroundColor)
                .overlay(LinearGradient(colors: [.clear, .indigo.opacity(0.055)], startPoint: .top, endPoint: .center))
        )
        .tint(colorScheme == .dark ? Color(red: 0.65, green: 0.67, blue: 1) : .indigo)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 52, height: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("PageKey").font(.system(size: 22, weight: .bold, design: .rounded))
                Text("切到目标程序时启用按键绑定，切走后自动恢复。")
                    .foregroundColor(.secondary).font(.callout)
            }
            Spacer()
        }
    }

    private var options: some View {
        group {
            HStack(spacing: 10) {
                badge("menubar.rectangle", .indigo)
                VStack(alignment: .leading, spacing: 3) {
                    Text("显示菜单栏图标").fontWeight(.medium)
                    Text("隐藏后，再次打开 PageKey 即可修改设置或退出。")
                        .font(.callout).foregroundColor(.secondary)
                }
                Spacer()
                Toggle("显示菜单栏图标", isOn: $draft.showIcon).labelsHidden().toggleStyle(.switch)
            }.frame(height: 59)
            Divider().padding(.leading, 34)
            HStack(spacing: 10) {
                badge("bell.fill", .orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text("显示切换提示条").fontWeight(.medium)
                    Toggle("切走时也提示", isOn: $draft.notifyOnLeave)
                        .controlSize(.small).disabled(!draft.hudEnabled)
                }
                Spacer()
                Button { preview(draft) } label: {
                    Label("预览", systemImage: "eye")
                }.buttonStyle(.borderless).padding(.trailing, 5)
                Toggle("显示切换提示条", isOn: $draft.hudEnabled).labelsHidden().toggleStyle(.switch)
            }.frame(height: 60)
        }
    }

    private var applications: some View {
        group {
            HStack(spacing: 10) {
                badge("square.grid.2x2.fill", .blue)
                Text("目标程序").font(.headline)
                if draft.targets.count > 2 {
                    Text("共 \(draft.targets.count) 个").font(.callout).foregroundColor(.secondary)
                }
                Spacer()
                Button(action: addApplications) { Label("添加程序", systemImage: "plus") }
                    .buttonStyle(.borderless)
            }.frame(height: 44)
            Divider()
            if draft.targets.isEmpty {
                Text("添加程序后，切到该程序时自动启用绑定。")
                    .font(.callout).foregroundColor(.secondary).frame(height: 54)
            } else {
                rows(count: draft.targets.count, height: 54, limit: 2) {
                    ForEach(draft.targets, id: \.self) { id in
                        HStack(spacing: 10) {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable().frame(width: 34, height: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.deletingPathExtension().lastPathComponent).fontWeight(.medium)
                                    Text(id).font(.caption).foregroundColor(.secondary)
                                }.lineLimit(1).truncationMode(.middle)
                            } else {
                                Image(systemName: "app.dashed").font(.title2).frame(width: 34)
                                Text(id).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            removeButton("移除 \(id)") { draft.targets.removeAll { $0 == id } }
                        }
                        .frame(height: 54).help(id)
                    }
                }
            }
        }
    }

    private var keyBindings: some View {
        group {
            HStack(spacing: 10) {
                badge("keyboard", .purple)
                Text("按键绑定").font(.headline)
                if draft.valid {
                    Text(draft.bindings.count > 3 ? "共 \(draft.bindings.count) 条，所有目标程序共用" : "所有目标程序共用")
                        .font(.callout).foregroundColor(.secondary)
                } else {
                    Text("原按键不能重复或映射到自身").font(.callout).foregroundColor(.red)
                }
                Spacer()
                Button {
                    if let key = unusedKey {
                        draft.bindings.append(KeyBinding(source: key, destination: key == 0x4b ? 0x4e : 0x4b))
                    }
                } label: {
                    Label("添加绑定", systemImage: "plus")
                }.buttonStyle(.borderless).disabled(unusedKey == nil)
            }.frame(height: 44)
            Divider()
            if draft.bindings.isEmpty {
                Text("没有绑定时保留原键位。")
                    .font(.callout).foregroundColor(.secondary).frame(height: 54)
            } else {
                rows(count: draft.bindings.count, height: 42, limit: 3) {
                    ForEach($draft.bindings) { $row in
                        let conflict = row.source == row.destination || draft.bindings.contains {
                            $0.source == row.source && $0.id != row.id
                        }
                        HStack(spacing: 12) {
                            KeyPicker(title: "原按键", code: $row.source)
                            Image(systemName: conflict ? "exclamationmark.triangle.fill" : "arrow.right")
                                .foregroundColor(conflict ? .red : .secondary)
                                .frame(width: 16)
                                .accessibilityLabel(conflict ? "绑定冲突" : "映射为")
                            KeyPicker(title: "映射为", code: $row.destination)
                            removeButton("移除绑定 \(row.description)") {
                                draft.bindings.removeAll { $0.id == row.id }
                            }
                        }.frame(height: 42)
                    }
                }.padding(.vertical, 6)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button { NSApp.terminate(nil) } label: {
                Label("退出 PageKey", systemImage: "power")
            }.buttonStyle(.borderless).foregroundColor(.secondary)
            Button { draft = Settings() } label: {
                Label("恢复默认", systemImage: "arrow.counterclockwise")
            }.buttonStyle(.borderless).foregroundColor(.secondary)
            Spacer()
            Button("取消", action: cancel).keyboardShortcut(.cancelAction)
            Button("OK") { save(draft) }.keyboardShortcut(.defaultAction).disabled(!draft.valid)
        }.padding(.top, 2)
    }

    private func badge(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 13, weight: .medium))
            .foregroundColor(.white).frame(width: 24, height: 24)
            .background(LinearGradient(colors: [color.opacity(0.8), color], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 0, content: content)
            .padding(.horizontal, 14)
            .background(shape.fill(Color.white.opacity(colorScheme == .dark ? 0.065 : 0.95))
                .shadow(color: .black.opacity(0.04), radius: 2, y: 1))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
    }

    private func rows<Content: View>(count: Int, height: CGFloat, limit: Int,
                                     @ViewBuilder content: @escaping () -> Content) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    content()
                    Color.clear.frame(height: 0).id("end")
                }
            }
            .frame(height: height * CGFloat(min(count, limit)))
            .onChange(of: count) { newCount in
                if newCount > count { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle").font(.system(size: 15))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundColor(.secondary)
        .accessibilityLabel(title).help(title)
    }
}

private struct KeyPicker: View {
    let title: String
    @Binding var code: Int

    var body: some View {
        HStack(spacing: 7) {
            Text(KeyBinding.keys.first { $0.code == code }?.symbol ?? "?")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(width: 32, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.indigo.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.indigo.opacity(0.2)))
                .accessibilityHidden(true)
            Picker(title, selection: $code) {
                ForEach(KeyBinding.keys, id: \.code) { key in
                    // The symbol is already shown on the keycap.
                    Text(key.name.replacingOccurrences(of: " \(key.symbol) ", with: " ")).tag(key.code)
                }
            }.pickerStyle(.menu).labelsHidden().controlSize(.large)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
