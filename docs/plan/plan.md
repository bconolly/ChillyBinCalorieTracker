# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved.

## Intent

A native iPhone app that turns food photos and labels into calories, with Sprig, a child-friendly character that grows as goals are met. Adults track. Family joins from their own iPhones, and only ever sees Sprig and celebrations. Full text: `intent.md`.

## UX and acceptance criteria

Rules, mockups and the owner's answers are in `ux.md`. Rules are cited below by their number there.

- AC-1: "About you" asks once each for age, height, gender, weight now and activity level, using standard iPhone pickers and rows. The age picker starts at 18.
- AC-2: Gender offers Male, Female and Prefer not to say. With Prefer not to say, the person types their own target and no suggestion is shown.
- AC-3: The goal screen asks only for a goal weight. Lose or gain is worked out from the two weights and shown, for example "8 kg to lose". A goal equal to the weight now cannot be saved.
- AC-4: The suggested target matches the published Mifflin-St Jeor formula multiplied by the NHMRC activity level, is labelled a suggestion and not medical advice, and can be changed. The saved figure is the one shown on Today.
- AC-5: No suggested, typed or stepped target below 1,200 Cal can be saved.
- AC-6: Before the first goal is saved, the app tells anyone pregnant, breastfeeding or with a health condition to see their doctor first.
- AC-7: A first-time user completes both goal screens in under two minutes.
- AC-8: Today shows Sprig as the largest element, calories logged against the target, the day's meals and one primary button, "Log a meal". A long meal list is capped with "Show more".
- AC-9: With no meals logged, Today shows 0 and says what will appear after logging.
- AC-10: "Take a photo" opens the camera set to Food and "Scan a label" opens it set to Label. It can be switched there, and it offers "Type it in".
- AC-11: A recognised food photo is saved in four taps from Today, and logging a meal takes under 30 seconds.
- AC-12: Photo results list each item with its portion and calories, and mark the total as an estimate with "About".
- AC-13: Changing a portion updates that item and the total. Items can be added.
- AC-14: Nothing from a photo is stored as a meal until "Save meal" is tapped.
- AC-15: While a photo is analysed, the layout matches the result screen and "Save meal" is disabled.
- AC-16: If food is not recognised or analysis is unavailable, the screen offers "Type it in" and "Retake photo".
- AC-17: Label results show energy in kJ and Cal (Cal = kJ / 4.184, rounded) as read from the label. Servings and the read number can be corrected, and the total recalculates.
- AC-18: Photos are analysed only on the phone or on Apple's Private Cloud Compute. No other service receives them.
- AC-19: Cal is the default unit, and a setting switches the app to kJ.
- AC-20: Growth follows rule 9, and Sprig grows steadily from daily habits.
- AC-21: Reaching a milestone shows the tracker a celebration with Sprig's new stage and what is new. Milestones follow rule 5.
- AC-22: Nothing Sprig has is ever removed, and no state shows sadness, illness or shrinking, whatever is logged or missed.
- AC-23: Reaching the goal weight shows a final celebration and asks for a new goal. Daily growth continues without one.
- AC-24: A child sees only Sprig, play actions and celebrations. No calories, food, weight, goals or wording that implies them appears.
- AC-25: No family member's device receives calorie, food, weight or goal data, checked by a test on the shared data.
- AC-26: Play actions match what Sprig has at its stage.
- AC-27: An adult family member sees Sprig and celebrations. In version one no calories, meals, photos, weight or goals are shared with them.
- AC-28: An adult can send a cheer, after which the button reads "Cheer sent". The tracker sees who cheered.
- AC-29: The tracker can invite a person, mark them Child or Adult, and remove them. Removing them stops further access.
- AC-30: Each adult can have their own goal and Sprig, and each person's data is separate.
- AC-31: The app works with no network connection, apart from photo analysis that needs Apple's servers and family updates.
- AC-32: Data is kept on the phone and is included in the iPhone's own backup, so restoring a backup to a new iPhone brings it back. The app itself stores no health information in iCloud: only Sprig, celebrations, cheers and family membership go there.
- AC-33: Text contrast is at least 4.5:1, body text is at least 15pt and every touch target is at least 44pt.
- AC-34: The app uses one iPhone portrait layout with standard controls, and a tab bar with an icon and word for Today, Family and Goal.
- AC-35: Text is in Australian English and dates are dd/mm/yyyy.
- AC-37: On the Goal tab, a person can record their weight now with a standard picker. It shows the last weight and its date, and drives milestones.
- AC-38: Tapping a meal on Today lets the person change or delete it. Sprig loses nothing.
- AC-39: Every photo, label and CloudKit call ends within its time limit and leaves a usable screen.
- AC-40: Only calls that are safe to repeat are retried, at most three tries with jitter. PCC is not called again on a day its limit was reported.
- AC-41: A goal weight below the healthy range for the person's height cannot be saved, and the app suggests seeing a doctor.
- AC-42: What the family sees never says whether growth came from logging, a target or weight, and carries no date.
- AC-43: Settings has a "Require Face ID" switch, off by default. When it is on, opening the app, or returning after more than one minute away, needs Face ID or the iPhone passcode before any health data shows. The app switcher never shows health data while it is on. The switch cannot be turned on if the iPhone has no passcode.
- AC-44: "Log a meal" slides a short panel up over Today with one option a row: "Search foods" and "Type it in". Once they exist, "Scan a label" and "Take a photo" are listed above them.
- AC-45: Food search works with no network connection and updates as the person types, ignoring letter case and accents.
- AC-46: Each match shows the food's name, its usual serve and that serve's energy. A long list is capped with "Show more".
- AC-47: A chosen food offers its serve sizes with a number of serves, or a weight in grams. The energy updates with every change.
- AC-48: "Save meal" stores the food's name and exactly the energy shown. Nothing is stored before it is tapped.
- AC-49: A search always offers "Type it in". With no match, the screen says so and the typed text is filled in as the name.
- AC-50: The app credits the food data's source with the wording its licence requires.
- AC-51: Until something is typed, "Search foods" lists the five most recent different meals, newest first. Tapping one opens it filled in, and nothing is stored before "Save meal" is tapped.
- AC-52: Today and the Goal tab have a gear button, "Settings", at the top right whatever the tab shows. It opens a Settings page with the "Show energy in kJ" and "Require Face ID" switches, and "Done" returns to the same tab. The switches are nowhere else.
- AC-53: Logging a food by search, by typing or from a recent meal offers "Save meal" and, below it, "Add another food". A meal of one food takes no more taps than before.
- AC-54: "Add another food" opens "Your meal": each food with its amount and energy and a remove button, the ways to add another, the meal type, and a total equal to the sum of the foods. A food added from there has "Add to meal". Nothing is stored before "Save meal", and cancelling with foods listed asks first.
- AC-55: Every meal is Breakfast, Lunch, Dinner or Snack, filled in from the time: Breakfast from 4 am, Lunch from 11 am to 3 pm, Dinner from 5 pm to 9 pm, and Snack at any other time or when that meal is already logged that day. The person can change it, and a type they chose is never replaced.
- AC-56: Today shows each meal's type with its foods below. Tapping a meal opens it, to change its type, add, change or remove foods, or delete it. A meal saved before this keeps its name and energy and shows as one food.
- AC-57: A label result asks for a name for the food. Left blank, it is saved as "Packaged food". It offers "Add another food" as in AC-53.
- AC-58: "Check your meal" fills in the meal type as in AC-55. Tapping a food's name opens it, to change its serve or grams, choose a different food or remove it. A photo taken from "Your meal" adds its foods to that meal.
- AC-59: A food in a photo that is not in the food list shows "Not in the food list" and "Choose a food". Its energy is not counted, and "Save meal" stays off until a food is chosen or it is removed.
- AC-60: On a day Apple's photo limit is reached, the Food camera says so in a line of text, not an alert, and photos can still be taken.
- AC-61: A label is still read when the photo is tilted by up to 5 degrees, when other print sits beside the panel, when its column headings touch, or when dirt hides the "100" heading. In the last case the energy per serve is offered but must be checked before saving. The regression test `readsTheCanLabel` passes, it fails for the reported bug before the fix, and the full suite passes.
- AC-62: A food in a photo that is only called "pie", with or without words of amount, is given no food by its name alone. Unless the second question of AC-69 gives one, it shows as in AC-59 with "Choose a food". "Meat pie" and "apple pie" are still matched. The regression test `aPlainPieIsNoOneFood` passes, it fails for the reported bug before the fix, and the full suite passes.
- AC-63: The name typed for a food on "Check the label" keeps every letter, however fast it is typed. The regression test `testANameTypedOnceKeepsEveryLetter` passes without typing anything twice, it fails for the reported bug before the fix, and the full suite passes.
- AC-64: When the phone's own label reader is sure of a figure, it is shown as before and Apple's AI is not asked.
- AC-65: When that reader finds no figure or is not sure, Apple's on-device AI reads the nutrition panel, with no network. A figure from it always shows "Check this number" and cannot be saved until it is confirmed or corrected. A percentage, a figure with no unit, or one out of range is never offered.
- AC-66: If Apple's AI is unavailable, declines, finds nothing or passes its 10 second limit, what the phone's own reader found stands, or the screen says why there is no figure, with "Retake photo" and "Type it in".
- AC-67: A photo taken under Food that shows a nutrition panel opens "Check the label", the same as one taken under Label. Any other photo taken under Food is read for foods as before, also when its text cannot be read.
- AC-68: A well-known dish made of several foods, such as a Caesar salad, is listed once by its name and not as its parts. Any other food beside it stays listed.
- AC-69: When Apple's AI gives a food only a vague name, such as "pie", "cake" or "pasta", it is asked again and can only answer from the app's list of that kind of food. Its first choice is shown as the food, with "Or is it" and up to two other choices below. One tap on a choice changes the food and the total.
- AC-70: If the second question is unavailable, declined or fails, or its 10 seconds for the photo are up, the first answer stands, so a plain "pie" still shows "Choose a food". It is asked for at most two foods of a photo, with no network.
- AC-71: Each choice is a button at least 44 points high, says to VoiceOver which food it would replace, and stays readable at the largest text size. The choices go once another food is chosen by hand.
- AC-72: A calendar button beside the gear on Today opens History: each earlier day with a meal, and each of the seven days before today even with none, newest first and grouped by month, with its weekday, date, number of meals and total. A long list is capped with "Show more".
- AC-73: History starts with the average of the logged days among the seven days before today, how many of them were logged, and the daily target now in force when there is one. With none logged it says so and shows no average.
- AC-74: Opening a day shows its weekday and date, its total against the target now in force, and its meals. Tapping a meal opens it, to change or delete it as on Today.
- AC-75: A day in History offers "Add a missed meal", with the same ways to log as today. The meal is saved on that day and counts in its total. It gives Sprig no growth, also when it brings that day near its target.
- AC-76: Any saved meal can be kept with "Save to my meals", under a name that is filled in from its foods and can be changed. Saving it does not log anything.
- AC-77: Any saved meal offers "Log it again today", which adds the same foods to today in one tap as a new meal, with the type filled in as in AC-55.
- AC-78: "Log a meal" starts with up to three saved meals, the latest used first, each with its name, foods, energy and a + button. One tap on + adds that meal and closes the panel. "See all" lists the rest. With none saved, the panel is as before.
- AC-79: A saved meal can be renamed or removed from my meals. Meals already logged from it do not change.
- AC-80: Saved meals are kept only on the phone, beside the meals and under the same protection. A store from the version before opens with nothing lost, and a saved meal that cannot be read hides no other.
- AC-81: After "Take photo", the camera says "Hold still" until the shot is captured. Then, while the iPhone finishes the picture, the screen says "Checking photo" (Food) or "Reading the label" (Label), with "This can take a moment." If no picture comes, the camera is back with "That didn't work. Try again." The phone's model gets ready while the camera is open. The regression test `theScreenMovesOnOnceTheShotIsCaptured` passes, it fails for the reported wait before the fix, and the full suite passes.

## Architecture

- One Swift app for iPhone 16 or newer on iOS 27, with no server of ours and no third-party packages.
- All rules sit in a plain Swift package tested without a simulator.
- Health data is in one store on the phone. The code that talks to iCloud is a separate package that cannot see health types.
- Photos go to the on-device model first, then Apple's Private Cloud Compute, then typing it in. A food table on the phone supplies the calories, and the searchable food list.
- Labels are read on the phone: its own reader first, then Apple's on-device AI when that is not sure.

Full text: `architecture.md`. Sources: `research.md`.

## Security

No accounts of our own. Family sharing uses each person's Apple Account, and CloudKit enforces the Child and Adult roles. An optional Face ID lock protects health data on an unlocked phone. The threat table is in `security.md`. Its open rows are planned protections that stay open until their tests pass, plus one question for Apple about backups.

## Cost

| Item | Cost | Source |
|---|---|---|
| Apple Developer Program | 99 USD a year | `research.md`, Cost |
| CloudKit | No charge expected: up to 1 PB per app with membership | `research.md`, Cost |
| PCC | No API cost for eligible developers | `research.md`, Photo analysis |
| CI | Free while the repository is public. If private, macOS is 0.062 USD a minute beyond any allowance. | `research.md`, Cost |
| Food table | unknown until the licence is checked in T7.1 | |
| Dietitian check before public release | unknown | |

## CI and deployment

- CI runs on GitHub: domain tests, script tests, lint and security checks on Linux. The app build and tests on macOS start only by hand, by the owner's choice on 30/12/2026.
- By the owner's choice on 30/12/2026, app tests run on the owner's Mac at the end of each slice, and that run is the check for app code.
- The owner installs test versions from Xcode on their Mac. Family members get them through TestFlight in S6.
- Test: `swift test --package-path Domain`. App tests: `bash scripts/app-test.sh`. Lint: `swift format lint --strict --recursive Domain App FamilyCloud`.

## Slices and tasks

- S1 Walking skeleton. Try it: type in a meal and see it on Today with Sprig.
- S2 Goals. Try it: set a goal in under two minutes and see calories against your target.
- S7 Food list, built before S3. Try it: search for toast, pick two slices and save it, with no network.
- S3 Sprig grows. Try it: log for two days and watch Sprig sprout. Record a weight and celebrate a milestone.
- S8 Settings page, built before S4. Try it: tap the gear on Today, turn on kJ and see Today change.
- S9 Meals with several foods, built after T4.1 and T4.3 and before the rest of S4. Try it: before 11 am, log toast and a banana as one meal and see "Breakfast" on Today.
- S4 Labels. Try it: photograph a food label and save the meal, with no network.
- S5 Food photos. Try it: photograph dinner, fix a portion and save it.
- S10 Apple's AI for labels, built before the rest of S5. Try it: photograph a can under Food or Label and check the figure it offers.
- S11 Naming foods in two steps, built before the rest of S5. Try it: photograph a slice of cake and tap another of its choices.
- S12 History and saved meals, built before the rest of S5. Try it: open yesterday, add a missed snack, save a breakfast to my meals and add it today in one tap.
- S6 Family. Try it: invite your family, let the kids play with Sprig and get a cheer.

S1 is approved by the owner before S2 starts. Notes on stop conditions and spikes are under each slice in `architecture.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T1.1 | Spike: CI runner check | S1 | AC-34 | `.github/workflows/runner-check.yml`, `docs/plan/research.md` | 60 | n/a: no logic, only checks for Xcode 27, an iPhone simulator and swift format |
| T1.2 | Project and CI | S1 | AC-34 | `.github/workflows/ci.yml`, `Domain/Package.swift`, `App/ChillyBin.xcodeproj/project.pbxproj`, `App/ChillyBin/ChillyBinApp.swift`, `scripts/app-test.sh`, `scripts/check-no-remote-packages.sh`, `.gitignore` | 390 | n/a: configuration only |
| T1.3 | Energy, meals and dates | S1 | AC-9, AC-35 | `Domain/Sources/Tracking/Energy.swift`, `Domain/Sources/Tracking/Meal.swift`, `Domain/Sources/Tracking/LocalDay.swift`, `Domain/Sources/TestSupport/SeededGenerator.swift`, `Domain/Tests/TrackingTests/EnergyTests.swift` | 300 | Whole Cal to kJ and back is unchanged; a day's total equals the sum of its meals in any order; parsing typed numbers never crashes on any text |
| T1.4 | Phone store | S1 | AC-31, AC-32 | `Domain/Sources/Tracking/TrackerStore.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/SwiftDataStoreTests.swift` | 320 | What is saved is what is read back after reopening; a failed commit changes nothing; CloudKit sync is off; the store is not excluded from backup |
| T1.5 | Today and typed meal | S1 | AC-9, AC-31, AC-33, AC-35 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Theme.swift`, `App/Tests/UI/TypedMealFlowTests.swift`, `App/Tests/ThemeTests.swift` | 380 | Every text and background colour pair is at least 4.5:1. The flow test writes the proof screenshot. |
| T2.1 | Real iPhone checks | S2 | AC-32, AC-43 | `docs/plan/research.md` | 60 | n/a: checks by hand on the owner's phone |
| T2.2 | Check the health numbers | S2 | AC-4, AC-5, AC-41 | `docs/plan/research.md` | 40 | n/a: sources only, for every figure marked to verify against T2.2 |
| T2.3 | Target calculator | S2 | AC-4, AC-5 | `Domain/Sources/Tracking/Rules.swift`, `Domain/Sources/Tracking/TargetCalculator.swift`, `Domain/Tests/TrackingTests/TargetCalculatorTests.swift` | 260 | Never below 1,200 for any valid person; more activity never lowers it; a lose target is never above a gain target for the same person |
| T2.4 | Goal rules | S2 | AC-2, AC-3, AC-5, AC-41 | `Domain/Sources/Tracking/Goal.swift`, `Domain/Tests/TrackingTests/GoalTests.swift` | 280 | Only listed moves are possible; equal weights, age under 18 and any target below 1,200 are always refused |
| T2.5 | About you screen | S2 | AC-1, AC-2, AC-7, AC-33 | `App/ChillyBin/Screens/AboutYouScreen.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/UI/AboutYouTests.swift` | 340 | n/a: screen only, rules tested in T2.4 |
| T2.6 | Goal screen | S2 | AC-3, AC-4, AC-5, AC-6, AC-7, AC-33 | `App/ChillyBin/Screens/GoalScreen.swift`, `App/Tests/UI/GoalFlowTests.swift` | 340 | n/a: screen only. The flow test writes a screenshot. |
| T2.7 | Today against target, and kJ | S2 | AC-8, AC-19, AC-34 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `Domain/Sources/Tracking/Energy.swift`, `App/Tests/UI/TodayTests.swift` | 300 | Changing unit never changes stored energy |
| T2.8 | Change or delete a meal | S2 | AC-38 | `Domain/Sources/Tracking/EditMeal.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `Domain/Tests/TrackingTests/EditMealTests.swift` | 260 | Only the chosen meal changes; deleting asks first; the total always equals what is left |
| T2.9 | Face ID lock | S2 | AC-33, AC-43 | `Domain/Sources/Tracking/AppLock.swift`, `App/ChillyBin/Adapters/FaceIDUnlock.swift`, `App/ChillyBin/Screens/LockScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `Domain/Tests/TrackingTests/AppLockTests.swift` | 300 | Only a successful check moves Locked to Unlocked; with the switch on, any time away over one minute, or a clock moved backwards, locks |
| T7.1 | Food data | S7 | AC-12, AC-46, AC-50 | `docs/plan/research.md`, `scripts/build-food-table.py`, `Domain/Sources/Tracking/FoodTable.swift`, `Domain/Sources/Tracking/Resources/foods.json`, `Domain/Package.swift`, `Domain/Tests/TrackingTests/FoodTableTests.swift` | 390 | Every row has a unique name, energy between 0 and 3,700 kJ per 100 g, and at least one serve above 0 g |
| T7.2 | Food search and serves | S7 | AC-45, AC-47, AC-48 | `Domain/Sources/Tracking/FoodSearch.swift`, `Domain/Sources/Tracking/Serve.swift`, `Domain/Tests/TrackingTests/FoodSearchTests.swift` | 300 | A food is always found by its own full name; adding letters never adds matches; more serves or grams never means less energy; no typed text crashes it |
| T7.3 | Find a food screens | S7 | AC-33, AC-44, AC-45, AC-46, AC-47, AC-48, AC-49, AC-50 | `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/FoodServeScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/Tests/UI/FindFoodFlowTests.swift` | 390 | n/a: screens only, rules tested in T7.2. The flow test writes a screenshot. |
| T3.1 | Growth rules | S3 | AC-20, AC-22, AC-23, AC-26 | `Domain/Sources/Tracking/Growth.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/GrowthTests.swift` | 300 | Points, stage and items never go down for any run of events; a milestone always moves up a stage or adds three items; every play action uses something Sprig has |
| T3.2 | Day points | S3 | AC-20, AC-22, AC-23 | `Domain/Sources/Tracking/DayLedger.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Tests/TrackingTests/DayLedgerTests.swift`, `App/Tests/SwiftDataStoreTests.swift` | 340 | A date earns each award at most once, in any order and with any clock change; an over-target day still earns 2; a store from S2 opens with every meal |
| T3.3 | Sprig drawings | S3 | AC-8, AC-22, AC-26 | `App/ChillyBin/Assets.xcassets/Sprig`, `App/ChillyBin/Screens/SprigView.swift`, `App/Tests/SprigViewTests.swift` | 380 | Every stage and any number of garden items has a drawing |
| T3.4 | Weigh-ins and milestones | S3 | AC-21, AC-23, AC-37 | `Domain/Sources/Tracking/WeighIn.swift`, `Domain/Sources/Tracking/Goal.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Tests/TrackingTests/WeighInTests.swift` | 320 | Each quarter counts once per goal whatever the weight does; losing and gaining mirror each other; weigh-in and growth save together or not at all |
| T3.5 | Record weight | S3 | AC-33, AC-37 | `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/Screens/WeighInSheet.swift`, `App/Tests/UI/WeighInTests.swift` | 240 | n/a: screen only, rules tested in T3.4 |
| T3.6 | Celebrations | S3 | AC-21, AC-22, AC-23, AC-33 | `App/ChillyBin/Screens/CelebrationScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/CelebrationTests.swift` | 300 | n/a: screen only. The flow test writes a screenshot. |
| T3.7 | Log a meal options | S3 | AC-33, AC-44, AC-51 | `Domain/Sources/Tracking/RecentMeals.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `Domain/Tests/TrackingTests/RecentMealsTests.swift`, `App/Tests/UI/FindFoodFlowTests.swift` | 340 | Never more than five, no two alike, newest first, and each is a meal that was logged. The flow test writes a screenshot. |
| T8.1 | Settings page | S8 | AC-19, AC-33, AC-43, AC-52 | `App/ChillyBin/Screens/SettingsScreen.swift`, `App/ChillyBin/Screens/SettingsCard.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/SettingsTests.swift` | 280 | n/a: screen only, the switches keep their rules. The flow test writes a screenshot. |
| T9.1 | Meal types and foods | S9 | AC-54, AC-55 | `Domain/Sources/Tracking/MealType.swift`, `Domain/Sources/Tracking/MealFood.swift`, `Domain/Sources/Tracking/Meal.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/MealTypeTests.swift` | 360 | A meal's energy always equals the sum of its foods; every time of day gives exactly one type; a type already logged that day is never filled in again, except Snack |
| T9.2 | Building and changing a meal | S9 | AC-38, AC-51, AC-53, AC-54, AC-55, AC-56 | `Domain/Sources/Tracking/MealBuilder.swift`, `Domain/Sources/Tracking/EditMeal.swift`, `Domain/Sources/Tracking/RecentMeals.swift`, `Domain/Tests/TrackingTests/MealBuilderTests.swift` | 380 | After any run of adding, changing and removing foods the total equals what is left; a chosen type is never replaced; saving twice saves one meal |
| T9.3 | Store meals with foods | S9 | AC-32, AC-56 | `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Sources/Tracking/TrackerStore.swift`, `Domain/Sources/TestSupport/TrackerStoreContract.swift`, `App/Tests/SwiftDataStoreTests.swift` | 380 | What is saved is what is read back; a store from S8 opens with every meal, name and energy unchanged |
| T9.4 | Your meal screen | S9 | AC-33, AC-53, AC-54, AC-55 | `App/ChillyBin/Screens/YourMealScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/FoodServeScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/Tests/UI/YourMealTests.swift` | 390 | n/a: screens only, rules tested in T9.2. The flow test writes a screenshot. |
| T9.5 | Today and changing a meal | S9 | AC-33, AC-38, AC-56 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/Tests/UI/TodayTests.swift` | 320 | n/a: screens only, rules tested in T9.2. The flow test writes a screenshot. |
| T4.1 | Label parser and checks | S4 | AC-17 | `Domain/Sources/Tracking/LabelParser.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/LabelParserTests.swift` | 380 | Never crashes on any text; a generated label reads back to its own numbers; a number that fails a check is never offered as confirmed |
| T4.2 | Draft states | S4 | AC-14, AC-16 | `Domain/Sources/Tracking/MealDraft.swift`, `Domain/Tests/TrackingTests/MealDraftTests.swift` | 260 | Only Saved produces a meal; late answers to a discarded draft change nothing; only listed moves are possible |
| T4.3 | Label text reader | S4 | AC-17, AC-18, AC-39 | `App/ChillyBin/Adapters/VisionLabelReader.swift`, `Domain/Sources/FamilySharing/TimeLimit.swift`, `App/Tests/VisionLabelReaderTests.swift` | 220 | Every call ends by its time limit |
| T4.4 | Camera and capture screen | S4 | AC-10, AC-33, AC-44 | `App/ChillyBin/Adapters/CameraPhotoSource.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/Tests/UI/CaptureTests.swift` | 360 | n/a: camera and screen only. With camera access refused, Type it in still works. |
| T4.5 | Label result screen | S4 | AC-14, AC-16, AC-17, AC-33, AC-57 | `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/Tests/UI/LabelFlowTests.swift` | 340 | n/a: screen only. The flow test writes a screenshot. |
| T5.1 | Spike: photos on PCC | S5 | AC-18 | `Spikes/PhotoAccuracy`, `docs/plan/research.md` | 120 | n/a: throwaway. Does PCC accept images, and is it better on a few of the owner's meals? |
| T5.3 | Match foods and portions | S5 | AC-12, AC-13, AC-59 | `Domain/Sources/Tracking/FoodMatcher.swift`, `Domain/Sources/Tracking/PhotoMeal.swift`, `Domain/Tests/TrackingTests/FoodMatcherTests.swift`, `Domain/Tests/TrackingTests/PhotoMealTests.swift` | 380 | Total equals the sum of items after any edits; a bigger portion never has less energy; any model answer is cut to the limits without crashing; a food not in the list is never saved |
| T5.4 | On-device recogniser | S5 | AC-18, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/Tests/FoodRecogniserTests.swift` | 260 | Every call ends by its time limit |
| T5.5 | Camera switch and photo result | S5 | AC-10, AC-11, AC-12, AC-13, AC-14, AC-15, AC-16, AC-33, AC-44, AC-58 | `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 390 | n/a: screen only. The flow test checks four taps and writes a screenshot. |
| T5.7 | Fix one food of a photo | S5 | AC-13, AC-33, AC-58, AC-59 | `App/ChillyBin/Screens/PhotoFoodScreen.swift`, `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 300 | n/a: screen only. The flow test writes a screenshot. |
| T5.6 | PCC and daily limit | S5 | AC-16, AC-18, AC-39, AC-40, AC-60 | `App/ChillyBin/Adapters/PCCFoodRecogniser.swift`, `Domain/Sources/Tracking/RecogniserPolicy.swift`, `Domain/Tests/TrackingTests/RecogniserPolicyTests.swift` | 320 | PCC is never called before the on-device model, more than once per photo, or again on a day its limit was reported |
| T10.1 | Panel and AI answer checks | S10 | AC-65, AC-67 | `Domain/Sources/Tracking/LabelAnswer.swift`, `Domain/Sources/Tracking/LabelParser.swift`, `Domain/Sources/Tracking/LabelCrop.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/LabelAnswerTests.swift`, `Domain/Tests/TrackingTests/LabelCropTests.swift` | 380 | Any answer text never crashes and never gives a figure out of range or one that needs no checking; a percentage or a figure with no unit never gives one; a printed figure reads back to itself; the panel's crop is always inside the picture and round every panel word |
| T10.2 | Ask the AI when unsure | S10 | AC-64, AC-65, AC-66, AC-67 | `Domain/Sources/Tracking/LabelAsker.swift`, `Domain/Sources/Tracking/LabelKeeper.swift`, `Domain/Sources/Tracking/MealDraft.swift`, `Domain/Tests/TrackingTests/LabelKeeperTests.swift` | 360 | A sure reading never asks the AI; an AI figure is never given before it is confirmed or corrected; any failure of the AI leaves the phone's own reading; an answer for an earlier photo changes nothing |
| T10.3 | On-device label AI | S10 | AC-65, AC-66, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceLabelAsker.swift`, `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/LabelAskerTests.swift` | 340 | Every call ends by its time limit |
| T10.4 | Labels from either setting | S10 | AC-33, AC-64, AC-65, AC-66, AC-67 | `App/ChillyBin/Screens/CaptureScreen.swift`, `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/ChillyBin/ScriptedCamera.swift`, `App/Tests/UI/LabelFlowTests.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 340 | n/a: screens only, rules tested in T10.2. The flow test writes a screenshot. |
| T11.1 | Lists for vague names | S11 | AC-62, AC-69 | `Domain/Sources/Tracking/Resources/everyday-foods.txt`, `Domain/Sources/Tracking/Resources/food-kinds.txt`, `Domain/Sources/Tracking/FoodKinds.swift`, `Domain/Sources/Tracking/FoodMatcher.swift`, `Domain/Tests/TrackingTests/FoodKindsTests.swift`, `Domain/Tests/TrackingTests/EverydayFoodsTests.swift` | 360 | Every choice is a name in the everyday list; amounts and filler around a vague name never change its list; a name that says which food it is never gets a list |
| T11.2 | Name a dish whole | S11 | AC-68 | `Domain/Sources/Tracking/Resources/dishes.txt`, `Domain/Sources/Tracking/Dishes.swift`, `Domain/Sources/Tracking/FoodRecogniser.swift`, `Domain/Tests/TrackingTests/DishesTests.swift` | 280 | A food that is not one of the dish's parts is never dropped; a name that is not a listed dish changes nothing; the list is never longer than before |
| T11.3 | Ask again and keep the choices | S11 | AC-69, AC-70 | `Domain/Sources/Tracking/FoodChooser.swift`, `Domain/Sources/Tracking/PhotoKeeper.swift`, `Domain/Sources/Tracking/PhotoMeal.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/PhotoKeeperTests.swift`, `Domain/Tests/TrackingTests/PhotoMealTests.swift` | 390 | Only names on the list are ever used; any failure leaves the first answer; never more than two questions a photo; the total equals the sum of the foods after any choice; an answer for an earlier photo changes nothing |
| T11.4 | On-device wording and choice | S11 | AC-68, AC-69, AC-70, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/ChillyBin/Adapters/OnDeviceFoodChooser.swift`, `App/Tests/FoodRecogniserTests.swift`, `App/Tests/FoodChooserTests.swift` | 300 | Every call ends by its time limit |
| T11.5 | Show the other choices | S11 | AC-33, AC-69, AC-70, AC-71 | `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/ChillyBin/ScriptedCamera.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 300 | n/a: screen only, rules tested in T11.3. The flow test writes a screenshot. |
| T12.1 | Look back | S12 | AC-72, AC-73, AC-74 | `Domain/Sources/Tracking/History.swift`, `Domain/Sources/Tracking/LocalDay.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/HistoryTests.swift`, `Domain/Tests/TrackingTests/LocalDayTests.swift` | 340 | Every readable meal of an earlier day is counted in exactly one day; day totals add up to the meals; the average lies between the lowest and highest logged day; a day moved back and forward is the same day; weekdays repeat every seven days |
| T12.2 | Missed meals | S12 | AC-75, AC-77 | `Domain/Sources/Tracking/MealBuilder.swift`, `Domain/Sources/Tracking/MealType.swift`, `Domain/Sources/Tracking/TodayLog.swift`, `Domain/Tests/TrackingTests/MissedMealTests.swift`, `Domain/Tests/TrackingTests/MealBuilderTests.swift` | 300 | A meal added to an earlier day never changes growth or what that day has earned, in any order with other changes; it changes no other day |
| T12.3 | Saved meals | S12 | AC-76, AC-77, AC-78, AC-79, AC-80 | `Domain/Sources/Tracking/SavedMeal.swift`, `Domain/Sources/Tracking/TrackerStore.swift`, `Domain/Sources/Tracking/TodayLog.swift`, `Domain/Sources/TestSupport/InMemoryTrackerStore.swift`, `Domain/Tests/TrackingTests/SavedMealTests.swift` | 390 | A saved meal survives keeping and reading unchanged; changing or removing it never changes a logged meal; the latest used is always first; using one logs exactly its foods |
| T12.4 | Keep saved meals on the phone | S12 | AC-79, AC-80 | `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/SwiftDataStoreTests.swift` | 300 | n/a: the same changes as T12.3 against the real store. A store from S9 opens with everything in it |
| T12.5 | History and day screens | S12 | AC-33, AC-72, AC-73, AC-74 | `App/ChillyBin/Screens/HistoryScreen.swift`, `App/ChillyBin/Screens/DayScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/HistoryTests.swift` | 390 | n/a: screen only, rules tested in T12.1. The flow test writes a screenshot. |
| T12.6 | Add a missed meal | S12 | AC-33, AC-75, AC-77 | `App/ChillyBin/Screens/DayScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/MissedMealTests.swift` | 320 | n/a: screen only, rules tested in T12.2. The flow test writes a screenshot. |
| T12.7 | Save a meal and add it in a tap | S12 | AC-33, AC-76, AC-78, AC-79 | `App/ChillyBin/Screens/SavedMealScreens.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/SavedMealTests.swift` | 390 | n/a: screen only, rules tested in T12.3. The flow test writes a screenshot. |
| T6.1 | Spike: child accepts a share | S6 | AC-24, AC-29 | `Spikes/FamilyShare`, `docs/plan/research.md` | 250 | n/a: throwaway, on real phones. Can a child's Apple Account accept? Can a single-use link carry the role? Can a member raise their own permission? |
| T6.2 | What the family receives | S6 | AC-25, AC-27, AC-42 | `Domain/Sources/FamilySharing/FamilySnapshot.swift`, `Domain/Sources/Tracking/FamilySnapshot+Growth.swift`, `Domain/Tests/FamilySharingTests/FamilySnapshotTests.swift` | 240 | Encodes and decodes unchanged; only version, name and level are ever present; level never goes down as Sprig grows; any two trackers at the same level and name send identical data |
| T6.3 | Roles and members | S6 | AC-24, AC-29 | `Domain/Sources/FamilySharing/Role.swift`, `Domain/Sources/FamilySharing/Member.swift`, `Domain/Tests/FamilySharingTests/MemberTests.swift` | 260 | Any unknown permission gives Child; only listed moves are possible; Removed is reached only after confirmation |
| T6.4 | Publish and fetch | S6 | AC-25, AC-30, AC-31, AC-39, AC-40 | `FamilyCloud/Package.swift`, `FamilyCloud/Sources/FamilyCloud/CloudKitFamilyShare.swift`, `Domain/Sources/FamilySharing/RetryPolicy.swift`, `FamilyCloud/Tests/FamilyCloudTests/RecordMappingTests.swift`, `App/ChillyBin.xcodeproj/project.pbxproj` | 390 | Record keys are exactly the allowed list; never more than 3 tries; waits stay within the cap; every call ends by its time limit |
| T6.5 | Invite and remove | S6 | AC-29, AC-34, AC-39 | `FamilyCloud/Sources/FamilyCloud/CloudKitInvites.swift`, `App/ChillyBin/Screens/FamilyScreen.swift`, `App/ChillyBin/Screens/InviteSheet.swift`, `App/Tests/UI/InviteTests.swift` | 390 | A failed remove never shows as removed |
| T6.6 | Child view | S6 | AC-24, AC-26, AC-33, AC-42 | `App/ChillyBin/Screens/ChildScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/ChildViewTests.swift` | 340 | No text in the child view contains a word from the calorie, food, weight or goal list, at any level |
| T6.7 | Adult view and cheers | S6 | AC-27, AC-28, AC-30, AC-33, AC-42 | `App/ChillyBin/Screens/FamilyMemberScreen.swift`, `FamilyCloud/Sources/FamilyCloud/CloudKitCheers.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/Tests/UI/CheerTests.swift` | 390 | At most one cheer per adult per level; "Cheer sent" shows only after CloudKit confirms |
| FIX-1 | Read a tilted or dirty label | BUG-1 | AC-61 | `Domain/Sources/Tracking/LabelText.swift`, `Domain/Sources/Tracking/LabelPanel.swift`, `Domain/Sources/Tracking/LabelParser.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/LabelCanTests.swift`, `Domain/Tests/TrackingTests/LabelParserPropertyTests.swift` | 380 | Tilting a level label by up to 5 degrees never changes its reading; print beside the panel never changes it; a reading with a heading that was not understood always needs checking |
| FIX-2 | Ask which pie | BUG-2 | AC-62 | `Domain/Sources/Tracking/Resources/everyday-foods.txt`, `Domain/Tests/TrackingTests/FoodMatcherTests.swift`, `Domain/Tests/TrackingTests/EverydayFoodsTests.swift` | 40 | No amount or filler around "pie" ever gives it a food |
| FIX-3 | Keep every letter of a typed name | BUG-3 | AC-63 | `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/Tests/UI/LabelFlowTests.swift`, `App/Tests/UI/MealSteps.swift` | 60 | n/a: where a text box reads its text from, no new logic |
| FIX-4 | Say what is happening once a photo is taken | BUG-4 | AC-81 | `Domain/Sources/Tracking/PhotoSource.swift`, `Domain/Sources/Tracking/CaptureKeeper.swift`, `Domain/Tests/TrackingTests/CaptureKeeperTests.swift`, `App/ChillyBin/Adapters/CameraPhotoSource.swift`, `App/ChillyBin/Adapters/OnDeviceModel.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/ChillyBin/ScriptedCamera.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 250 | In any order of captured, finished, failed and timed out, the screen never says a photo is being checked with none on its way |

Review: S3 once per slice, the tasks share one set of growth rules and none touches access, CI, deletion or outside accounts

## Deferred acceptance criteria

- AC-36: Sharing calories, meals or weight with another adult. Deferred by the owner on 29/12/2026 until Apple says whether this data may go through iCloud.

## Planning gate checklist

- [x] Intent framed through the interview: docs/plan/intent.md, confirmed 29/12/2026
- [x] UX mocked up: docs/plan/mockups/, screens agreed 29/12/2026, food list screens and the "Log a meal" options added 30/12/2026, meals with several foods and the photo screens added 31/12/2026, the choices on a photo, and history and saved meals, added 02/01/2027
- [x] Goals and acceptance criteria written from the mockups: docs/plan/ux.md, AC-1 to AC-60, AC-61 to AC-63 and AC-81 for fixes, and AC-64 to AC-67 for S10, AC-68 to AC-71 for S11, AC-72 to AC-80 for S12
- [x] Architecture uses DDD and vertical slices: architecture.md, Domains and Slices
- [x] SOLID principles applied: architecture.md, Ports and Tiers
- [x] ACID transactions wherever there is a data store: architecture.md, Data stores and transactions
- [x] APIs separate the tiers, with logic in the right tier: architecture.md, Tiers and the APIs between them
- [x] Event driven where more than one domain is involved: architecture.md, Events
- [x] Authentication answered, including social logins and MFA: security.md, Authentication, confirmed 29/12/2026
- [x] Authorisation and roles answered: security.md, Authorisation and Roles, confirmed 29/12/2026
- [x] NIST and OWASP guidance applied: security.md, Guidance applied
- [x] STRIDE table filled in for each trust boundary: security.md, 20 rows across every trust boundary
- [x] SBOM kept, and trusted libraries only: security.md, Guidance applied, checked in CI by T1.2
- [ ] CI security checks in place before PR acceptance
- [x] Costs considered: Cost section, two items unknown
- [x] CI planned and deployment assessed: CI and deployment section
- [x] Plan approved: by the owner, 02/01/2027, "Approve, build it next" to "Shall I build history and saved meals like these screens?" (S12) and "Approve, fix it now" to "Shall I show progress as soon as your photo is taken?" (FIX-4), after the same words for S11 (02/01/2027) and S10 (01/01/2027), "Approve the name fix" (FIX-3), "Approve the fix" (FIX-1) and "Seems sensible" to "Ask me which pie" (FIX-2)
