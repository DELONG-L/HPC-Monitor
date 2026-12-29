import Foundation

enum LanguageChoice: String, CaseIterable {
    case system, chinese = "zh-Hans", english = "en"

    func resolve(_ preferred: [String]) -> AppLanguage {
        switch self {
        case .chinese: return .chinese
        case .english: return .english
        case .system:
            for identifier in preferred {
                switch Locale(identifier: identifier).language.languageCode?.identifier {
                case "zh": return .chinese
                case "en": return .english
                default: continue
                }
            }
            return .english
        }
    }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .system: return language("跟随系统", "Follow System")
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }
}

enum AppLanguage: String, CaseIterable {
    case chinese = "zh-Hans", english = "en"

    func callAsFunction(_ zh: String, _ en: String) -> String {
        self == .chinese ? zh : en
    }

    func interval(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return self("每 \(minutes) 分钟", minutes == 1 ? "Every minute" : "Every \(minutes) minutes")
    }

    func age(_ minutes: Int) -> String {
        minutes <= 0 ? self("刚刚更新", "Just updated")
            : self("\(minutes) 分钟前更新", "Updated \(minutes) min ago")
    }

    func status(_ age: Int) -> String {
        switch age {
        case -1: return self("查询中", "Checking")
        case -2: return self("未连接", "Offline")
        case -3: return self("不可用", "Unavailable")
        default: return self("已过期", "Stale")
        }
    }
}
