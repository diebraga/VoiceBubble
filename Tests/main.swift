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
