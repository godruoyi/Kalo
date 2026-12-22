import Foundation

enum MeetingProvider: String, Equatable, Sendable {
    case googleMeet
    case zoom
    case teams
    case webex
    case feishu
    case lark
    case tencentMeeting
    case dingTalk
    case faceTime
    case whereby
    case jitsi
    case generic

    var shortJoinTitleKey: String {
        switch self {
        case .googleMeet: return "Join Meet"
        case .zoom: return "Join Zoom"
        case .teams: return "Join Teams"
        case .webex: return "Join Webex"
        case .feishu: return "Join Feishu"
        case .lark: return "Join Lark"
        case .tencentMeeting: return "Join Tencent"
        case .dingTalk: return "Join DingTalk"
        case .faceTime: return "Join FaceTime"
        case .whereby, .jitsi, .generic: return "Join"
        }
    }

    var displayName: String {
        switch self {
        case .googleMeet: return "Google Meet"
        case .zoom: return "Zoom"
        case .teams: return "Microsoft Teams"
        case .webex: return "Webex"
        case .feishu: return "Feishu"
        case .lark: return "Lark"
        case .tencentMeeting: return "Tencent Meeting"
        case .dingTalk: return "DingTalk"
        case .faceTime: return "FaceTime"
        case .whereby: return "Whereby"
        case .jitsi: return "Jitsi Meet"
        case .generic: return "Meeting"
        }
    }

    var symbolName: String {
        switch self {
        case .googleMeet, .zoom, .teams, .webex, .feishu, .lark, .tencentMeeting, .dingTalk, .faceTime, .whereby, .jitsi:
            return "video.fill"
        case .generic:
            return "link"
        }
    }
}

struct MeetingLink: Equatable, Sendable {
    let provider: MeetingProvider
    let url: URL
}

enum MeetingLinkParser {
    private struct Rule {
        let provider: MeetingProvider
        let regex: NSRegularExpression
    }

    private static let rules: [Rule] = {
        let specs: [(MeetingProvider, String)] = [
            (.googleMeet, #"https?://(?:meet\.google\.com/(?:[a-z]{3}-[a-z]{4}-[a-z]{3}|lookup/[A-Za-z0-9_-]+)|g\.co/meet/[A-Za-z0-9_-]+)[^\s<>\"'\)\]]*"#),
            (.zoom, #"(?:https?://(?:[A-Za-z0-9-]+\.)?zoom\.(?:us|gov|com\.cn)/(?:j|w|my|s)/[^\s<>\"'\)\]]+|zoommtg://[^\s<>\"'\)\]]+)"#),
            (.teams, #"https?://teams\.(?:microsoft\.com/l/meetup-join|live\.com/meet)/[^\s<>\"'\)\]]+"#),
            (.webex, #"https?://[A-Za-z0-9-]+\.webex\.com/(?:meet|join|[A-Za-z0-9-]+/j\.php)[^\s<>\"'\)\]]*"#),
            (.feishu, #"https?://(?:vc|meetings)\.feishu\.cn/(?:j|s)/[^\s<>\"'\)\]]+"#),
            (.lark, #"https?://(?:vc|meetings)\.larksuite\.com/(?:j|s)/[^\s<>\"'\)\]]+"#),
            (.tencentMeeting, #"https?://(?:meeting\.tencent\.com|voovmeeting\.com)/(?:dm|dw|j|s)/[^\s<>\"'\)\]]+"#),
            (.dingTalk, #"https?://meeting\.dingtalk\.com/j/[^\s<>\"'\)\]]+"#),
            (.faceTime, #"https?://facetime\.apple\.com/join#[^\s<>\"'\)\]]+"#),
            (.whereby, #"https?://whereby\.com/[A-Za-z0-9_-]+[^\s<>\"'\)\]]*"#),
            (.jitsi, #"https?://meet\.jit\.si/[A-Za-z0-9_-]+[^\s<>\"'\)\]]*"#),
        ]
        return specs.compactMap { provider, pattern in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                return nil
            }
            return Rule(provider: provider, regex: regex)
        }
    }()

    /// Extract the highest-priority video meeting link from an event's URL, location, and notes.
    static func extract(url: URL?, location: String?, notes: String?) -> MeetingLink? {
        var candidates: [String] = []
        if let urlString = url?.absoluteString, !urlString.isEmpty {
            candidates.append(urlString)
        }
        if let location, !location.isEmpty {
            candidates.append(location)
        }
        if let notes, !notes.isEmpty {
            candidates.append(notes)
        }

        // Pass 1: Match known video conferencing providers in priority order
        for text in candidates {
            if let match = matchKnownProvider(in: text) {
                return match
            }
        }

        // Pass 2: If explicit event.url is an http(s) link on a recognizable meeting path, return generic
        if let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" {
            let lowered = url.absoluteString.lowercased()
            if lowered.contains("meet") || lowered.contains("call") || lowered.contains("huddle")
                || lowered.contains("room") || lowered.contains("cal.com") || lowered.contains("gather.town")
            {
                return MeetingLink(provider: .generic, url: url)
            }
        }

        return nil
    }

    private static func matchKnownProvider(in text: String) -> MeetingLink? {
        let range = NSRange(text.startIndex..., in: text)
        for rule in rules {
            if let m = rule.regex.firstMatch(in: text, options: [], range: range),
               let swiftRange = Range(m.range, in: text)
            {
                let raw = sanitize(String(text[swiftRange]))
                if let url = URL(string: raw) {
                    return MeetingLink(provider: rule.provider, url: url)
                }
            }
        }
        return nil
    }

    private static func sanitize(_ raw: String) -> String {
        var s = raw
        let trailingPunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "}", ">", "\"", "'"]
        while let last = s.last, trailingPunctuation.contains(last) {
            s.removeLast()
        }
        return s
    }
}
