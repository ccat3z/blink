# iPhone Duo: Fill ignores the Dynamic Island

Layout modes are resolved by `LayoutConstraintManager`
(`Blink/Terminal/LayoutConstraintManager.m`). Fill is only offered on iPad and
Duo (`+supportsLayoutMode:`) and is the default on both.

On the Duo the system chrome is asymmetric. In portrait the safe area is
`{0, 0, 34, 84}`: the camera and the Dynamic Island sit in an 84 pt column at
the top-right corner, not in a top status bar. Upstream's Fill takes every
safe inset down to a third (minimum 8 pt), so the terminal's right edge landed
at 28 pt from the screen edge, right under the island.

A Live Activity grows the island and moves UIKit's reserved regions. That
must not touch the terminal: resizing for it would reflow the shell (vim,
tmux) every time a timer or a call shows up. Fill on the Duo therefore ignores
the island in every state, in two ways:

- **Settled once per geometry.** `updateConstraintsForCurrentState` keeps the
  insets it computed for the current superview size (`duoFillSize`) and
  returns early for every later callback, whatever moved the safe area, the
  margins or the regions. Only a size change (rotation, fold, window move)
  or a layout mode change recomputes. The regions and the root margins
  arrive about a second after the window, so right after a compute it
  re-evaluates ten times at 0.3 s and then stays put.
- **Only edge-anchored regions count.** `-occlusionClearanceInView:safeArea:`
  reads the occlusion regions (iOS 27.1+) in the terminal view's coordinates
  and takes only those anchored to a screen edge and entirely inside the
  unsafe margin: the camera housing (`382 0 84 82`). The island floats in
  that margin (`399.7 29.3 37 37`) and is never counted, so the hardware
  clearance is stable at 84 pt on the right of the inner screen in portrait.
  The rest keeps the third-and-corner rule (`{17, 8, 11}` on the other
  edges).

`TermView.updateConstraints` must not read the regions: UIKit re-runs it
whenever they change, which is exactly the Live Activity trigger.

## Folded: the outer screen keeps the column

The outer screen is too narrow to give up the camera column, so Fill avoids
it only while the hinge is not closed. `TermView` installs a
`UIHingeInteraction` (iOS 27.1) when it joins a window and feeds
`DeviceInfo.updateHingeStatus:`; `isFolded` is `UIHingeStatusClosed`. A change
calls `invalidateDuoFillLayout`, since the posture moves the chrome without
necessarily resizing the window first. Folded, Fill is the plain third-and-
corner rule again and the terminal runs under the island, as before the
camera clearance existed.

The simulator reports the hinge as closed (`status=1`, angle 0): it models
the outer screen, so on it Fill never avoids the column.

Division regions (the fold, active only while partly open) are not handled;
the simulator cannot emulate the posture.
