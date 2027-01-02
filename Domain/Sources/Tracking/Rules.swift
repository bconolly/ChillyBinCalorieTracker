import Foundation

/// Every tunable number of the tracking rules. None of them is medical advice.
public enum Rules {
  /// Only adults set goals. The upper ends here and below are outer limits that no real adult is
  /// likely to pass, so that they catch a slip without turning anyone away.
  public static let ages = 18...120
  /// In centimetres. Low enough for adults of very short stature.
  public static let heights = 90.0...250.0
  /// In kilograms.
  public static let weights = 25.0...350.0

  /// Where the height and weight wheels rest before anything is chosen, so that a usual figure
  /// is a short spin away. They are not chosen for the person and are never saved unless picked.
  public static let heightWheelStart = 170
  public static let weightWheelStart = 70

  /// No target is suggested or saved below this, however it was reached.
  public static let lowestTarget = Energy(calories: 1200)!
  /// Only to catch a slipped finger, so it is the same outer limit as for a meal. It is above
  /// anything that can be suggested.
  public static let highestTarget = Energy.mostPerMeal
  /// What a saved target must be within, on a goal or on a day.
  static let targets = lowestTarget...highestTarget
  /// In kg per square metre. No goal weight below this is saved.
  static let lowestBMIForAGoal = 18.5

  /// Per 100 g, that of pure fat, so that no food can have more.
  public static let mostEnergyPer100g = Energy(kilojoules: 3700)!
  /// Only stops damaged data, and keeps the arithmetic of a serve far from overflowing.
  static let heaviestServeTenths = 100_000
  /// What a serve of a food or of a label can weigh, in tenths.
  static let serveTenths = 1...heaviestServeTenths

  /// How far a label's energy per serve may be from what its per 100 g figure and serving size
  /// give, and its Cal figure from its kJ one, before the number has to be checked.
  static let serveAgreementPercent = 10
  static let unitAgreementPercent = 5
  /// How much text of a picture is read, in pieces and in Unicode scalars a piece. A panel is
  /// well inside both.
  static let mostLabelPieces = 400
  static let longestLabelPiece = 200
  /// Words, numbers and marks in one row of a label. Some of the reading takes longer than a row
  /// is long, many times over, and no panel's rows come near this.
  static let mostRowTokens = 150
  /// The steepest tilt looked for, as climb over run in shares of the picture's height and width:
  /// 6 degrees in a picture half as wide again as it is high.
  static let mostTilt = 0.16
  static let tiltStep = 0.002
  /// A slighter slope than this is how far out the boxes of a level label are.
  static let leastTilt = 0.01
  /// How many more pairs of pieces a slope must line up than no slope does.
  static let leastTiltGain = 1.0
  /// Pairs of pieces closer across than this say too little of the slope, and a piece wider than
  /// this has too high a box when tilted.
  static let leastTiltRun = 0.1
  static let widestTiltPiece = 0.4
  /// How far above or below the energy, as a share of the picture's height, the tilt is judged.
  static let tiltReach = 0.2
  /// How far past the panel's columns, as a share of the picture's width, print is still its own.
  static let besidePanel = 0.05
  /// How much of the narrower of two neighbours may overlap before one is above the other.
  static let neighbourOverlap = 0.1

  /// How long reading the text of a picture may take.
  public static let labelReadingLimit = Duration.seconds(5)

  /// How long the phone's own model may take over a picture, of a meal or of a label.
  public static let photoRecognitionLimit = Duration.seconds(10)
  /// The longest side of a photo as the model is given it: enough to tell foods apart, and small
  /// enough to leave the time limit to the model, which scales pictures itself.
  public static let longestModelPictureSide = 1024
  /// Room for a full answer of foods, and no more.
  public static let mostAnswerTokens = 800
  /// The same for the few words of a choice between foods.
  public static let mostChoiceAnswerTokens = 400
  /// The same for the few figures copied from a label.
  public static let mostLabelAnswerTokens = 500
  /// In Unicode scalars. Far more than a figure, a size or a heading takes.
  static let longestLabelAnswer = 80
  /// What is kept round a label's words when its picture is cut to them, as a share of the
  /// picture's width and height.
  static let labelCropMargin = 0.05
  /// The same for the part of a picture that the model is given: the pieces with a panel's words
  /// that it takes to say where the panel is, and what is kept round them.
  static let leastPanelPieces = 3
  static let panelCropMarginAcross = 0.04
  static let panelCropMarginDown = 0.03
  /// How many different things a panel says, beside naming the energy, that it takes to tell one
  /// from other print with energy in it, as a menu's.
  static let leastPanelSigns = 2
  /// How long the camera may take to capture a shot.
  public static let photoTakingLimit = Duration.seconds(10)
  /// How much longer it may then take to finish the file, so that a photo already taken is not
  /// thrown away.
  public static let photoFileLimit = Duration.seconds(20)
  /// The longest side a picture is decoded at, in pixels, so that no file can use up the memory.
  /// A 12 megapixel photo is kept whole.
  public static let longestPictureSide = 4096
  /// The longest side of the smaller copy read for where a nutrition panel is.
  public static let quickPictureSide = 1024
  /// The smallest print looked for, as a share of the picture's height, so that a panel is read
  /// in a photo of a whole packet.
  public static let smallestLabelText: Float = 0.01

  /// How many of one serve can be saved at once.
  public static let serveCounts = 1...99
  /// Servings of a label, counted in halves: from half a serve to as many as can be saved.
  static let servingHalves = 1...serveCounts.upperBound * 2
  /// What can be weighed in as one portion of a food.
  public static let grams = 1...10_000
  /// In Unicode scalars. More than any name can have, so that searching stays quick whatever is
  /// pasted in.
  static let longestSearch = Meal.mostNameScalars

  /// How many foods one meal can be made of.
  public static let foodsInAMeal = 1...30
  public static let mostSavedMeals = 100
  /// Short enough to show in a row.
  public static let longestSavedMealName = 60
  /// How many saved meals are offered when a meal is to be logged.
  static let savedMealsOnPanel = 3
  /// Room for a count, the longest serve name of the food table and its weight.
  public static let longestAmount = 200

  /// A food recogniser's answer is untrusted, so it is cut to these: how many foods, how long a
  /// name, and how many pieces or serves there can be of one food.
  public static let mostFoodsSeen = 8
  static let longestSeenName = 40
  public static let seenCounts = 1...20
  /// How much of an answer is read before it is cut to those, so that the work does not grow with
  /// the answer: its first entries, and the start of each name.
  static let mostAnswerEntries = 4 * mostFoodsSeen
  static let mostAnswerNameScalars = 1_000

  /// What minus and plus change a weighed portion of a photo by: the small step below the weight
  /// named here, and the large one from it, as a plate of 400 g would take 20 small steps to halve.
  /// Each lands on a multiple of its step.
  static let photoGramStep = 10
  static let photoLargeGramStep = 50
  static let photoLargeGramsFrom = 100
  /// The model counts pieces even of what is served by the plate, bowl or handful: 15 fries are
  /// not 15 serves of chips. So a count above this of such a serve is taken as one. Up to it, the
  /// count may well be of plates or glasses.
  static let mostServesOfMany = 3
  /// More serves than this of one food are offered as a weight, as nobody counts so many.
  static let mostFirstServes = 10

  /// A photo's foods that are named only by their kind are asked about again: this many of them,
  /// all within this time, and this many choices kept for each.
  static let mostFoodsAskedAgain = 2
  public static let foodChoiceLimit = Duration.seconds(10)
  static let mostFoodChoices = 3

  /// How far apart in energy the foods a name could mean may be for one of them to be taken.
  static let mostMatchSpreadPercent = 25

  /// The hours of the day, from 0 to 23, at which each meal is filled in. Any other hour is a
  /// snack.
  static let breakfastHours = 4..<11
  static let lunchHours = 11..<15
  static let dinnerHours = 17..<21

  /// With the lock on, being away for longer than this, in seconds, locks the app.
  static let longestAwayUnlocked: TimeInterval = 60

  /// History lists each of this many days before today, even with nothing logged, and averages
  /// those of them that have a meal.
  static let recentDays = 7
  /// How many days History lists at first, and how many more each "Show more" adds.
  public static let historyDaysShownAtOnce = 31

  /// How many meals Today lists before "Show more".
  public static let mealsFirstShown = 4
  /// How many meals "Search foods" offers to log again.
  public static let recentMealsShown = 5
  /// How many foods a search lists at first, and how many more each "Show more" adds.
  public static let foodsShownAtOnce = 20

  static let pointsForFirstMealOfDay = 2
  static let pointsForDayNearTarget = 1
  /// A day that is over is near its target when its total is within this much of it, either side.
  static let nearTargetPercent = 10
  static let pointsPerGardenItem = 6
  static let gardenItemsPerMilestone = 3
  /// How many garden items the picture has places for. Any beyond are counted.
  public static let gardenPlaces = 12
  /// The size of Sprig's picture at the start of a stage, against 1 at its end. Close enough to 1
  /// that the next stage's drawing is never smaller: each is drawn at least 7.5% larger.
  public static let leastDrawingScale = 0.94

  /// The growth points at which Sprig reaches a stage.
  static func points(toReach stage: Growth.Stage) -> Int {
    switch stage {
    case .seed: 0
    case .sprout: 4
    case .leafy: 18
    case .flower: 38
    case .garden: 64
    }
  }

  /// No count of growth points above this is read back, and none is added past it. Years of daily
  /// growth come nowhere near, so only damaged data does.
  static let mostGrowthPoints = 1_000_000

  static let caloriesOffToLose = 500.0
  static let caloriesExtraToGain = 300.0
  static let targetStepCalories = 50.0

  /// What minus and plus change a daily energy figure by, in the unit shown. Suggestions are
  /// rounded to the Cal one, so a step away from one and back lands on it again. The kJ one is a
  /// round figure of about the same size.
  public static func targetStep(in unit: EnergyUnit) -> Int {
    switch unit {
    case .calories: Int(targetStepCalories)
    case .kilojoules: 200
    }
  }

  /// NHMRC's activity levels in tenths, so 14 means 1.4. Whole numbers keep a figure that is
  /// exactly halfway from being worked out as just under it.
  static func activityTenths(for activity: ActivityLevel) -> Double {
    switch activity {
    case .mostlySitting: 14
    case .someWalkingAndStanding: 16
    case .mostlyOnFoot: 18
    case .heavyWorkOrVeryActive: 20
    }
  }
}

extension ClosedRange {
  /// `value`, or the end of the range it is past.
  func holding(_ value: Bound) -> Bound {
    Swift.min(Swift.max(value, lowerBound), upperBound)
  }
}
