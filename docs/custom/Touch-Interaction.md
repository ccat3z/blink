# Touch interaction

How touches on the terminal are routed in this fork. The gesture code lives in
`WKWebViewGesturesInteraction` (`Blink/WebKit/WKWebView.swift`).

## Tap: click only

A one-finger tap reports a mouse click to the terminal (`term_reportMouseClick`)
and nothing else. It never brings the keyboard up, so tapping in a TUI does not
summon the keyboard as a side effect. The click is sent whenever the terminal
owns the keyboard input (`KBTracker.shared.input === webView`), which stays
true while the software keyboard is hidden.

WebKit itself refocuses the hidden input element on a tap
(`_singleTapRecognized` → `becomeFirstResponder`), which would undo a dismissed
keyboard. `SmarterTermInput.keyboardDismissed`, set by `dismissKeyboard()` and
cleared by `TermController.activateInput()`, blocks that: only an explicit
focus request brings the keyboard back.

## Two-finger tap: toggle the keyboard

Tapping with two fingers shows or hides the keyboard
(`SpaceController.toggleKeyboardAction`). Hidden means `dismissKeyboard()`, the
same path as the `hideKeyboard` command, so the accessory view is torn down and
the keyboard layout guide collapses.

Two-finger tap used to create a new shell. That moved to the smart keyboard
toolbar: the Cmd-only hide-keyboard button on iPhone is now a **New Shell**
button (`KBKeyValue.newShell`, the `tabNew` command). The `hideKeyboard`
command is still bindable to a hardware shortcut.

Swiping down on the terminal no longer dismisses the keyboard: the
`keyboardDismissMode = .interactive` on the gesture scroll views is gone.

## Text selection

Unchanged from upstream Blink: WebKit's native selection (long press places a
caret with the loupe, double tap selects a word, the edit menu offers
Copy/Paste) works alongside Blink's own hold-to-drag mouse emulation. A hold
arms the drag and the press follows on lift, once WebKit has placed the caret.

Failing Blink's long-press recognizer from `gestureRecognizerShouldBegin`
breaks WebKit's selection: the caret only lands while the hold has pulled the
scrollers out of the way, which is a side effect of Blink's recognizer
recognizing. Gate the *reporting* in `_on1fTap` / `_onLongPress` instead, if a
selection mode is ever wanted again.

## Keyboard dismiss hold

`KBDismissHold` (`SpaceController+KBDismissHold.swift`) keeps a dismissed
keyboard down when the window leaves and returns to the front: backgrounding
the app and coming back, Control Center, the app switcher, another window. The
keyboard counts as down when the input is not first responder on the way out
(`SpaceController._inputHasFocus`); it is released by an explicit focus
request: the two-finger tap, a command, a dismissed sheet. There is no
tap-to-focus release anymore.

The same state travels in the scene's `UIState` (`keyboardDown`), so when iOS
reclaims the app in the background and cold-restores the scene, the keyboard
stays down as well. It is recorded as unknown while a sheet or the lock screen
is up, since those resign the input without the user dismissing anything.

`KBTracker.isHardwareKB` is a dead flag: its only writer
(`detectHardwareKBWithSoftwareKBHeight`) has no callers, so it stays at its
initial `true`. Nothing that matters should depend on it.

## Switching terminals keeps the keyboard state

Swiping between shells, the `tab*` commands, closing a shell and creating a
new one all go through `SpaceController._handoffInputToCurrentTerm`, which
attaches the keyboard input to the terminal coming on screen and reads whether
the input had focus *before* the handoff (`isRealFirstResponder`, so a hardware
keyboard counts as focused). Focused stays focused, keyboard up; unfocused
stays unfocused, keyboard down. Only `focusOnShell` (two-finger tap, command,
dismissed sheet, window activation) brings the keyboard up.

`TermController.activateInput(focused: false)` also sets `keyboardDismissed`
on the new terminal, so a tap cannot undo it, and `_becomeFirstResponder`
refuses while that flag stands. That covers the deferred paths too: a
cold-restored shell becomes first responder from `deviceIsReady` only when the
focus was requested. When a shell closes, the focus is read before the session
stops, because the closing terminal's view takes the keyboard with it.
