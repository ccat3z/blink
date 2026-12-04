////////////////////////////////////////////////////////////////////////////////
//
// B L I N K
//
// Copyright (C) 2016-2024 Blink Mobile Shell Project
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
@testable import Blink

/// Fill geometry on the iPhone Duo: `LayoutConstraintManager.duoFillInsets`.
/// The terminal ignores the Dynamic Island and the camera: a margin that only
/// exists because an occlusion region sits in it is dropped to the minimum.
/// The numbers come from the Duo simulator (outer screen); the inner screen
/// and the Live Activity card are synthetic, the simulator cannot show them.
final class DuoFillLayoutTests: XCTestCase {
  private let outer = CGRect(x: 0, y: 0, width: 466, height: 678)
  private let inner = CGRect(x: 0, y: 0, width: 669, height: 951)
  private let outerSafe = UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)
  private let outerMargins = UIEdgeInsets(top: 0, left: 20, bottom: 34, right: 84)
  private let outerCorners = UIEdgeInsets(top: 17.33, left: 0, bottom: 0, right: 0)
  /// The Dynamic Island at rest and the camera housing, in the outer screen's
  /// top-right column.
  private let island = CGRect(x: 399.7, y: 29.3, width: 37, height: 37)
  private let column = CGRect(x: 382, y: 0, width: 84, height: 82)

  private func insets(_ bounds: CGRect, safe: UIEdgeInsets, margins: UIEdgeInsets, corners: UIEdgeInsets = .zero,
                      regions: [CGRect]) -> UIEdgeInsets {
    LayoutConstraintManager.duoFillInsets(
      inBounds: bounds, safeArea: safe, margins: margins, corners: corners,
      regions: regions.map { NSValue(cgRect: $0) })
  }

  private func assertInsets(_ insets: UIEdgeInsets, _ top: CGFloat, _ left: CGFloat, _ bottom: CGFloat, _ right: CGFloat,
                            file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(insets.top, top, accuracy: 0.01, "top", file: file, line: line)
    XCTAssertEqual(insets.left, left, accuracy: 0.01, "left", file: file, line: line)
    XCTAssertEqual(insets.bottom, bottom, accuracy: 0.01, "bottom", file: file, line: line)
    XCTAssertEqual(insets.right, right, accuracy: 0.01, "right", file: file, line: line)
  }

  /// The camera column is the island's: Fill keeps only the minimum margin
  /// there, the corner padding and a third of the home indicator stay.
  func testCameraColumnIsIgnored() {
    let result = insets(outer, safe: outerSafe, margins: outerMargins, corners: outerCorners,
                        regions: [island, column])
    assertInsets(result, 17.33, 8, 34.0 / 3, 8)
  }

  /// The housing alone is enough to tell the margin is the island's.
  func testHousingAloneIsIgnored() {
    let result = insets(outer, safe: outerSafe, margins: outerMargins, regions: [column])
    assertInsets(result, 8, 8, 34.0 / 3, 8)
  }

  /// Before the regions arrive (first second after launch) upstream's rule applies.
  func testWithoutRegionsKeepsTheThirdRule() {
    let result = insets(outer, safe: outerSafe, margins: outerMargins, corners: outerCorners, regions: [])
    assertInsets(result, 17.33, 8, 34.0 / 3, 28)
  }

  /// An inner screen with the island in a top status-bar margin.
  func testTopMarginWithTheIslandIsIgnored() {
    let topIsland = CGRect(x: 316, y: 11, width: 37, height: 37)
    let result = insets(inner, safe: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
                        margins: UIEdgeInsets(top: 59, left: 20, bottom: 34, right: 20), regions: [topIsland])
    assertInsets(result, 8, 8, 34.0 / 3, 8)
  }

  /// A Live Activity reaching past the margin is no island at rest: it marks
  /// nothing, and with the island at rest alongside the result is the same.
  func testLiveActivityChangesNothing() {
    let card = CGRect(x: 150, y: 29, width: 287, height: 84)
    let topIsland = CGRect(x: 316, y: 11, width: 37, height: 37)
    let safe = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    let margins = UIEdgeInsets(top: 59, left: 20, bottom: 34, right: 20)
    let atRest = insets(inner, safe: safe, margins: margins, regions: [topIsland])
    let during = insets(inner, safe: safe, margins: margins, regions: [topIsland, card])
    XCTAssertEqual(atRest, during)
    assertInsets(during, 8, 8, 34.0 / 3, 8)
  }

  /// Corner padding still applies on an ignored margin.
  func testCornersStillApply() {
    let result = insets(outer, safe: outerSafe, margins: outerMargins,
                        corners: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 12), regions: [island, column])
    assertInsets(result, 8, 8, 34.0 / 3, 12)
  }
}
