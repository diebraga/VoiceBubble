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
var stable = Stability()
for _ in 1...5 { check(stable.accept("pending",finished:false) == nil) }
check(stable.accept("partial",finished:true) == nil)
for _ in 1...3 { check(stable.accept("bonjour",finished:true) == nil) }
check(stable.accept("bonjour",finished:true) == "bonjour")
check(stable.accept("",finished:true) == nil)
print("\(count) checks passed")
