//////////////////////////////////////////////////////////////////////////////////
//
// B L I N K
//
// Copyright (C) 2016-2026 Blink Mobile Shell Project
//
// This file is part of Blink.
//
// Blink is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Blink is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Blink.  If not, see <http://www.gnu.org/licenses/>.
//
// In addition, Blink is also subject to certain additional terms under
// GNU GPL version 3 section 7.
//
// You should have received a copy of these additional terms immediately
// following the terms and conditions of the GNU General Public License
// which accompanied the Blink Source Code.  If not, see
// <http://www.github.com/blinksh/blink>.
//
////////////////////////////////////////////////////////////////////////////////

import XCTest

/// Layout modes on the iPhone Duo simulator. The simulator reports the hinge
/// as closed, so these cover the outer screen; the inner screen and a Live
/// Activity are covered by `DuoFillLayoutTests` on the geometry function.
///
/// Run on the Duo, nothing else has Fill on a phone:
/// `xcodebuild test -scheme Blink -destination 'platform=iOS Simulator,name=iPhone Duo' -only-testing:BlinkUITests`
final class BlinkUITests: XCTestCase {

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  /// The Duo's model identifier (`iPhone19,4`), from the simulator environment
  /// or `utsname`, whichever the test runner sees.
  private var duoModel: String {
    var info = utsname()
    uname(&info)
    let machine = withUnsafePointer(to: &info.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
    }
    let env = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "-"
    return "\(env)/\(machine)"
  }

  private var isDuo: Bool { duoModel.contains("iPhone19,4") }

  /// Launches Blink and waits for the first terminal and for Fill to settle
  /// (it keeps re-evaluating for 3 s after launch).
  private func launchTerminal() -> (window: XCUIElement, terminal: XCUIElement) {
    let app = XCUIApplication()
    app.launch()
    let terminal = app.webViews.firstMatch
    XCTAssertTrue(terminal.waitForExistence(timeout: 30), "the terminal did not appear")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 4))
    return (app.windows.firstMatch, terminal)
  }

  /// Fill ignores the Dynamic Island: the 84 pt camera column on the right
  /// gets the 8 pt minimum like any other margin, the top only the corner
  /// padding.
  @MainActor
  func testFillIgnoresTheCameraColumn() throws {
    try XCTSkipUnless(isDuo, "Fill is only offered on the Duo, this is \(duoModel)")
    let (window, terminal) = launchTerminal()
    let windowFrame = window.frame
    let terminalFrame = terminal.frame
    XCTAssertEqual(terminalFrame.minX, 8, accuracy: 2, "left margin")
    XCTAssertEqual(windowFrame.maxX - terminalFrame.maxX, 8, accuracy: 2, "right margin: the camera column is ignored")
    XCTAssertEqual(terminalFrame.minY, 17, accuracy: 3, "top: corner padding")
    // The bottom follows the keyboard, which is up after launch; not checked.
  }
}
