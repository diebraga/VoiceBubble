import Foundation
var count = 0
func check(_ value: Bool) {
    precondition(value, "failed check \(count+1)")
    count += 1
}
for label in ["Send", "Submit", "Stop generating", "Confirm", "Send message", "Dictate now", "Stop", ""] {
    check(Command(label) == nil)
}
check(Command("Dictate") == .start)
check(Command("Transcribe") == .finish)
check(Command("Annuler la dictée") == .cancel)
let target = Snapshot(text:"👋 ami",range:NSRange(location:3,length:3))
check(target.replacing(with:"你好") == "👋 你好")
check(Snapshot(text:"👋",range:NSRange(location:1,length:0)).replacing(with:"x") == nil)
check(Snapshot(text:"ab",range:NSRange(location:1,length:0)).replacing(with:"é") == "aéb")
check(target != Snapshot(text:"👋 ami",range:NSRange(location:0,length:0)))
check(Snapshot(text:"Fin.",range:NSRange(location:4,length:0)).spaced("Bonjour") == " Bonjour")
check(Snapshot(text:"Fin. ",range:NSRange(location:5,length:0)).spaced("Bonjour") == "Bonjour")
check(Snapshot(text:"",range:NSRange(location:0,length:0)).spaced("Bonjour") == "Bonjour")
check(Snapshot(text:"l’",range:NSRange(location:2,length:0)).spaced("ami") == "ami")
check(Snapshot(text:"👋",range:NSRange(location:2,length:0)).spaced("ami") == " ami")
check(Snapshot.same("a\u{00A0}b\n","a b"))
check(!Snapshot.same("a b","a c"))
// Every interface language: right action, one action only, and never "transcribe and send".
check(Labels.start.count >= 55 && Labels.finish.count >= 65 && Labels.cancel.count >= 50)
for l in Labels.start { check(Command(l) == .start) }
for l in Labels.finish {
    check(Command(l) == .finish)
    check(RecordingControls.finishIndex([[l]], local:false) == 0)
    check(RecordingControls.finishIndex([[l,"Send"]], local:false) == nil)
}
for l in Labels.cancel {
    check(Command(l) == .cancel)
    check(RecordingControls.finishIndex([[l]], local:true) == nil)
}
for (l, c) in [("Diktieren",Command.start),("听写",.start),("Остановить диктовку",.finish),("Detener dictado",.finish),("إلغاء الإملاء",.cancel),("Diktat abbrechen",.cancel)] { check(Command(l) == c) }
let sendLabels = Labels.set("""
Afslut diktering og indsend|Akhiri dikte dan kirim|Avsluta dikteringen och skicka|Avslutt dikteringen og send inn|Baigti diktavimą ir pateikti|Buat transkripsi dan hantar|\
Chép lời và gửi|Deşifre et ve gönder|Dhammee cod-ku-qorista oo gudbi|Dicteren beëindigen en verzenden|Diktat beenden und absenden|Dikteyi bitir ve gönder|\
Diktálás befejezése és a szöveg beküldése|Finalitza el dictat i envia’l|Finalizar e enviar ditado|Finalizar el dictado y enviar|I-transcribe at ipadala|Končaj narekovanje in pošlji|\
Kết thúc nhập bằng giọng nói và gửi|Litteroi ja lähetä|Ljúka raddinnslætti og senda inn|Lopeta sanelu ja lähetä|Lõpeta dikteerimine ja esita|Maliza imla na uwasilishe|\
Nukuu na utume|Pabeigt diktēšanu un iesniegt|Perrašyti ir išsiųsti|Prepiši in pošlji|Prepísať a odoslať|Përfundo diktimin dhe dorëzo|\
Přepsat a odeslat|Qor codka oo dir|Tamatkan imlak dan serahkan|Tapusin ang pag-dictate at i-submit|Tee üleskirjutus ja saada|Termina la dettatura e invia|\
Terminar o ditado e submeter|Terminer la dictée et envoyer|Terminer la dictée et soumettre|Transcrever e enviar|Transcribe karke bhejein|Transcriberen en versturen|\
Transcribir y enviar|Transcrie și trimite|Transcrire et envoyer|Transcrire et insérer|Transcriu i envia|Transkriber og send inn|\
Transkribera och skicka|Transkribieren und übermitteln|Transkribiraj i pošalji|Transkribuj i pošalji|Transkribēt un nosūtīt|Transkripsikan dan kirimkan|\
Transkripto dhe dërgo|Transkrybuj i wyślij|Transskriber og send|Trascrivi e invia|Ukončit diktování a odeslat|Ukončiť diktovanie a odoslať|\
Umrita og senda inn|Zakończ dyktowanie i prześlij odpowiedź|Završi diktiranje i pošalji|Átírás és küldés|Încheie dictarea și trimite|Μεταγραφή και αποστολή|\
Ολοκλήρωση υπαγόρευσης και υποβολή|Диктовканы аяқтау және жіберу|Дуугаар бичиж дуусгаад илгээх|Завершити диктування й надіслати|Завершить диктовку и отправить|Заврши го диктирањето и поднеси|\
Заврши диктирање и проследи|Завършване на диктовката и изпращане|Расшифровать и отправить|Сийрүүлээд илгээх|Транскрибирайте и изпратете|Транскрибирај и прати|\
Транскрибувати й надіслати|Транскрибуј и пошаљи|Транскрипциялау және жіберу|Ավարտել թելադրումն ու ուղարկել|Տառադարձել և ուղարկել|إنهاء الإملاء الصوتي وإرسال الإجابة|\
تحويل إلى نص وإرسال|رونویسی و ارسال|نقل کر کے بھیجیں|پایان تایپ صوتی و ارسال|ڈکٹیشن مکمل کر کے جمع کریں|ट्रांसक्राइब करें और भेजें|\
ट्रान्सक्राइब करा आणि पाठवा|डिक्टेशन पूरा करें और सबमिट करें|श्रुतलेखन पूर्ण करा आणि सबमिट करा|ট্রান্সক্রাইব করে পাঠান|ডিক্টেশন শেষ করে জমা দিন|ਟ੍ਰਾਂਸਕ੍ਰਾਈਬ ਕਰੋ ਅਤੇ ਭੇਜੋ|\
ਬੋਲ ਕੇ ਲਿਖਣਾ ਪੂਰਾ ਕਰੋ ਅਤੇ ਜਮ੍ਹਾਂ ਕਰੋ|ટ્રાન્સક્રાઇબ કરો અને મોકલો|બોલીને લખવાનું પૂરું કરો અને સબમિટ કરો|குரல்வழி உள்ளீட்டை முடித்துச் சமர்ப்பி|டிரான்ஸ்கிரைப் செய்து அனுப்பும்|డిక్టేషన్‌ను ముగించి సమర్పించండి|\
లిప్యంతరీకరణ చేసి పంపండి|ಉಲಿಬರಹ ಮಾಡಿ ಮತ್ತು ಕಳುಹಿಸಿ|ಡಿಕ್ಟೇಶನ್ ಮುಗಿಸಿ, ಸಲ್ಲಿಸಿ|ട്രാൻസ്ക്രൈബ് ചെയ്ത് അയക്കുക|ഡിക്റ്റേഷൻ പൂർത്തിയാക്കി സമർപ്പിക്കുക|จบการพิมพ์ด้วยเสียงและส่ง|\
ถอดเสียงและส่ง|ကူးယူပြီး ပေးပို့ပါ|အသံဖြင့် စာရိုက်ခြင်းကို အဆုံးသတ်ပြီး တင်သွင်းရန်|კარნახის დასრულება და გაგზავნა|ტრანსკრიბირება და გაგზავნა|የድምጽ ግቤትን ያጠናቅቁ እና ያስገቡ|\
ገለብጥ እና ላክ|文字起こしして送信する|結束聽寫並提交|結束語音輸入並提交|结束语音输入并提交|轉錄並傳送|\
转录并发送|音声入力を終了して送信|받아쓰고 보내기|받아쓰기 완료 및 제출
""")
for l in sendLabels {
    check(Command(l) == nil)
    check(RecordingControls.finishIndex([["Cancel dictation"],[l]], local:true) == nil)
}
var stable = Stability()
for _ in 1...5 { check(stable.accept("pending",finished:false) == nil) }
check(stable.accept("partial",finished:true) == nil)
for _ in 1...3 { check(stable.accept("bonjour",finished:true) == nil) }
check(stable.accept("bonjour",finished:true) == "bonjour")
check(stable.accept("",finished:true) == nil)
check(Command("Dictate (⇧⌘D)") == .start)
check(Command("Send (⇧⌘D)") == nil)
check(Command("Stop generating (⇧⌘D)") == nil)
check(Command("Finish recording") == .finish)
for name in ["Done","Confirm (Enter)","Finish","Accept","Valider"] {
    check(RecordingControls.finishIndex([["Cancel"],[name]], local:true) == 1)
    check(RecordingControls.finishIndex([["Cancel"],[name]], local:false) == nil)
    check(RecordingControls.finishIndex([[name]], local:true) == nil)
}
check(RecordingControls.finishIndex([["Cancel"],["Done","Send message"]],local:true) == nil)
check(RecordingControls.finishIndex([["Cancel"],["Done"],["Confirm"]],local:true) == nil)
check(RecordingControls.finishIndex([["Cancel"],["Done"],["Dictate"]],local:true) == nil)
check(RecordingControls.finishIndex([["Transcribe audio (Enter)"]],local:false) == 0)
check(RecordingControls.finishIndex([["Stop generating"],["Cancel"]],local:true) == nil)
check(Delivery.route(inChat: false, editable:true) == .field)
check(Delivery.route(inChat: false, editable:false) == .retain)
check(Delivery.route(inChat: true, editable:false) == .composer)
for key in ["Stop", "Checkmark", "OK", "Confirm (↩)"] {
    check(RecordingControls.finishIndex([["Cancel"],[key]], local:true) == 1)
    check(RecordingControls.finishIndex([["Cancel"],[key]], local:false) == nil)
}
check(RecordingControls.finishIndex([["Cancel"],["Stop","Send"]],local:true) == nil)
check(RecordingControls.finishIndex([["Stop dictating"]],local:false) == 0)
check(RecordingControls.finishIndex([["Cancel"],["Submit message"]],local:true) == nil)
check(TranscriptGate.ready(pressed:true,micReturned:false,stillRecording:false))
check(TranscriptGate.ready(pressed:false,micReturned:true,stillRecording:false))
check(!TranscriptGate.ready(pressed:false,micReturned:false,stillRecording:false))
check(!TranscriptGate.ready(pressed:true,micReturned:true,stillRecording:true))
check(!TranscriptGate.ready(pressed:true,micReturned:false,stillRecording:true))

for label in ["Confirm audio", "Use recording", "Finish voice input", "Finalizar ditado", "Valider l’enregistrement"] {
    check(RecordingControls.finishIndex([["Cancel"],[label]],local:true) == 1)
    check(RecordingControls.finishIndex([["Cancel"],[label]],local:false) == nil)
    check(RecordingControls.finishIndex([["Cancel"],[label,"Send"]],local:true) == nil)
}
for _ in 0..<100 {
    var gate = Stability()
    let role = "AXTextArea"
    func recover(_ roles:[String], send:Bool, recording:Bool) -> Bool {
        ComposerRecovery.editorIndex(roles:roles,originalRole:role,hasDictate:false,
                                     hasSend:send, recording:recording) != nil
    }
    check(!recover([role],send:true,recording:true))
    check(!recover([role,role],send:true,recording:false))
    check(!recover(["AXTextField"],send:true,recording:false))
    check(!recover([role],send:false,recording:false))
    check(recover([role],send:true,recording:false))
    check(RecordingControls.finishIndex([["Send message"]],local:true) == nil)
    let result = "Bonjour, ça va ?"
    for _ in 0..<3 { check(gate.accept(result,finished:true) == nil) }
    let text = gate.accept(result,finished:true)
    check(text == result)
    check(Snapshot(text:"A B",range:NSRange(location:2,length:0)).replacing(with:text!) == "A Bonjour, ça va ?B")
}
do {
    func added(_ before: String, _ after: String) -> String? { Dictated(before: before, after: after)?.text }
    check(added("", "Bonjour.") == "Bonjour.")
    check(added("\n", "Bonjour.") == "Bonjour.")
    check(added("Salut", "Salut") == nil)
    check(added("Salut\n", "Salut\n") == nil)
    check(added("Salut", "Salut ça va ?") == "ça va ?")
    check(added("Salut", "Salut ça va ?\n") == "ça va ?")
    check(added("Salut ", "Salut\u{00A0}ça va ?") == "ça va ?")
    check(added("test", "the test") == "the")
    check(added("un deux", "un petit deux") == "petit")
    check(added("Ligne 1\nLigne 2", "Ligne 1\nLigne 2 fin") == "fin")
    check(added("Salut", "Bonjour tout le monde") == nil)
    check(added("Salut", "") == nil)
    check(Dictated(before: "👍 ok", after: "👍 ok oui")?.range == NSRange(location: 5, length: 4))
}
for id in ["mic_button", "recording_stop_button", "send_button", "stc_button", ""] {
    check(GeminiControls.matches(.start, id:id) == (id == "mic_button"))
    check(GeminiControls.matches(.finish, id:id) == (id == "recording_stop_button"))
    check(!GeminiControls.matches(.cancel, id:id))
}
print("\(count) checks passed")
