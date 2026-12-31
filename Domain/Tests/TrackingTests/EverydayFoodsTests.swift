import Foundation
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods

struct EverydayFoodsTests {
  @Test func everyLineIsReadAndNamesAFoodOfTheTable() throws {
    let names = Dictionary(uniqueKeysWithValues: table.map { ($0.id, $0.name) })
    let lines = EverydayFoods.text.split(separator: "\n")
      .filter { !$0.hasPrefix("#") }
    #expect(EverydayFoods.bundled.count == lines.count)
    #expect(EverydayFoods.bundled.count > 200)
    for listed in EverydayFoods.bundled {
      // So that new data cannot quietly change what a name is matched to.
      #expect(names[listed.id] == listed.foodName, "\(listed.name)")
    }
  }

  @Test func eachNameFindsItsOwnFoodAndNoTwoNamesAreAlike() {
    let matcher = FoodMatcher(search: FoodSearch(foods: table))
    for listed in EverydayFoods.bundled {
      #expect(matcher.match(listed.name)?.id == listed.id, "\(listed.name)")
    }
  }
}

/// Names as a photo model might say them, with about the energy in kJ per 100 g of the food each
/// means, or none where no one food is meant. A match has to be within a quarter of it.
private let expected: [(String, Int?)] = [
  ("rice", 650), ("white rice", 650), ("brown rice", 650), ("fried rice", 800), ("pasta", 600),
  ("spaghetti", 600), ("penne", 600), ("spaghetti bolognese", 550), ("lasagne", 650),
  ("noodles", 600), ("porridge", 380), ("oats", 380), ("oatmeal", 380), ("muesli", 1600),
  ("cornflakes", 1580), ("egg", 600), ("fried egg", 700), ("poached egg", 580),
  ("scrambled eggs", 550), ("bacon", 1100), ("bread", 1050), ("toast", 1250), ("white toast", 1250),
  ("wholemeal toast", 1150), ("sourdough", 1000), ("croissant", 1600), ("bagel", 1100),
  ("muffin", 1500), ("pancakes", 900), ("cheese sandwich", 1250), ("ham sandwich", 1000),
  ("toasted cheese sandwich", 1350), ("burger", 750), ("cheeseburger", 1050), ("hot chips", 1000),
  ("fries", 1000), ("french fries", 1000), ("potato chips", 2150), ("pizza", 1100),
  ("meat pie", 950), ("sausage roll", 1150), ("dumplings", 750), ("sushi", 620), ("laksa", 400),
  ("chicken curry", 580), ("butter chicken", 620), ("chicken breast", 650),
  ("grilled chicken", 650), ("cooked chicken", 650), ("roast chicken", 750),
  ("fried chicken", 1200), ("schnitzel", 950), ("steak", 650), ("beef", 700), ("mince", 850),
  ("pork", 700), ("pork chop", 700), ("lamb chop", 750), ("sausages", 1000), ("ham", 470),
  ("salmon", 1050), ("tuna", 650), ("fish", 600), ("battered fish", 1000), ("prawns", 420),
  ("shrimp", 420), ("tofu", 550), ("broccoli", 130), ("cauliflower", 110), ("green beans", 120),
  ("peas", 280), ("carrot", 150), ("corn", 400), ("potato", 360), ("roast potatoes", 600),
  ("mashed potato", 380), ("sweet potato", 370), ("pumpkin", 200), ("lettuce", 60), ("tomato", 75),
  ("cucumber", 55), ("capsicum", 110), ("bell pepper", 110), ("red pepper", 115),
  ("green pepper", 80), ("yellow pepper", 115), ("red onion", 120), ("green onion", 120),
  ("spring onion", 120), ("mushrooms", 180), ("ginger", 130), ("avocado", 800),
  ("white beans", 400), ("red lentils", 400), ("baked beans", 370), ("apple", 230), ("banana", 370),
  ("orange", 170), ("pear", 240), ("grapes", 270), ("strawberries", 120), ("watermelon", 130),
  ("mango", 250), ("milk", 270), ("skim milk", 145), ("soy milk", 250), ("rice milk", 220),
  ("chocolate milk", 340), ("hot chocolate", 330), ("coconut milk", 700), ("coconut water", 60),
  ("coffee", 200), ("black coffee", 8), ("flat white", 200), ("latte", 200), ("cappuccino", 200),
  ("tea", 2),
  ("orange juice", 150), ("apple juice", 150), ("cola", 180), ("beer", 150), ("wine", 320),
  ("yoghurt", 320), ("greek yoghurt", 500), ("cheese", 1680), ("feta", 1100), ("ice cream", 850),
  ("cheesecake", 1350), ("lamington", 1300), ("crackers", 1900), ("walnuts", 2850),
  ("chocolate", 2200), ("olive oil", 3700), ("butter", 3050), ("peanut butter", 2550),
  ("ketchup", 450), ("tomato sauce", 450), ("bbq sauce", 750), ("soy sauce", 200), ("salsa", 140),
  ("hummus", 1200), ("a slice of white bread", 1050), ("a glass of milk", 270), ("a cup of tea", 2),
  ("half an avocado", 800), ("2 eggs", 600), ("a lemon wedge", 115), ("salmon fillet", 1050),
  ("a bowl of porridge", 380), ("sauce", nil), ("salad", nil), ("chips", nil), ("meat", nil),
  ("vegetables", nil), ("soup", nil), ("curry", nil), ("dressing", 1500), ("juice", nil),
  ("sandwich", nil), ("toasted sandwich", nil), ("custard pie", nil), ("flat", nil), ("white", nil),
  ("toasted", nil), ("fried", nil), ("sweet", nil), ("green", nil), ("cake", nil), ("beans", nil),
  ("fish and chips", nil), ("unicorn", nil), ("cream cheese", 1400), ("calamari", 750),
  ("fried calamari", 750), ("calamari rings", 750), ("squid", 400), ("chicken wing", 1100),
  ("roast lamb", 750), ("roast pork", 800), ("corned beef", 500), ("instant noodles", 550),
  ("chicken salad", 350), ("tuna sandwich", 900), ("baked potato", 380), ("roast pumpkin", 350),
  ("mixed vegetables", 200), ("cabbage", 95), ("celery", 70), ("eggplant", 130),
  ("lemonade", 170), ("coke", 180), ("soft drink", 180), ("smoothie", 280), ("sugar", 1650),
  ("margarine", 2500), ("weet-bix", 1500), ("weetbix", 1500), ("roast turkey", 700),
]

struct MatchedEnergyTests {
  @Test(arguments: expected)
  func landsNearTheEnergyOfWhatWasSaid(name: String, about: Int?) {
    let found = FoodMatcher(search: FoodSearch(foods: table)).match(name)
    guard let about else {
      #expect(found == nil, "\(found?.name ?? "")")
      return
    }
    let energy = found?.energyPer100g.kilojoules ?? -1000
    // Drinks with next to no energy are allowed a few kilojoules.
    #expect(abs(energy - about) <= max(about / 4, 3), "\(found?.name ?? "none"): \(energy)")
  }
}
