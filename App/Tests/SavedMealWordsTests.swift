import Testing
import Tracking

@testable import ChillyBin

@MainActor @Suite struct SavedMealWordsTests {
  @Test(arguments: [
    (SavedMeal.Refusal.name(.noName), "Enter a name."),
    (.name(.nameTooLong), "Use 60 characters or fewer."),
    (.name(.nameNotPlain), "Use plain text in the name."),
    (.foods(.noFoods), "Add a food first."),
    (.full, "You can keep 100 saved meals. Remove one to save another."),
  ])
  func aMealThatCannotBeKeptSaysWhy(refusal: SavedMeal.Refusal, words: String) {
    #expect(refusal.words(in: .calories) == words)
  }
}
