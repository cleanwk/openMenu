import Foundation

enum Language: String, CaseIterable {
  case system
  case simplified = "zh-Hans"
  case traditional = "zh-Hant"
  case english = "en"
  case japanese = "ja"

  var name: String {
    switch self {
    case .system: return L("跟随系统")
    case .simplified: return "简体中文"
    case .traditional: return "繁體中文"
    case .english: return "English"
    case .japanese: return "日本語"
    }
  }

  static func resolve(_ preferences: [String]) -> Language {
    for preference in preferences {
      let locale = Locale.Language(identifier: preference)
      switch locale.languageCode?.identifier {
      case "zh": return locale.script?.identifier == "Hant" ? .traditional : .simplified
      case "en": return .english
      case "ja": return .japanese
      default: continue
      }
    }
    return .english
  }

  var resolved: Language { self == .system ? .resolve(Locale.preferredLanguages) : self }

  func load() -> [String: String] {
    let name = resolved.rawValue
    let bundle: Bundle
    #if SWIFT_PACKAGE
      bundle = Bundle.main.bundleIdentifier == "com.cleanwk.OpenMenu" ? .main : .module
    #else
      bundle = .main
    #endif
    guard let root = bundle.resourceURL else { return [:] }
    for folder in [name, name.lowercased()] {
      let file = root.appending(path: "\(folder).lproj/Localizable.strings")
      if let data = try? Data(contentsOf: file),
        let table = try? PropertyListSerialization.propertyList(from: data, format: nil)
          as? [String: String]
      {
        return table
      }
    }
    return [:]
  }

  static let saved =
    Language(rawValue: UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "") ?? .system
  static var table = saved.load()
}

func L(_ key: String) -> String { Language.table[key] ?? key }
