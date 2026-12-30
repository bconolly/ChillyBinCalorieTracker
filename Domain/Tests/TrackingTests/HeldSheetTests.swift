import TestSupport
import Testing
import Tracking

struct HeldSheetTests {
  @Test func staysUpUntilItHasLeftTheScreen() {
    var sheet = HeldSheet()
    #expect(!sheet.isAsked && !sheet.isUp)
    sheet.open()
    #expect(sheet.isAsked && sheet.isUp)
    sheet.isAsked = false
    #expect(sheet.isUp)
    sheet.gone()
    #expect(!sheet.isUp)
  }

  @Test func askedForAgainWhileLeavingItIsStillUpWhenTheFirstHasGone() {
    var sheet = HeldSheet()
    sheet.open()
    sheet.isAsked = false
    sheet.open()
    sheet.gone()
    #expect(sheet.isAsked && sheet.isUp)
  }

  /// Against a plain account of it: up from being asked for until gone while not asked for.
  @Test func isUpFromBeingAskedForUntilGoneUnasked() {
    #expect(
      checkProperty { random in
        var sheet = HeldSheet()
        var (isAsked, isUp) = (false, false)
        for _ in 0..<Int.random(in: 1...30, using: &random) {
          switch Int.random(in: 0..<3, using: &random) {
          case 0:
            sheet.open()
            (isAsked, isUp) = (true, true)
          case 1:
            sheet.isAsked = false
            isAsked = false
          default:
            sheet.gone()
            isUp = isUp && isAsked
          }
          guard sheet.isAsked == isAsked, sheet.isUp == isUp else { return false }
        }
        return true
      })
  }
}
