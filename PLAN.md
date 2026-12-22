# VoiceBubble validation plan

- [x] Separate repository, original microphone artwork and macOS icon.
- [x] Implement nonactivating panel, adjustable hit area, drag lock, VoiceOver label and optional sounds.
- [x] Implement volume history, reduced motion and optional silence timer.
- [x] Implement labelled dictation controls, empty-draft guard, stable-result detection and guarded insertion.
- [x] Test the policy with simulated strings, Unicode ranges, changed selections, unsafe labels and partial results.
- [x] With user authorization, inspect actual Dictate / finish / cancel controls. Confirm no accidental send and verify that the composer exposes its value. Never guess an unlabeled button.
- [ ] Test a disposable TextEdit document. Include accents, emoji, an existing selection and a pre-existing ChatGPT draft. Check the clipboard stays unchanged.
- [x] Insert into TextEdit, a web textarea and a rich web editor (WebKit), including consecutive dictations and a retry after a failed insertion.
- [ ] Try denying microphone access, using headphones, taking a long pause, switching windows, cancelling and disconnecting the network. Confirm recording actually ends.
- [ ] Test VoiceOver and separate unsent drafts in Mail, Gmail, WhatsApp, Word, VS Code, Instagram and web forms in Chrome and Edge. Record unsupported editors before adding any opt-in fallback.
- [ ] Validate login launch, multiple displays, fullscreen and permission persistence on a signed distribution build.

Keep an existing dictation tool available until the live tests pass.
