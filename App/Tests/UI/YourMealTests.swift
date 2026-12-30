import XCTest

/// A meal of several foods, all in one test so that the app is launched once. Every typed value is
/// made up.
final class YourMealTests: XCTestCase {
  private let bread = "Bread, white, toasted"

  @MainActor
  func testFoodsAreListedChangedAndSavedAsOneMealAndCancellingAsksFirst() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()

    try searchThenType(app)
    assertClosingAsks(app)
    try changeTypeAndSave(app)
    discard(app)
    try logAllOfItAgain(app)
  }

  /// Ends on "Your meal" with bread and jam, a third food added and taken off again.
  @MainActor
  private func searchThenType(_ app: XCUIApplication) throws {
    openSearch(app)
    var chosen = ""
    try addBread(app, by: "Add another food", serves: 2) {
      chosen = try chooseAnotherType(app)
    }
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    // The one chosen on the bread's screen, as the sheet has one meal.
    XCTAssertEqual(app.buttons["meal-type"].firstMatch.label, chosen)
    assertShown(
      ["\(bread), 2 × 1 slice, regular, 27 g, 160 calories", "Total, 160 calories"], in: app)

    typeFood("Jam", "50", in: app)
    typeFood("Tea", "10", in: app)
    assertShown(["Jam, 50 calories", "Total, 220 calories"], in: app)
    let remove = app.buttons["Remove Tea"]
    XCTAssertGreaterThanOrEqual(remove.frame.width, 44)
    XCTAssertGreaterThanOrEqual(remove.frame.height, 44)
    remove.tap()
    XCTAssertTrue(remove.waitForNonExistence(timeout: 10))
    assertShown(["Total, 210 calories"], in: app)
  }

  /// `beforehand` is done on the bread's screen, before `button` is tapped.
  @MainActor
  private func addBread(
    _ app: XCUIApplication, by button: String, serves: Int,
    beforehand: @MainActor () throws -> Void = {}
  ) throws {
    let search = app.textFields["Search foods"]
    XCTAssertTrue(search.waitForExistence(timeout: 10))
    search.typeText("white toasted")
    let row = app.buttons["\(bread), 1 slice, regular, 27 g, 80 calories"]
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    row.tap()
    XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 10))
    for _ in 1..<serves { app.buttons["More serves"].tap() }
    try beforehand()
    app.buttons[button].tap()
  }

  /// A swipe down leaves the sheet open, over a screen opened from "Your meal" too, and "Cancel"
  /// asks.
  @MainActor
  private func assertClosingAsks(_ app: XCUIApplication) {
    assertASwipeDownLeavesTheFoods(app)
    let bar = app.navigationBars["Your meal"]
    swipeDown(on: bar, in: app)
    XCTAssertFalse(bar.waitForNonExistence(timeout: 3))
    assertShown(["Total, 210 calories"], in: app)
    app.buttons["Cancel"].tap()
    let question = app.alerts["Discard this meal?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Keep meal"].tap()
    XCTAssertTrue(question.waitForNonExistence(timeout: 10))
    assertShown(["Total, 210 calories"], in: app)
  }

  @MainActor
  private func assertASwipeDownLeavesTheFoods(_ app: XCUIApplication) {
    app.buttons["typeItIn"].tap()
    let typing = app.navigationBars["Type it in"]
    XCTAssertTrue(typing.waitForExistence(timeout: 10))
    swipeDown(on: typing, in: app)
    XCTAssertFalse(typing.waitForNonExistence(timeout: 3))
    typing.buttons.firstMatch.tap()
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "listed-food").count, 2)
    assertShown(
      ["\(bread), 2 × 1 slice, regular, 27 g, 160 calories", "Jam, 50 calories"], in: app)
  }

  @MainActor
  private func swipeDown(on bar: XCUIElement, in app: XCUIApplication) {
    bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
      forDuration: 0.05,
      thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
  }

  @MainActor
  private func changeTypeAndSave(_ app: XCUIApplication) throws {
    _ = try chooseAnotherType(app)
    try saveProof("s9-your-meal")
    // Tapped twice, which must still save one meal.
    app.buttons["Save meal"].doubleTap()
    assertShown(["Total today, 210 calories"], in: app)
    assertMeal("\(bread), 160 calories, Jam, 50 calories, total 210 calories", in: app)
    XCTAssertEqual(app.buttons.matching(identifier: "meal").count, 1)
  }

  @MainActor
  private func discard(_ app: XCUIApplication) {
    openForm(app)
    type("Soup", into: "Name", of: app)
    type("300", into: "Calories", of: app)
    app.buttons["Add another food"].tap()
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    app.buttons["Cancel"].tap()
    let question = app.alerts["Discard this meal?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Discard"].tap()
    assertShown(["Total today, 210 calories"], in: app)
  }

  /// A recent meal of two foods lists both, and a food searched from there is added to them.
  @MainActor
  private func logAllOfItAgain(_ app: XCUIApplication) throws {
    openSearch(app)
    let recent = app.buttons.matching(identifier: "recent-meal").firstMatch
    XCTAssertTrue(recent.waitForExistence(timeout: 30))
    // Its foods and energy, with no type, as the new meal gets its own.
    XCTAssertEqual(recent.label, "\(bread), Jam, 210 calories")
    recent.tap()
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "listed-food").count, 2)
    app.buttons["searchFoods"].tap()
    try addBread(app, by: "Add to meal", serves: 1)
    assertShown(["Total, 290 calories"], in: app)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 500 calories"], in: app)
    let again = "\(bread), 160 calories, Jam, 50 calories, \(bread), 80 calories"
    assertMeal("\(again), total 290 calories", in: app)
  }
}
