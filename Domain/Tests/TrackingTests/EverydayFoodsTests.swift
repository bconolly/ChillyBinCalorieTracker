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

  @Test func everyNameHasAServeOfItsOwnThatItsFoodCanBeOfferedIn() throws {
    let foods = Dictionary(uniqueKeysWithValues: table.map { ($0.id, $0) })
    for listed in EverydayFoods.bundled {
      switch listed.serve {
      case .labelled(let label):
        // "100 g" stands for having no serve, so a weight of 100 g is written as a weight.
        #expect(label != Food.fallbackServeLabel, "\(listed.name)")
        #expect(foods[listed.id]?.serves.contains { $0.label == label } == true, "\(listed.name)")
      case .weighed(let grams):
        #expect((3...600).contains(grams), "\(listed.name)")
      case .usual:
        Issue.record("\(listed.name) has a weight that no portion can have")
      }
    }
  }

  @Test(arguments: [
    ("toast", 2, "2 × 1 slice, regular, 27 g"), ("egg", 2, "2 × 1 egg, 47 g"),
    ("spaghetti bolognese", 1, "400 g"), ("green curry", 1, "350 g"), ("spaghetti", 1, "250 g"),
    ("beef mince", 1, "150 g"), ("orange juice", 1, "250 g"), ("ice cream", 2, "2 × 1 scoop, 66 g"),
    ("sausages", 3, "3 × 1 sausage, regular, 89 g"), ("mashed potato", 1, "150 g"),
    ("grilled toast", 1, "1 slice, regular, 27 g"),
  ])
  func offersWhatWasCountedInTheServeOfItsName(name: String, count: Int, amount: String) throws {
    let matcher = FoodMatcher(search: FoodSearch(foods: table))
    let seen = SeenFoods([SeenFood(name: name, count: count)])
    let matched = try #require(matcher.matched(seen).first)
    let food = try #require(matched.food)
    let portion = Portion.first(of: food, count: count, serve: matched.serve)
    #expect(portion.amountText == amount)
  }

  @Test(arguments: [
    ("fries", 15, 1), ("potato wedges", 6, 1), ("almonds", 10, 1), ("crisps", 10, 1),
    ("grapes", 10, 1), ("calamari", 8, 1), ("tofu", 5, 1), ("eggs", 6, 6), ("toast", 5, 5),
    ("sushi", 8, 8), ("calamari rings", 8, 8), ("boiled potato", 4, 4), ("beef", 5, 5),
    ("pumpkin", 5, 5), ("roast pumpkin", 4, 4), ("kiwi", 4, 4), ("kiwi fruit", 4, 4),
    ("kiwifruit", 4, 4), ("mandarin", 6, 6), ("sponge cake", 6, 6), ("fruit cake", 6, 6),
    ("banana bread", 6, 6),
  ])
  func countsPiecesOnlyWhereAServeIsOnePiece(name: String, seen: Int, serves: Int) throws {
    let matcher = FoodMatcher(search: FoodSearch(foods: table))
    let matched = try #require(matcher.matched(SeenFoods([SeenFood(name: name, count: 1)])).first)
    let food = try #require(matched.food)
    let one = Portion.first(of: food, count: 1, serve: matched.serve)
    let all = Portion.first(of: food, count: seen, serve: matched.serve)
    #expect(all.tenthsOfAGram == one.tenthsOfAGram * serves, "\(all.amountText)")
  }

  @Test(arguments: [
    ("grilled cheese", "F007889"), ("steamed bun", "F008836"), ("grilled calamari", "F008825"),
    ("baked potato wedges", "F007411"), ("roasted pumpkin", "F007548"),
    ("roasted lamb", "F010340"), ("roasted pork", "F010358"), ("roasted chicken", "F002568"),
    ("barbecued chicken", "F002568"), ("roasted tomato", "F009193"),
    ("roast tomato", "F009193"), ("barbecued sausages", "F008106"), ("chips", "F007238"),
    ("hot chips", "F007238"), ("potato chips", "F007238"), ("packet of chips", "F007193"),
    ("crisps", "F007193"), ("shepherd's pie", "F006662"), ("shepherds pie", "F006662"),
    ("shepherd’s pie", "F006662"), ("cottage pie", "F006662"),
  ])
  func takesEachNameAsTheFoodMeant(name: String, id: String) {
    #expect(FoodMatcher(search: FoodSearch(foods: table)).match(name)?.id == id)
  }

  /// Each of these is over 100 g and comes by the piece, so that several can really be meant.
  private static let bigPieces: Set = [
    "burger", "hamburger", "beef burger", "cheeseburger", "chicken burger", "fish burger",
    "meat pie", "apple pie", "sausage roll", "muffin", "blueberry muffin", "chocolate muffin",
    "banana muffin", "bagel", "danish", "danish pastry", "samosa", "fried chicken",
    "burrito", "chicken wrap", "falafel wrap", "kebab", "salad wrap", "lemon meringue pie",
    "custard tart",
  ]

  @Test func aBigServeMultipliesAboveThreeOnlyWhereNamedHere() throws {
    let foods = Dictionary(uniqueKeysWithValues: table.map { ($0.id, $0) })
    var multiplied: Set<String> = []
    for listed in EverydayFoods.bundled {
      let food = try #require(foods[listed.id])
      let serve = listed.firstServe(of: food)
      let one = Portion.first(of: food, count: 1, serve: serve).tenthsOfAGram
      for count in 4...20 where one > 1000 {
        if Portion.first(of: food, count: count, serve: serve).tenthsOfAGram != one {
          multiplied.insert(listed.name)
        }
      }
    }
    #expect(multiplied == Self.bigPieces)
  }

  @Test(arguments: [
    "= 9223372036854775807 g", "= -9223372036854775808 g", "= 0 g", "= 10001 g",
  ])
  func takesNoWeightThatCannotBeAPortion(text: String) {
    #expect(ListedServe(text) == .usual)
    #expect(ListedServe("= 10000 g") == .weighed(grams: 10_000))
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
  ("fries", 1000), ("french fries", 1000), ("potato chips", 1000), ("pizza", 1100),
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
  ("coffee", 8), ("black coffee", 8),
  ("white coffee", 200), ("milky coffee", 200), ("milk coffee", 200), ("coffee with milk", 200),
  ("flat white", 200), ("latte", 200), ("cappuccino", 200),
  ("tea", 2),
  ("orange juice", 150), ("apple juice", 150), ("cola", 180), ("beer", 150), ("wine", 320),
  ("yoghurt", 320), ("greek yoghurt", 500), ("cheese", 1680), ("feta", 1100), ("ice cream", 850),
  ("cheesecake", 1350), ("lamington", 1300), ("crackers", 1900), ("walnuts", 2850),
  ("chocolate", 2200), ("olive oil", 3700), ("butter", 3050), ("peanut butter", 2550),
  ("ketchup", 450), ("tomato sauce", 450), ("bbq sauce", 750), ("soy sauce", 200), ("salsa", 140),
  ("hummus", 1200), ("a slice of white bread", 1050), ("a glass of milk", 270), ("a cup of tea", 2),
  ("half an avocado", 800), ("2 eggs", 600), ("a lemon wedge", 115), ("salmon fillet", 1050),
  ("a bowl of porridge", 380), ("sauce", nil), ("salad", nil), ("chips", 1000), ("meat", nil),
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

/// Within a quarter of the energy meant, or no food where none is. Drinks with next to no energy
/// are allowed a few kilojoules.
private func isNear(_ found: Food?, _ about: Int?) -> Bool {
  guard let about else { return found == nil }
  let energy = found?.energyPer100g.kilojoules ?? -1000
  return abs(energy - about) <= max(about / 4, 3)
}

struct MatchedEnergyTests {
  @Test(arguments: expected)
  func landsNearTheEnergyOfWhatWasSaid(name: String, about: Int?) {
    let found = FoodMatcher(search: FoodSearch(foods: table)).match(name)
    #expect(isNear(found, about), "\(found?.name ?? "none")")
  }
}

/// Names the photo model gave when tried on real photos, and ones with words that change a food's
/// energy little, with about its energy in kJ per 100 g, or none.
private let heard: [(String, Int?)] = [
  ("toast", 1250), ("butter", 3050), ("bacon", 1100), ("egg", 600), ("egg, fried", 600),
  ("eggs", 600), ("pancake", 900), ("syrup", 1100), ("spaghetti bolognese", 550),
  ("spaghetti", 600), ("beef mince", 850), ("peas", 280), ("sausages", 1000), ("fries", 1000),
  ("chips", 1000), ("potato chips", 1000), ("fish", 600), ("lemon", 115), ("sauce", nil),
  ("porridge", 380), ("milk", 270), ("ham sandwich", 1000), ("ham and cheese", nil),
  ("strawberry jam", 1100), ("curry", nil), ("rice", 650), ("apple", 230), ("orange juice", 150),
  ("cake", nil), ("chocolate cake", 1500), ("ice cream", 850), ("coffee", 8), ("latte", 200),
  ("beef stew", 600), ("pasta", 600), ("steak", 650), ("broccoli", 130), ("carrot", 150),
  ("carrots", 150), ("chicken leg", 950), ("garlic clove", 520), ("burger", 750),
  ("chicken salad", 300), ("lettuce", 60), ("dressing", 1500), ("banana", 370), ("meat pie", 950),
  ("pie", nil), ("salmon nigiri", 690), ("chicken breast", 650), ("roasted potatoes", 600),
  ("grilled prawns", 420), ("steamed peas", 280), ("baked fish", 600), ("sliced tomato", 75),
  ("cooked rice", 650), ("chopped cooked carrots", 150), ("barbecued sausages", 1000),
  ("diced boiled potato", 280), ("hot chips", 1000), ("crisps", 2150), ("packet of chips", 2150),
  ("spinach", 70), ("meat", nil), ("beef", 700), ("beans", nil), ("shrimp", 420), ("crab", 370),
  ("tuna", 700), ("eel", nil), ("squid", 400), ("salmon", 1050), ("white fish", 600),
  ("shellfish", nil), ("jam", 1100), ("cream", 1400), ("strawberry", 130), ("berries", 180),
  ("fried egg", 650), ("grilled cheese", 1350), ("steamed bun", 1100), ("grilled calamari", 400),
  ("baked potato wedges", 750), ("roasted pumpkin", 380), ("roast pumpkin", 380),
  ("roasted lamb", 700), ("roasted pork", 750), ("roasted chicken", 800),
  ("barbecued chicken", 800), ("barbecue chicken", 800), ("roast tomato", 75),
  ("roasted tomato", 75), ("roasted beetroot", 180), ("fried carrot", nil), ("crumbed prawns", nil),
  ("dried sliced tomato", nil), ("raw sliced potato", nil), ("mashed pumpkin", nil),
]

struct HeardNameTests {
  @Test(arguments: heard)
  func isASensibleFoodOrNone(name: String, about: Int?) {
    let found = FoodMatcher(search: FoodSearch(foods: table)).match(name)
    #expect(isNear(found, about), "\(found?.name ?? "none")")
  }
}
