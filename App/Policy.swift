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
    // Rich web editors store spaces as U+00A0 and may append a line break.
    static func same(_ a: String, _ b: String) -> Bool {
        func plain(_ s: String) -> String {
            s.replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .newlines)
        }
        return plain(a) == plain(b)
    }
    // Consecutive dictations should not run together.
    func spaced(_ value: String) -> String {
        guard let r = Range(range, in: text), let before = text[..<r.lowerBound].last,
              !before.isWhitespace, !"'’([{«\"/-".contains(before) else { return value }
        return " " + value
    }
}

// Finds what dictation added around a draft that was already in the composer.
// Returns nil if any of the draft changed, so its words are never taken for dictation.
struct Dictated: Equatable {
    let text: String
    let range: NSRange
    init?(before: String, after: String) {
        func plain(_ s: String) -> [Character] { Array(s.replacingOccurrences(of: "\u{00A0}", with: " ")) }
        let b = plain(before.trimmingCharacters(in: .newlines)), a = plain(after), raw = Array(after)
        guard a.count > b.count, a.count == raw.count else { return nil }
        let added = a.count - b.count
        // Repeated letters can allow several positions. Take the last one outside a word.
        let fits = (0...b.count).filter { a[..<$0] == b[..<$0] && a[($0+added)...] == b[$0...] }
        func insideWord(_ i: Int) -> Bool { i > 0 && i < b.count && !b[i-1].isWhitespace && !b[i].isWhitespace }
        // An editor may close the text with a line break that is not part of the draft.
        if fits.isEmpty {
            guard after.last?.isNewline == true, let d = Dictated(before: before, after: String(after.dropLast())) else { return nil }
            self = d
            return
        }
        let i = fits.last { !insideWord($0) } ?? fits.last!
        let piece = String(raw[i..<i+added])
        text = b.isEmpty ? piece : piece.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        range = NSRange(location: String(raw[..<i]).utf16.count, length: piece.utf16.count)
    }
}

// Exact names used by ChatGPT (65 languages) and Claude for Mac, read from the
// apps' own translations in December 2026. Compare whole names only.
enum Labels {
    static func set(_ list: String) -> Set<String> { Set(list.split(separator: "|").map { $0.lowercased() }) }
    static let start = set("""
chép lời|detta|dicta|dictar|dictate|dictează|\
dicter|dicteren|diktat|dikte|dikte et|dikteeri|\
dikter|diktera|diktieren|diktiraj|dikto|diktovanie|\
diktování|diktuoti|diktálás|diktēšana|ditar|dyktuj|\
imlak|lesa upp|mag-dictate|narek|sanele|toa imla|\
yeedhi|υπαγόρευση|айтып жаздыру|диктирај|диктовать|диктувайте|\
диктувати|хэлж бичүүлэх|թելադրել|إملاء|تایپ صوتی|دیکته کردن|\
ڈکٹیٹ کریں|डिक्टेट करा|डिक्टेट करें|बोलकर लिखें|ডিকটেশন দিন|ਡਿਕਟੇਟ ਕਰੋ|\
ડિક્ટેટ કરો|சொல்வதெழுது|డిక్టేట్|ಡಿಕ್ಟೇಟ್|ഡിക്റ്റേറ്റ്|เขียนตามคำบอก|\
စကားမှ စာသားသို့|კარნახი|በቃል አስጽፍ|听写|聽寫|音声入力|\
받아쓰기|음성 입력
""")
    static let finish = set("""
arresta dettatura|arrêter la dictée|atura el dictat|beigt diktēšanu|concluir ditado|detener dictado|\
diktat beenden|diktat stoppen|dikteyi durdur|diktálás leállítása|dừng chép chính tả|finalizar dictado|\
hentikan dikte|hentikan imlak|hentikan pendiktean|ihinto ang dictation|interromper ditado|interrompi dettatura|\
jooji yeedhiska|lopeta sanelu|lõpeta dikteerimine|ndalo diktimin|oprește dictarea|parar ditado|\
prekini diktiranje|przestań dyktować|selesaikan dikte|sitisha imla|sluta diktera|stabdyti diktavimą|\
stop dictation|stop diktering|stopp diktat|stoppen met dicteren|stöðva upplestur|termina dettatura|\
terminer la dictée|ukončit diktování|ustavi narek|zastaviť diktovanie|zaustavi diktiranje|διακοπή υπαγόρευσης|\
айтып жаздыруды тоқтату|запри диктат|зупинити диктування|остановить диктовку|прекини диктирање|спри диктуването|\
яриа бичвэрийг зогсоох|դադարեցնել թելադրելը|إيقاف الإملاء|توقف تایپ صوتی|ڈکٹیشن روکیں|डिक्टेशन पूरा करें|\
डिक्टेशन बंद करें|श्रुतलेखन थांबवा|ডিক্টেশন বন্ধ করুন|ਲਿਖਵਾਉਣਾ ਬੰਦ ਕਰੋ|ડિક્ટેશન બંધ કરો|சொல்வதெழுதலை நிறுத்து|\
డిక్టేషన్‌ను ఆపు|ಡಿಕ್ಟೇಷನ್ ನಿಲ್ಲಿಸಿ|ഡിക്റ്റേഷൻ നിർത്തുക|หยุดเขียนตามคำบอก|အသံဖြင့်ပြောသည်ကိုရေးခြင်း ရပ်ရန်|კარნახის შეწყვეტა|\
በቃል ማስጻፍ አቁም|停止口述|停止听写|停止聽寫|音声入力を停止|音声入力を完了|\
받아쓰기 완료|음성 입력 중지
""")
    static let cancel = set("""
annuler la dictée|annulla dettatura|annuller diktering|anulează dictarea|anulo diktimin|anuluj dyktowanie|\
atcelt diktēšanu|atšaukti diktavimą|avbryt diktering|batalkan dikte|batalkan imlak|cancel dictation|\
cancelar dictado|cancelar ditado|cancel·la el dictat|dicteren annuleren|diktat abbrechen|dikteyi iptal et|\
diktálás megszakítása|ghairi imla|huỷ nhập bằng giọng nói|hætta við umritun|i-cancel ang dictation|jooji qorista hadalka|\
otkaži diktiranje|peruuta sanelu|prekliči narekovanje|tühista dikteerimine|zrušit diktování|zrušiť diktovanie|\
ακύρωση υπαγόρευσης|дауыспен теруден бас тарту|откажи диктат|откажи диктирање|отказ на диктовка|отменить диктовку|\
скасувати диктування|цээжээр бичих үйлдлийг цуцлах|չեղարկել թելադրումը|إلغاء الإملاء|لغو دیکته|ڈکٹیشن منسوخ کریں|\
डिक्टेशन कैंसल करें|श्रुतलेखन रद्द करा|ডিক্টেশন বাতিল করুন|ਡਿਕਟੇਸ਼ਨ ਰੱਦ ਕਰੋ|ડિક્ટેશન રદ કરો|குரல் வழி உள்ளீட்டை ரத்துசெய்|\
డిక్టేషన్‌ను రద్దు చేయి|ಡಿಕ್ಟೇಷನ್ ರದ್ದುಮಾಡಿ|ഡിക്റ്റേഷൻ റദ്ദാക്കുക|ยกเลิกการพิมพ์ตามคำบอก|စကားပြောထည့်သွင်းမှုကို ပယ်ဖျက်|კარნახის გაუქმება|\
የድምፅ ማስገባትን ይሰርዙ|取消听写|取消聽寫|音声入力をキャンセル|받아쓰기 취소
""")
}

enum Command {
    case start, finish, cancel
    init?(_ label: String) {
        var key = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [" (⇧⌘d)", " ⇧⌘d", " (⌘⇧d)", " (shift+cmd+d)", " (shift+command+d)"] where key.hasSuffix(suffix) {
            key.removeLast(suffix.count)
        }
        switch key {
        case "dictate", "start dictation", "dicter", "démarrer la dictée", "ditar": self = .start
        case "stop dictation", "finish dictation", "confirm dictation", "transcribe",
             "stop recording", "finish recording", "confirm recording", "accept dictation", "end dictation", "arrêter la dictée", "terminer la dictée", "transcrire",
             "parar ditado", "transcrever": self = .finish
        case "cancel dictation", "cancel recording", "annuler la dictée", "cancelar ditado": self = .cancel
        default:
            if Labels.start.contains(key) { self = .start }
            else if Labels.finish.contains(key) { self = .finish }
            else if Labels.cancel.contains(key) { self = .cancel }
            else { return nil }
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

// Generic labels are valid only within the original recording controls.
enum RecordingControls {
    static func normalize(_ label: String) -> String {
        var key = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        key = key.replacingOccurrences(of: "\n", with: " ")
        for suffix in [" (enter)", " (return)", " (esc)", " (esc.)", " (␛)", " (cmd+enter)", " (ctrl+enter)", " (↩)", " ↩", " (⏎)", " (⌘⏎)", " (escape)", " ↵", " ⏎", " (↵)", " (⏎)", " (⌘↵)", " (⇧⌘d)", " ⇧⌘d"] where key.hasSuffix(suffix) {
            key.removeLast(suffix.count)
        }
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func finishIndex(_ buttons: [[String]], local: Bool) -> Int? {
        let names = buttons.map { $0.map(normalize) }
        func cancel(_ key: String) -> Bool {
            Command(key) == .cancel || ["cancel","annuler","cancelar","discard recording","discard dictation","cancel voice input","cancel transcription","cancel dictating","cancel voice recording"].contains(key)
        }
        // A Send control in the same toolbar can replace the microphone.
        // It identifies a composer, but must never be pressed.
        let paired = local && names.filter { $0.contains(where: cancel) }.count == 1 &&
            !names.joined().contains { Command($0) == .start }
        let choices = names.indices.filter { index in
            let labels = names[index]
            guard !labels.contains(where: { key in
                cancel(key) || (key.contains("submit") && key != "submit dictation") || ["send","envoyer","enviar","generat","response","message"].contains(where: key.contains)
            }) else { return false }
            return labels.contains { key in
                if Command(key) == .finish || ["complete dictation","stop and transcribe","finish transcription","confirm transcription","accept transcription","use dictation","stop voice dictation","confirm voice input","transcribe audio","accept recording","stop dictating","finish dictating","stop voice recording","finish voice recording","confirm voice recording","stop audio recording","stop and transcribe audio","transcribe recording","transcribe dictation","use transcript","complete recording","accept voice input","valider la dictée","confirmer la dictée","arrêter l’enregistrement","confirmar ditado"].contains(key) { return true }
                return paired && ["finish audio", "accept audio", "confirm audio", "use recording", "transcribe voice input", "finish voice input", "validate dictation", "validate recording", "valider l’enregistrement", "terminer l’enregistrement", "concluir ditado", "finalizar ditado", "stop","submit dictation","check","checkmark","✓","ok","done","finish","confirm","accept","terminer","valider","confirmer","concluído","confirmar"].contains(key)
            }
        }
        return choices.count == 1 ? choices.first : nil
    }
}


// Choose the field at stop time. Once processing begins a changed field is
// never substituted silently, even if another application takes focus.
enum Delivery: Equatable {
    case composer, field, retain
    static func route(inChat: Bool, editable: Bool) -> Delivery {
        if inChat { return .composer }
        return editable ? .field : .retain
    }
}

enum TranscriptGate {
    static func ready(pressed: Bool, micReturned: Bool, stillRecording: Bool) -> Bool {
        !stillRecording && (pressed || micReturned)
    }
}

enum ComposerRecovery {
    static func editorIndex(roles: [String], originalRole: String, hasDictate: Bool,
                            hasSend: Bool, recording: Bool) -> Int? {
        guard !recording, roles == [originalRole], hasDictate || hasSend else { return nil }
        return 0
    }
}

enum GeminiControls {
    static let bundle = "com.google.GeminiMacOS"
    static func matches(_ command: Command, id: String) -> Bool {
        switch command {
        case .start: return id == "mic_button"
        case .finish: return id == "recording_stop_button"
        case .cancel: return false
        }
    }
}
