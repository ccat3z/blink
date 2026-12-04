# iPhone Duo: Fill ignores the Dynamic Island

Layout modes are resolved by `LayoutConstraintManager`
(`Blink/Terminal/LayoutConstraintManager.m`). Fill is only offered on iPad and
Duo (`+supportsLayoutMode:`) and is the default on both.

## The rule

On the Duo the system chrome is asymmetric. On the outer screen in portrait
the safe area is `{0, 0, 34, 84}`: the camera and the Dynamic Island sit in
an 84 pt column at the top-right corner. Upstream's Fill takes every safe
inset down to a third, so the terminal's right edge landed 28 pt from the
screen edge and a Live Activity growing the island moved the terminal.

Fill now lays the terminal out as if the island did not exist, in every
posture:

- A safe-area margin that exists only because an occlusion region (iOS 27.1
  `reservedRegionsOfKind:`) sits entirely inside it is the island's: Fill uses
  the 8 pt minimum there instead of a third of the inset. The regions are the
  camera column (`382 0 84 82`) and the island at rest (`399.7 29.3 37 37`) on
  the outer screen; on the inner screen, whatever the system reports.
- The other margins keep upstream's rule: a third of the safe inset, minimum
  8 pt, plus the corner-adaptation padding. On the outer screen that gives
  `{17, 8, 11, 8}`.
- Nothing reacts to the island. `updateConstraintsForCurrentState` is settled
  once per superview size: every later callback (`viewSafeAreaInsetsDidChange`,
  `viewLayoutMarginsDidChange`, `viewDidLayoutSubviews`) returns early, so a
  Live Activity growing the island never resizes the terminal. Only a size
  change (rotation, fold, window move) or a mode change recomputes. The
  regions and the margins arrive about a second after the window, so right
  after a compute it re-evaluates ten times at 0.3 s and then stays put.

`TermView.updateConstraints` must not read the regions: UIKit re-runs it
whenever they change, which is exactly the Live Activity trigger.

The terminal therefore runs under the island at rest, and an expanded Live
Activity draws over its top-right. That is the point: Fill uses the whole
screen, Fit is the mode that keeps clear of the island.

## Tests

```
xcodebuild test -project Blink.xcodeproj -scheme Blink \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -only-testing:BlinkTests/DuoFillLayoutTests -only-testing:BlinkUITests
```

`+duoFillInsetsInBounds:safeArea:margins:corners:regions:` is a pure function
of the terminal view's bounds and `BlinkTests/DuoFillLayoutTests` pins it
down: the camera column ignored, the housing alone, the pre-region state at
launch, an inner screen with a top status-bar margin, a Live Activity card
changing nothing, corner padding.

`BlinkUITests` launches Blink on the Duo simulator and checks the Fill frame
against the window; it skips elsewhere. The simulator reports the hinge as
closed and models the outer screen (466×678); it cannot show a Live Activity.
Nothing drives the simulator by hand for this.

Division regions (the fold, active only while partly open) are not handled;
the simulator cannot emulate the posture.
