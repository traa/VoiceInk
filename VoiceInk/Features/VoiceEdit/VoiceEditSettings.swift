import Foundation

enum VoiceEditSettings {
    static let isEnabledKey = "VoiceEditEnabled"
    static let styleProfileKey = "VoiceEditStyleProfile"
    static let profileVersionKey = "VoiceEditProfileVersion"
    static let lastLearnedAtKey = "VoiceEditLastLearnedAt"

    /// Unlearned edits needed before the style profile is refreshed automatically.
    static let learningBatchSize = 5
    /// Most events fed to a single learning call.
    static let maxEventsPerLearning = 20

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: isEnabledKey)
    }

    static var styleProfile: String {
        get { UserDefaults.standard.string(forKey: styleProfileKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: styleProfileKey) }
    }

    static var profileVersion: Int {
        get { UserDefaults.standard.integer(forKey: profileVersionKey) }
        set { UserDefaults.standard.set(newValue, forKey: profileVersionKey) }
    }

    static var lastLearnedAt: Date? {
        get {
            let interval = UserDefaults.standard.double(forKey: lastLearnedAtKey)
            return interval > 0 ? Date(timeIntervalSince1970: interval) : nil
        }
        set { UserDefaults.standard.set(newValue?.timeIntervalSince1970 ?? 0, forKey: lastLearnedAtKey) }
    }
}
