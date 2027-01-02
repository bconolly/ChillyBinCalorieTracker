# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| T1.1-code-1 | T1.1 | docs/plan/research.md:51 does not say that iOS 27.1 has only the iPhone Duo simulator, so app tests must name iPhone 17 with iOS 27.0 | commissar | fixed in T1.2 |
| T1.1-code-2 | T1.1 | .github/workflows/runner-check.yml:50 only warns when swift or swift format is missing on Linux | commissar | open |
| T1.1-sec-2 | T1.1 | .github/workflows/runner-check.yml:5 push trigger names a working branch, so delete the file or the trigger once app CI exists | inquisitor | open |
| T1.1-sec-3 | T1.1 | .github/CODEOWNERS still has the placeholder handle on every line, so the owner is not told about workflow changes | inquisitor | open |
| T1.2-sec-5 | T1.2 | scripts/check-no-remote-packages.sh is not in the protected list in .github/scripts/check-patterns.sh, so a pull request can weaken it without turning the check red | inquisitor | open |
| T1.3-code-1 | T1.3 | Domain/Sources/Tracking/Meal.swift:50 refuses names with the England, Scotland or Wales flag, and Persian names that use U+200C | commissar | fixed in T4.1 |
| T1.3-code-2 | T1.3 | Domain/Sources/Tracking/Meal.swift:55 accepts a name made only of blank-looking characters such as U+3164 or U+2800 | commissar | fixed in T4.1 |
| T1.3-code-3 | T1.3 | Domain/Sources/Tracking/LocalDay.swift:38 skips the 1 to 9999 year check when made from an instant, so a store could not read that day back | commissar | fixed in T1.4 |
| T1.3-sec-1 | T1.3 | Domain/Sources/Tracking/Meal.swift lets look-alike names through before label or model text reaches it, same place as T1.3-code-2 | inquisitor | fixed in T4.1 |
| T1.3-sec-2 | T1.3 | Domain/Sources/Tracking/LocalDay.swift force-unwraps calendar parts for an extreme instant, same place as T1.3-code-3 | inquisitor | fixed in T1.4 |
| T1.3-sec-3 | T1.3 | Domain/Sources/Tracking/Meal.swift name check needs extracting, not copying, when family names are added in S6 | inquisitor | planned in T6.3 |
| T1.4-code-1 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift:116 reads saved rows through the rules for new meals, so tightening Meal later (T1.3-code-2, T1.3-sec-1) would make older meals unreadable: tighten only where text enters, and test an old row | commissar | fixed in T3.2 |
| T1.4-code-2 | T1.4 | Domain/Sources/TestSupport/TrackerStoreContract.swift:52 makes meal ids outside the seed, so a failing seed may not replay | commissar | fixed in T1.5 |
| T1.4-code-3 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift:89 a NULL or wrong-typed column may stop the app instead of giving unreadableData, and Meal accepts a NaN loggedAt, which is stored as NULL | commissar | fixed in T3.2 |
| T1.4-sec-1 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift:70 asks for complete protection, but the class iOS applies is unproven: check folder, store, -wal and -shm on a real iPhone after opening and after a save, before real meals are saved | inquisitor | fixed in T2.1 |
| T1.4-sec-2 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift:56 missing fact: whether Core Data logs meal values when a save fails on a full disk or locked phone (a forced I/O error in CI logged none, a broken constraint does) | inquisitor | planned in T2.1 |
| T1.4-sec-3 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift does not say beside mealID why it is not unique: a broken constraint stops the app and logs the meal | inquisitor | fixed in T1.5 |
| T1.4-sec-4 | T1.4 | App/ChillyBin/Adapters/SwiftDataStore.swift protects only the top level of the folder, so files in a subfolder, such as external storage, would rely on inheritance | inquisitor | fixed in T3.2 |
| T1.4-sec-5 | T1.4 | One bad row makes the whole read fail, so the Today screen needs a usable state for that error | inquisitor | fixed in T3.2 |
| T1.5-code-3 | T1.5 | App/ChillyBin/Screens/TodayScreen.swift:47 one unreadable saved meal hides every meal and Log a meal, and Try again cannot help; no test reaches that screen (rest of T1.4-sec-5) | commissar | fixed in T3.2 |
| T1.5-code-4 | T1.5 | App/Tests/SwiftDataStoreTests.swift:179 tests a missing name only, not other missing or wrong-typed columns (rest of T1.4-code-3) | commissar | fixed in T3.2 |
| T1.5-sec-2 | T1.5 | Pushes marked skip ci run no checks, so the last commit before a merge needs a full run, and the merge message must not hold that marker | inquisitor | open |
| T1.5-sec-5 | T1.5 | docs/plan/security.md still says open, planned for the T1.4 storage and sync rows whose tests now exist | inquisitor | fixed in S9-fix1 |
| T2.2-code-1 | T2.2 | docs/plan/research.md:53 omits that healthdirect says athletes, pregnant people, older people and some ethnic groups should not rely on BMI for underweight, so the refusal should say to ask a doctor, not that the weight is unhealthy | commissar | fixed in T2.6 |
| T2.2-code-2 | T2.2 | docs/plan/research.md:52 for small or older people the 1,200 floor can leave little or no deficit, so a lose suggestion of 1,200 may not cause weight loss | commissar | fixed in T2.6 |
| T2.2-code-3 | T2.2 | docs/plan/research.md:38 does not say the US guide dates from October 2000, and line 52 is firmer for women than the source | commissar | open |
| T2.2-code-4 | T2.2 | docs/plan/research.md:26 repeats figures now in Health numbers and calls an expert group's algorithm Australian guidance | commissar | open |
| T2.3-code-1 | T2.3 | Domain/Sources/Tracking/TargetCalculator.swift:80 a figure exactly halfway between two 50s can round down, because 1.4, 1.6 and 1.8 are not exact: hold the levels as whole tenths | commissar | fixed in T2.4 |
| T2.3-code-2 | T2.3 | Domain/Sources/Tracking/TargetCalculator.swift:97 no test either side of the edge where a target is raised to 1,200 | commissar | fixed in T2.4 |
| T2.3-sec-1 | T2.3 | A typed or stepped target never passes through the calculator, so saving must check Rules.lowestTarget again | inquisitor | fixed in T2.4 |
| T2.3-sec-2 | T2.3 | The goal screen must not suggest a losing target before the healthy weight check passes | inquisitor | fixed in T2.6 |
| T2.3-sec-3 | T2.3 | Loading a saved profile must go through the checked initialisers and handle a refusal, not force it | inquisitor | fixed in T2.5 |
| T2.4-code-1 | T2.4 | Domain/Sources/Tracking/Goal.swift:23 the direction and the weight refusals need a target first, so the goal screen could not show kg to lose before one is set | commissar | fixed in T2.6 |
| T2.4-code-2 | T2.4 | Domain/Tests/TrackingTests/GoalTests.swift:202 second random person generator, with its own copy of the height and weight ranges | commissar | fixed in T2.5 |
| T2.4-sec-1 | T2.4 | Domain/Sources/Tracking/Goal.swift:41 the healthy weight check uses the goal to 0.1 kg but the unrounded weight is stored: take goal weights in 0.1 kg steps | inquisitor | fixed in T2.6 |
| T2.4-sec-2 | T2.4 | Loading a saved goal must check that quarters is 0 to 3 | inquisitor | fixed in T2.6 |
| T2.4-sec-3 | T2.4 | Loading a saved goal needs a checked route that keeps the original starting weight | inquisitor | fixed in T2.6 |
| T2.4-sec-4 | T2.4 | Correcting the height later can put an active goal below the healthy range with nothing said | inquisitor | fixed in T2.6 |
| T2.5-sec-2 | T2.5 | App/ChillyBin/Screens/SharedViews.swift Saving.start relies on the button being off to stop a second save: refuse to start while one is running | inquisitor | fixed in T2.6 |
| T2.5-sec-3 | T2.5 | Saved details that cannot be read leave the person at Try again with no way forward | inquisitor | fixed in T3.2 |
| T2.6-code-7 | T2.6 | App/ChillyBin/Screens/GoalSetupScreen.swift:39 shows the Today Sprig, not the seed in its shell that the mock-up shows | commissar | fixed in T3.3 |
| T2.6-sec-2 | T2.6 | Domain/Sources/Tracking/TodayLog.swift:61 repeats the body of profile(): call it instead | inquisitor | fixed in T2.7 |
| T2.7-code-1 | T2.7 | App/ChillyBin/Screens/GoalScreen.swift:75 the switch's closures do not name the main actor, which may warn when built | commissar | fixed in T2.8 |
| T2.7-code-2 | T2.7 | App/ChillyBin/Screens/GoalSetupScreen.swift:228 a refused 5,020 kJ shows as 1,200 Cal beside a message that 1,200 Cal is the lowest | commissar | fixed in T2.8 |
| T2.7-code-3 | T2.7 | Domain/Sources/Tracking/GoalDraft.swift:78 second copy of turning a figure and a unit into energy | commissar | fixed in T2.8 |
| T2.7-code-4 | T2.7 | Domain/Tests/TrackingTests/GoalDraftTests.swift:180 the limits property steps and types in Cal only | commissar | fixed in T2.8 |
| T2.7-code-5 | T2.7 | Domain/Sources/Tracking/TodayLog.swift:44 details() reads the whole store twice | commissar | fixed in T2.8 |
| T2.7-code-6 | T2.7 | App/ChillyBin/Screens/GoalScreen.swift:82 an unreadable unit row makes the switch fail every time | commissar | fixed in T2.8 |
| T2.7-sec-2 | T2.7 | App/ChillyBin/Adapters/SwiftDataStore.swift:227 once a slice 2 build holds real meals, SchemaV2 must be frozen and a version 3 added: say so in its comment | inquisitor | fixed in T2.8 |
| T2.7-sec-3 | T2.7 | App/ChillyBin/Screens/GoalSetupScreen.swift:59 a typed figure is read in the unit at OK, not the unit when the box opened | inquisitor | fixed in T2.8 |
| T2.8-code-1 | T2.8 | App/ChillyBin/Screens/TodayScreen.swift:132 a long meal name may wrap centred now the row is a button | commissar | fixed in T2.9 |
| T2.8-code-2 | T2.8 | Domain/Tests/TrackingTests/EditMealTests.swift:86 the property cannot notice a form that shifts the stored energy, day or time | commissar | fixed in T2.9 |
| T2.8-sec-1 | T2.8 | App/ChillyBin/Adapters/SwiftDataStore.swift:201 no test of an unreadable unit row with a save that fails | inquisitor | fixed in T2.9 |
| T2.8-sec-3 | T2.8 | App/ChillyBin/Screens/TodayScreen.swift:24 a slow delete that finishes can close another meal opened since | inquisitor | fixed in T2.9 |
| T2.9-sec-4 | T2.9 | On a real iPhone, check the app switcher picture with a sheet, an alert and the keyboard open, a real Face ID and passcode, and VoiceOver while locked, also with a celebration showing or arriving | inquisitor | planned in T2.1 |
| S2-fix1-code-5 | S2-fix1 | minor: the activity menu test reads the label the app sets, so it would not notice the description missing on screen; the screenshot shows it (AboutYouScreen.swift:115) | commissar | open |
| T7.1-code-5 | T7.1 | scripts/build-food-table.py:128 no test covers a cooked food whose cup is already ahead of its tablespoon | commissar | fixed in T7.2 |
| T7.1-code-6 | T7.1 | .github/workflows/ci.yml does not run scripts/tests/build-food-table.test.py; done on 30/12/2026 in pull request 9, which was not a task | commissar | open |
| T7.1-sec-2 | T7.1 | Meal now takes names up to 160 characters, so the photo model's 40-character limit (architecture.md, Photos to calories) needs its own check | inquisitor | fixed in T5.3 |
| T7.3-code-7 | T7.3 | App/ChillyBin/Screens/FoodServeScreen.swift not looked at with many serves, a long name, the largest text sizes or dark mode while the number pad is up | commissar | open |
| T3.2-sec-3 | T3.2 | App/Tests/SwiftDataStoreTests.swift a saved energy of the wrong type may still read as 0 Cal without a note; look at what the Mac run gives | inquisitor | open |
| T3.2-sec-4 | T3.2 | App/ChillyBin/Adapters/SwiftDataStore.swift a lost growth row reads as a new Sprig even when day records exist; no path in the app removes it alone | inquisitor | open |
| T3.2-sec-5 | T3.2 | A saved goal that cannot be read drops the target from Today with no note, and the Goal tab offers only Try again, and it blocks weigh-ins too | inquisitor | open |
| T3.2-sec-6 | T3.2 | Domain/Sources/Tracking/TrackerStore.swift growth that cannot be read never starts again, and the note says only that Sprig is not growing for now; milestones passed meanwhile are lost | inquisitor | open |
| T3.4-code-1 | T3.4 | Domain/Sources/Tracking/TodayLog.swift:126 two overlapping weigh-ins both return the same milestone and both are kept, so the Record weight screen must allow one save at a time | commissar | fixed in T3.5 |
| T3.4-code-2 | T3.4 | App/ChillyBin/Adapters/SwiftDataStore.swift:181 a weigh-in with no details saved is refused, but only the in-memory store is tested for it; add it to the shared store contract | commissar | fixed in T3.5 |
| T3.5-code-1 | T3.5 | App/ChillyBin/Screens/GoalScreen.swift:72 recording a weight on "Your goal" drops a goal weight and target picked but not yet saved | commissar | fixed in T3.6 |
| T3.5-code-2 | T3.5 | App/ChillyBin/Screens/GoalSetupScreen.swift:49 the weight card may leave Sprig no room on "Your goal" | commissar | fixed in T3.6 |
| T3.5-code-3 | T3.5 | App/Tests/UI/WeighInTests.swift:13 repeats the set-a-goal steps of TodayTests, and WeighInFormTests.swift:31 repeats newFolder() | commissar | fixed in T3.6 |
| T3.5-sec-1 | T3.5 | App/ChillyBin/Screens/GoalScreen.swift:82 a slow save from a cancelled sheet can close the weigh-in sheet opened since | inquisitor | fixed in T3.6 |
| T3.5-sec-2 | T3.5 | App/ChillyBin/Screens/GoalScreen.swift:54 when saved details turn out unreadable the sheet closes without saying whether the weight was recorded | inquisitor | fixed in T3.6 |
| T3.6-code-5 | T3.6 | App/ChillyBin/GoalModel.swift:115 a celebration could be asked for over the Log a meal sheet if that is opened while the weigh-in sheet is still closing | commissar | fixed in T3.7 |
| T3.7-code-1 | T3.7 | App/ChillyBin/GoalModel.swift:114 if iOS drops the Log a meal panel while the weigh-in sheet is closing, the button and celebrations stay blocked until the app restarts; not seen, needs a check on a phone | commissar | open |
| T3.7-code-2 | T3.7 | Domain/Tests/TrackingTests/LocalDayTests.swift:14 the same fixed noon is declared in nine test files | commissar | open |
| T3.7-code-3 | T3.7 | App/ChillyBin/Screens/TypeMealScreen.swift:50 the Log again and Type it in screens repeat the same form wiring | commissar | open |
| S3-fix1-code-1 | S3-fix1 | Domain/Tests/TrackingTests/DrawingsTests.swift:31 the comment says UI tests may save proof into the checkout, which only the Mac run shows | commissar | fixed in S3-fix2 |
| S3-fix1-code-2 | S3-fix1 | Domain/Tests/TrackingTests/DrawingsTests.swift:33 the guard does not look at Domain/Sources/TestSupport, which is compiled into the app's tests too | commissar | fixed in S3-fix2 |
| S3-fix1-code-3 | S3-fix1 | App/Tests/SprigViewTests.swift:26 still encodes a PNG that nothing uses | commissar | fixed in S3-fix2 |
| T8.1-code-1 | T8.1 | App/ChillyBin/Screens/SettingsScreen.swift:82 the no-passcode message says to go to Settings on a page called Settings | commissar | fixed in S8-fix1 |
| T8.1-code-2 | T8.1 | App/ChillyBin/Screens/GoalSetupScreen.swift:99 the gear on Your goal sits a row lower than on every other screen | commissar | fixed in S8-fix1 |
| T8.1-code-3 | T8.1 | App/Tests/UI/SettingsTests.swift:42 no screen test reaches the gear while loading or after a failure, or a failure message inside Settings | commissar | open |
| T8.1-code-4 | T8.1 | App/ChillyBin/GoalModel.swift:30 the Goal tab's sheet repeats by hand the rule HeldSheet holds | commissar | fixed in S8-fix1 |
| T8.1-code-5 | T8.1 | App/ChillyBin/Screens/SettingsScreen.swift:43 opening Settings re-reads the goal too, so a failed read could drop a half-filled form | commissar | fixed in S8-fix1 |
| T8.1-sec-1 | T8.1 | App/ChillyBin/Screens/SettingsScreen.swift:31 the page can be closed during a check or save, so a failure message can go unseen | inquisitor | fixed in S8-fix1 |
| T8.1-sec-2 | T8.1 | App/ChillyBin/GoalModel.swift:53 a unit that can't be read shows as calories with no message | inquisitor | fixed in S8-fix1 |
| T8.1-sec-3 | T8.1 | Domain/Sources/Tracking/AppLockKeeper.swift:59 if the app is away for over a minute while turning the lock off is being saved, the switch shows on until the next launch though off is saved | inquisitor | open |
| T8.1-sec-4 | T8.1 | App/Tests/UI/LockTests.swift no screen test checks the lock cover over an open Settings page | inquisitor | open |
| S8-fix1-code-3 | S8-fix1 | App/ChillyBin/SettingsForm.swift:46 "Try the switch again" also shows under the two unit choices, where there is no switch | commissar | open |
| T4.1-code-7 | T4.1 | Domain/Sources/Tracking/LabelPanel.swift:101 a heading row with any other word, such as "Typical values" on UK packets, offers nothing: judge each piece on its own | commissar | fixed in T4.3 |
| T4.1-code-8 | T4.1 | known limit: rows that arrive as whole lines, with one heading and one figure of different columns both lost, could be confirmed by kJ with Cal; the known cases are fixed in T4.5, so check against real packets, also ones that say only "Per 60 g" | commissar | planned in T2.1 |
| T4.1-sec-7 | T4.1 | nothing acts on needsChecking yet, so the draft and the label screen must refuse to save an unchecked number | inquisitor | fixed in T4.5 |
| T4.1-sec-8 | T4.1 | Domain/Sources/Tracking/LabelPanel.swift:179 looks at the whole row again for every figure, so a made-up picture with one huge row could stall: work it out once a row, or cap the row | inquisitor | fixed in T4.3 |
| T4.1-sec-9 | T4.1 | Domain/Sources/Tracking/LabelPanel.swift:160 a row such as "kJ: 1050 Cal: 251" gives 1050 the wrong unit, though it asks for a check: skip marks when looking back | inquisitor | fixed in T4.3 |
| T4.3-code-7 | T4.3 | Domain/Sources/Tracking/LabelPanel.swift:125 a claim split into the cells "Protein", "5 g" and "per serve" still counts as a per serve heading: refuse an amount just before "per" whatever its piece | commissar | fixed in T4.5 |
| T4.3-code-8 | T4.3 | App/Tests/VisionLabelReaderTests.swift:47 the small print test sits at the smallest text height, so if it fails on the Mac lower Rules.smallestLabelText, not the test | commissar | open |
| T4.3-sec-4 | T4.3 | Domain/Sources/Tracking/Rules.swift the comment on longestPictureSide claims more than is shown: ImageIO's own memory use on a huge file is unknown; refuse by stated size before any photo library or file import | inquisitor | open |
| T4.3-sec-5 | T4.3 | Domain/Sources/Tracking/LabelPanel.swift:240 a whole line starting with "Calories" passes as a cell, so a lone column may be confirmed (rest of T4.1-code-8) | inquisitor | fixed in T4.5 |
| T4.3-sec-6 | T4.3 | a read that timed out can hold its picture for a while, so the capture screen must allow one read at a time | inquisitor | fixed in T4.5 |
| T4.3-sec-7 | T4.3 | no test shows that a real read ends within the 5 seconds allowed: check on a real iPhone | inquisitor | planned in T2.1 |
| T9.1-code-1 | T9.1 | Domain/Sources/Tracking/Meal.swift:66 leaving out a meal's type is silent and falls back to the time of day in the phone's zone: make the type required | commissar | fixed in T9.2 |
| T9.1-code-2 | T9.1 | Domain/Sources/Tracking/EditMeal.swift:17 an untouched edit of a meal of several foods turns it into one food, and so does logging it again | commissar | fixed in T9.2 |
| T9.1-code-3 | T9.1 | Domain/Sources/Tracking/MealFood.swift:2 a food has no identity, so a list of two alike could draw or remove the wrong one: give each an id in the builder | commissar | fixed in T9.2 |
| T9.1-code-4 | T9.1 | Domain/Sources/Tracking/Meal.swift:70 the meal of one food repeats the food's own checks | commissar | fixed in T9.2 |
| T9.1-code-5 | T9.1 | foods are rounded one by one for display, so six foods of 100 Cal show a total of 599 Cal; it follows the rule in architecture.md | commissar | open |
| T9.1-sec-1 | T9.1 | App/ChillyBin/Adapters/SwiftDataStore.swift:518 stores the joined name, which can be too long to read back: store the foods, and test 30 with the longest names | inquisitor | fixed in T9.3 |
| T9.1-sec-2 | T9.1 | same as T9.1-code-2, and the joined name can be refused as too long | inquisitor | fixed in T9.2 |
| T9.1-sec-3 | T9.1 | an earlier meal's type is worked out at each read and can change with the phone's time zone: work it out once when the store is brought up to date | inquisitor | fixed in T9.3 |
| T9.1-sec-4 | T9.1 | no test ties the limits for entering a food to those for reading it back | inquisitor | fixed in T9.3 |
| T9.1-sec-5 | T9.1 | a food's name can hold " and ", so screens should list the foods, not the joined name | inquisitor | fixed in T9.5 |
| T9.2-code-5 | T9.2 | Domain/Sources/Tracking/TypedMeal.swift:83 renaming a meal of several foods in the old forms rounds its energy; those forms go when the new screens replace them | commissar | fixed in T9.5 |
| T9.2-sec-4 | T9.2 | Domain/Sources/Tracking/EditMeal.swift:16 the old change form still turns a meal of several foods into one: use the builder before such a meal can be saved | inquisitor | fixed in T9.5 |
| T9.2-sec-5 | T9.2 | the store keeps only the joined name and total, so it must keep foods before any screen can save several | inquisitor | fixed in T9.3 |
| T9.3-sec-3 | T9.3 | App/ChillyBin/Adapters/SwiftDataStore.swift if only the foods column of a meal were lost, it would read as one food with the joined name and the right total, with no note; no path in the app does this | inquisitor | open |
| T9.4-code-4 | T9.4 | Domain/Sources/Tracking/TypedMeal.swift:84 no test covers the refusals passed on to the old change form; they go with that form | commissar | fixed in T9.5 |
| T9.4-code-5 | T9.4 | App/ChillyBin/Screens/YourMealScreen.swift:45 "Add another food" and "Save meal" pressed together leave Cancel off: check the save will start before setting the flag | commissar | fixed in T9.5 |
| T9.4-sec-1 | T9.4 | App/Tests/UI/YourMealTests.swift no test swipes down on a screen opened over "Your meal" | inquisitor | fixed in T9.5 |
| T9.5-code-5 | T9.5 | App/Tests/UI/TodayTests.swift:66 choosing Lunch from the menu can tap the food named Lunch instead: open the other meal there | commissar | fixed in S9-fix1 |
| S9-fix1-sec-1 | S9-fix1 | App/Tests/UI/TodayTests.swift the "Discard changes" step does not check that the meal's type stayed as it was: compare the row's whole label before and after | inquisitor | open |
| T4.2-sec-1 | T4.2 | the draft stays open while a food is being saved, so the label screen must hold edits, Cancel and a second tap until the save ends, and use a new draft for a new picture | inquisitor | fixed in T4.5 |
| T4.4-code-1 | T4.4 | App/ChillyBin/Adapters/CameraPhotoSource.swift:98 whether the camera is ready is judged in three places that differ: one helper, and start again when an interruption ends | commissar | fixed in T4.5 |
| T4.4-code-2 | T4.4 | Domain/Sources/Tracking/CaptureKeeper.swift:38 the limit of one picture is per screen, so one read at a time must be held where the read happens (T4.3-sec-6) | commissar | fixed in T4.5 |
| T4.4-code-3 | T4.4 | Domain/Sources/Tracking/CaptureKeeper.swift:45 "That didn't work" stays after the camera stops or comes back: clear it | commissar | fixed in T4.5 |
| T4.4-sec-1 | T4.4 | App/ChillyBin/Screens/CaptureScreen.swift the camera would run if the lock were missing from the environment: make it required | inquisitor | fixed in T4.5 |
| T4.4-sec-2 | T4.4 | App/ChillyBin/Adapters/CameraPhotoSource.swift a photo that timed out is not cancelled, so a retry can overlap it: refuse while one is running | inquisitor | fixed in T4.5 |
| T4.4-sec-3 | T4.4 | the camera needs checking on a real iPhone: light off on Cancel, "Type it in", after a photo, on leaving and behind the lock; the app switcher picture, also with the photo's screens open; focus, zoom, orientation and size | inquisitor | planned in T2.1 |
| T5.3-code-10 | T5.3 | Domain/Sources/Tracking/Resources/everyday-foods.txt:134 calamari points to plain cooked squid, about 40% low for the coated rings people usually eat; add fried calamari and calamari rings | commissar | fixed in T5.4 |
| T5.3-code-11 | T5.3 | Domain/Sources/Tracking/Resources/everyday-foods.txt:164 chicken wing points to meat without skin, about 26% low: use the skin and fat one | commissar | fixed in T5.4 |
| T5.3-code-12 | T5.3 | Domain/Tests/TrackingTests/FoodMatcherTests.swift:101 no test notices if a cup or glass is dropped without "of" after it | commissar | fixed in T5.4 |
| T5.3-code-13 | T5.3 | Domain/Tests/TrackingTests/EverydayFoodsTests.swift:57 the figure expected for coffee is the table's own, so it checks nothing | commissar | fixed in T5.4 |
| T5.4-code-10 | T5.4 | Domain/Sources/Tracking/Resources/everyday-foods.txt:245 boiled potato, beef, pumpkin, kiwi and mandarin are marked `many`, so a right count of 4 or more reads as one: mark them `one` | commissar | fixed in T5.5 |
| T5.4-code-11 | T5.4 | Domain/Sources/Tracking/EverydayFoods.swift:64 no test notices if the name check for a food chosen by hand is removed | commissar | fixed in T5.5 |
| T5.5-code-6 | T5.5 | App/ChillyBin/Screens/FoodServeScreen.swift:64 its own gap above the pinned card is now doubled by the shared footer: remove it | commissar | fixed in T5.7 |
| T5.5-code-7 | T5.5 | Domain/Tests/TrackingTests/PhotoMealTests.swift:333 the property for the capital repeats the code: check that the rest is unchanged and that doing it again changes nothing | commissar | fixed in T5.7 |
| T5.7-code-1 | T5.7 | App/ChillyBin/Screens/ServeParts.swift:89 a food given by weight opens with the number pad up, which hides "Remove from meal" | commissar | fixed in S5-fix1 |
| T5.7-code-2 | T5.7 | App/ChillyBin/Screens/PhotoResultScreen.swift:187 removing the last food doesn't read out "No foods left" | commissar | fixed in S5-fix1 |
| S5-fix2-code-3 | S5-fix2 | App/Tests/UI/ScrollTests.swift:44 the panel may stay where the slow drag left it, so the quick one could fail with nothing wrong: bring the row back to where it started | commissar | fixed in S5-fix3 |
| S5-fix4-sec-1 | S5-fix4 | on a real iPhone, check that a drag starting on a food, "Remove from meal" or a panel row presses nothing, also with two fingers, and that swiping back, closing a sheet and closing the keyboard work after a scroll; try it again on each new iOS | inquisitor | planned in T2.1 |
| S5-fix4-code-1 | S5-fix4 | App/ChillyBin/Screens/ScrollCancelsPress.swift:54 only the first finger is watched, so a row under a second finger that scrolls could still be pressed: watch every finger | commissar | open |
| T2.1-code-1 | T2.1 | App/ChillyBin/Adapters/ProtectionCheck.swift:27 only the store file has to be there for OK, so a missing -wal or -shm still reads OK with a smaller count: say NOT OK; until then look for all four lines | commissar | open |
| T2.1-sec-1 | T2.1 | same as T2.1-code-1: count four lines at complete, both after opening and after a save, before closing T1.4-sec-1 | inquisitor | open |
| T2.1-sec-2 | T2.1 | if the owner's output after a save shows a weaker file, protect the files again after each save, as that is done only on opening (not needed so far: all complete after a save, 01/01/2027) | inquisitor | open |
| T2.1-sec-3 | T2.1 | the check shows the class iOS applied, not that a locked phone refuses to read the files; the class protects only when the iPhone has a passcode | inquisitor | open |
| FIX-2-code-1 | FIX-2 | Domain/Sources/Tracking/FoodMatcher.swift:87 repeats the two filters of listed (cuts and mild cooking): move them into helpers called from both places | commissar | open |
| FIX-2-code-2 | FIX-2 | Domain/Tests/TrackingTests/FoodMatcherTests.swift no test notices if every name holding pie were refused: add "fish pie" and "pecan pie" as names that must still match | commissar | open |
| FIX-1-code-4 | FIX-1 | Domain/Sources/Tracking/LabelPanel.swift an unbracketed "per 60 g" right under "Per serve" now offers nothing, where "60 g" and "(per 60 g)" are still read: read it as the size of the serve | commissar | open |
| FIX-1-code-9 | FIX-1 | Domain/Sources/Tracking/LabelParser.swift:80 no test notices if a reading that agrees with itself stops being preferred: add two readings that differ, neither confirmed, only one agreeing | commissar | open |
| FIX-1-sec-6 | FIX-1 | older fault: a tilt can split a claim such as "Protein 5 g per serve", so that "per serve" heads the wrong column and the per 100 figure is confirmed as the serve figure, such as 1733 kJ; found with made-up labels, as often before FIX-1 | inquisitor | open |
| FIX-1-sec-7 | FIX-1 | Domain/Sources/Tracking/LabelParser.swift the serving size shown can come from the levelled reading and is not held against the placed one; it changes words such as "60 g each", never the energy | inquisitor | open |
| FIX-3-code-3 | FIX-3 | App/Tests/UI/LabelFlowTests.swift:134 the name test only catches lost letters while Xcode's DeviceHub app is open: read and write the name through a property of LabelKeeper, tie the box to it, and unit test that a name reads back in full once set; add to the test notes that DeviceHub stays closed for full runs | commissar | open |
| FIX-3-sec-1 | FIX-3 | on a real iPhone, tap Name twice quickly on "Check the label" and see if the second tap lands on "Save meal" as the keyboard rises, as it did in the simulator | inquisitor | open |
| T10.1-code-4 | T10.1 | Domain/Sources/Tracking/LabelCrop.swift:78 a menu line such as "High protein low fat bowl 1800 kJ" still counts as a nutrition panel: if it turns up in use, don't count a nutrient that follows "high" or "low" | commissar | open |
| T10.1-code-5 | T10.1 | Domain/Sources/Tracking/LabelCrop.swift:98 two parts of the heading rules have no test that needs them: add "Serve size 55 mL" with "Per serving 12 kJ" as a panel, and "Per 100 guests" with "Protein" and "kJ" as not one | commissar | fixed in T10.2 |
| T10.2-code-1 | T10.2 | Domain/Sources/Tracking/LabelKeeper.swift:126 where the smaller copy gives no place for the panel, or cannot be read, cut to the panel's words of the full read instead of sending the whole photo or not asking | commissar | fixed in T10.3 |
| T10.2-code-2 | T10.2 | Domain/Sources/Tracking/LabelKeeper.swift:94 a cancellation from the model that nobody asked for leaves the draft analysing for good: treat it as any other failure of the model | commissar | fixed in T10.3 |
| T10.4-code-1 | T10.4 | App/ChillyBin/Screens/CaptureScreen.swift:86 if the lock covers the app during the quick look, VoiceOver can say "Reading the label" over it: hold those words until the app is unlocked, then drop them or say them before the label's result | commissar | fixed in FIX-4 |
| T11.1-code-4 | T11.1 | Domain/Sources/Tracking/Resources/everyday-foods.txt:140 shepherd's pie and cottage pie use the pie with pastry (F006662), about a third too much energy: use F006674, without pastry | commissar | fixed in T11.2 |
| T11.2-code-1 | T11.2 | Domain/Sources/Tracking/Resources/dishes.txt:12 other common names of a dish, such as spaghetti carbonara, lasagna and mac and cheese, are not known, so its parts stay listed | commissar | fixed in T11.3 |
| T11.2-code-2 | T11.2 | Domain/Sources/Tracking/Resources/dishes.txt:9 rice and seaweed count as pieces of sushi: count the toppings only | commissar | fixed in T11.3 |
| T11.2-code-3 | T11.2 | Domain/Sources/Tracking/Resources/dishes.txt:9 parts such as squid, nigiri, cherry tomato and sliced cucumber are not known, so they are listed beside the dish and counted twice | commissar | fixed in T11.3 |
| T11.3-code-1 | T11.3 | Domain/Sources/Tracking/Resources/dishes.txt:10 one sushi roll is taken as one piece, about a third of a roll, without asking: take it out of the parts | commissar | fixed in T11.4 |
| T11.3-code-2 | T11.3 | Domain/Tests/TrackingTests/PhotoMealTests.swift:193 no test fails if a choice's own serve is ignored: use a choice whose serve is not the food's usual one | commissar | fixed in T11.4 |
| T11.3-code-3 | T11.3 | Domain/Tests/TrackingTests/PhotoChoiceTests.swift:19 each case reads the whole food table again, about a second each: share one library | commissar | fixed in T11.4 |
| T11.4-code-1 | T11.4 | App/ChillyBin/Adapters/OnDeviceFoodChooser.swift:42 the name is asked about as the model wrote it, where the try-out put it in lower case: put it in lower case | commissar | fixed in T11.5 |
| T11.4-code-2 | T11.4 | App/Tests/FoodChooserTests.swift:100 the chooser and the recogniser share one ModelCall, so the test cannot show that they share the app's turn: give each its own | commissar | fixed in T11.5 |
| T12.1-code-1 | T12.1 | Domain/Tests/TrackingTests/HistoryTests.swift:155 a fixed 500 ms limit can pass a slow version on a fast machine: compare the best of three with the slow way in the same test | commissar | fixed in T12.2 |
| T12.1-code-2 | T12.1 | Domain/Sources/Tracking/LocalDay.swift:113 a branch for years before 0 that can never run: take it out with its comment | commissar | fixed in T12.2 |
| T12.1-code-3 | T12.1 | Domain/Sources/Tracking/History.swift:1 the comment says days before today, but a meal dated after today, as after travel, is listed too: say so | commissar | fixed in T12.2 |
| T11.2-code-9 | T11.2 | Domain/Sources/Tracking/Dishes.swift:82 a list holding only the bare kind word keeps the parts beside the answer: sandwich, ham x2, bread x2 answered "ham sandwich" gives 1885 kJ, not 958; curry, chicken, rice 4414, not 3419; pasta, beef mince, tomato sauce 3711, not 2376. Treat the bare word as the gathered dish, carrying the first list | commissar | fixed in T12.2 |
| T12.2-code-1 | T12.2 | Domain/Sources/Tracking/TrackerStore.swift:242 a missed meal dated after today, possible once the clock has gone back, can still move growth: refuse a later date, with a test | commissar | fixed in T12.3 |
| T12.2-code-2 | T12.2 | Domain/Sources/Tracking/TodayLog.swift:71 a repeated tap gives back a meal that was not the one saved: give back the saved one | commissar | fixed in T12.3 |
| T12.2-code-3 | T12.2 | Domain/Sources/Tracking/DayLedger.swift:87 sets a day directly where Day.after is the one way a day changes: add an event for it | commissar | fixed in T12.3 |
| T12.4-code-2 | T12.4 | Domain/Tests/TrackingTests/SavedMealLogTests.swift:129 the change in this test changes nothing, as the meal has another id: build it from the logged meal with other foods and check that today holds them | commissar | fixed in T12.5 |
| T12.5-code-1 | T12.5 | App/ChillyBin/Screens/DayScreen.swift:107 the note about unreadable meals counts those of any day: on a day before today show it only when that day is missing meals, and in History say once why a total starts "At least" | commissar | fixed in T12.6 |
| T12.5-code-2 | T12.5 | App/Tests/UI/HistoryTests.swift:7 no screen test shows a target, changes a past meal or has an unreadable meal: add them | commissar | fixed in T12.6 |
| T12.5-code-3 | T12.5 | Domain/Tests/TrackingTests/DishesTests.swift:209 fails now and then (seed 14887440822018748470): the property wants a dish's bare word to keep its old place, but it takes the place of the first part on purpose. Check that it is there, leave only it out of the order check, and add the failing list as an example | commissar | fixed in T12.6 |
| T12.6-code-1 | T12.6 | App/ChillyBin/Screens/EditMealScreen.swift:106 once "Log it again today" has failed, its words hide later ones and are not announced: clear them when a save or delete starts or the foods change, and announce them | commissar | planned in T12.7 |
| T12.6-code-2 | T12.6 | App/ChillyBin/Screens/YourMealScreen.swift:95 no test would notice the missed flag being wrong: save through a FoodTaker built for yesterday and check that growth stays | commissar | planned in T12.7 |
| T12.6-code-3 | T12.6 | App/ChillyBin/Screens/DayScreen.swift:50 repeats the padding and background of footer in Theme.swift: one helper for both | commissar | planned in T12.7 |
| FIX-4-code-5 | FIX-4 | App/ChillyBin/Screens/CaptureScreen.swift:139 the finder may still be found by VoiceOver under "Checking photo": check in both waiting-screen tests that it is not, and give it its label only when it shows | commissar | planned in T12.7 |
