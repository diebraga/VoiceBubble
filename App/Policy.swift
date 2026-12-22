import Foundation

struct Snapshot: Equatable {
    let text: String
    let range: NSRange
    func replacing(with value: String) -> String? {
        guard range.location >= 0, range.location <= text.utf16.count, range.length >= 0, range.length <= text.utf16.count - range.location,
              let r = Range(range, in: text), NSRange(r, in: text) == range,
              text.indices.contains(r.lowerBound) || r.lowerBound == text.endIndex,
              text.indices.contains(r.upperBound) || r.upperBound == text.endIndex else { return nil }
        return text.replacingCharacters(in: r, with: value)
    }
}

enum Command {
    case start, finish, cancel
    init?(_ label: String) {
        let key = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        switch key {
        case "dictate", "start dictation", "dicter", "démarrer la dictée", "ditar": self = .start
        case "stop dictation", "finish dictation", "confirm dictation", "transcribe",
             "stop recording", "arrêter la dictée", "terminer la dictée", "transcrire",
             "parar ditado", "transcrever": self = .finish
        case "cancel dictation", "cancel recording", "annuler la dictée", "cancelar ditado": self = .cancel
        default: return nil
        }
    }
}

struct Stability {
    private var last = ""
    private var count = 0
    mutating func accept(_ text: String?, finished: Bool) -> String? {
        guard finished, let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { self = Stability(); return nil }
        count = last == text ? count + 1 : 1
        last = text
        return count >= 4 ? text : nil
    }
}
