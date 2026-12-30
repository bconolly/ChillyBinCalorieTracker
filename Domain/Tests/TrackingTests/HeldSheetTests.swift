import TestSupport
import Testing
import Tracking

struct HeldSheetTests {
  @Test func staysUpUntilItHasLeftTheScreen() {
    var sheet = HeldSheet<Void>()
    #expect(!sheet.isAsked && !sheet.isUp)
    sheet.open()
    #expect(sheet.isAsked && sheet.isUp)
    sheet.isAsked = false
    #expect(sheet.isUp)
    sheet.gone()
    #expect(!sheet.isUp)
  }

  @Test func askedForAgainWhileLeavingItIsStillUpWhenTheFirstHasGone() {
    var sheet = HeldSheet<String>()
    sheet.open("first")
    sheet.item = nil
    sheet.open("second")
    sheet.gone()
    #expect(sheet.item == "second" && sheet.isUp)
  }

  /// Against a plain account of it: up from being asked for until gone while not asked for.
  @Test func isUpFromBeingAskedForUntilGoneUnasked() {
    #expect(
      checkProperty { random in
        var sheet = HeldSheet<Int>()
        var asked: Int?
        var isUp = false
        for step in 0..<Int.random(in: 1...30, using: &random) {
          switch Int.random(in: 0..<3, using: &random) {
          case 0:
            sheet.open(step)
            (asked, isUp) = (step, true)
          case 1:
            sheet.item = nil
            asked = nil
          default:
            sheet.gone()
            isUp = isUp && asked != nil
          }
          guard sheet.item == asked, sheet.isUp == isUp else { return false }
        }
        return true
      })
  }
}
