import Foundation

let suite = "PageKeyTests.\(UUID())"
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }

defaults.set(false, forKey: "hudEnabled")
var config = Settings.load(defaults)
assert(!config.showIcon && !config.hudEnabled && config.valid)
assert(config.targets == ["com.microsoft.rdc.macos"])
let json = try JSONSerialization.jsonObject(with: Data(config.mapping.utf8)) as! [String: [[String: Int]]]
assert(json["UserKeyMapping"] == [
    ["HIDKeyboardModifierMappingSrc": 0x7000000e7, "HIDKeyboardModifierMappingDst": 0x70000004b],
    ["HIDKeyboardModifierMappingSrc": 0x7000000e6, "HIDKeyboardModifierMappingDst": 0x70000004e]
])

config.bindings[0].source = 0xe6
assert(!config.valid)
config.bindings[0].source = 0x4b
assert(!config.valid)
config.bindings[0].source = 0xe5
config.showIcon = true
config.targets = ["com.apple.Terminal", "com.apple.Safari"]
config.save(defaults)
let saved = Settings.load(defaults)
assert(saved.valid && saved.showIcon && defaults.bool(forKey: "configured"))
assert(saved.targets == config.targets && saved.mapping == config.mapping)
config.bindings = []
config.targets = []
config.save(defaults)
assert(Settings.load(defaults).mapping == "{\"UserKeyMapping\":[]}")
assert(Settings.load(defaults).targets.isEmpty)
print("PageKey settings tests passed")
