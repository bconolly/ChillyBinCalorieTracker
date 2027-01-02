# UX

Screens, rules and criteria agreed by the owner on 29/12/2026.

## Owner's answers
- Accessible app: basics only in version one (good contrast, readable text). VoiceOver and the largest text sizes come later.
- Native controls: yes, standard iPhone controls. The character and celebrations carry the personality.
- Layouts: one, iPhone portrait.
- Character: Sprig, a seed that sprouts leaves, then a flower, then a garden.

## Mockups
All are in `docs/plan/mockups/`, each with a `.png` beside the `.html`. Numbers are samples. Colours come from `armature.css` and are placeholders.
- `overview.png` (contact sheet), `characters`
- `goal-setup-about`, `goal-setup`, `goal-tab`, `type-meal`, `edit-meal`, `today`, `capture`, `photo-result`, `photo-result-food`, `label-result`, `celebration`, `settings`, `today-settings`, `goal-tab-settings` (these three replace the switches on `goal-tab`)
- `family-child`, `family-adult`, `family-sharing`
- Food list, added 30/12/2026: `log-a-meal`, `food-search`, `food-serve`, `food-search-none`
- Several foods, added 31/12/2026: `add-food-first`, `add-food-next`, `your-meal`, `label-result-name`, `today-meals`, `add-food-overview` (these replace `food-serve`, `label-result` and the meal rows of `today`)
- History and saved meals, added 02/01/2027: `history-saved-meals`, five screens in one
- States: `today-empty`, `photo-result-loading`, `photo-result-error`, `photo-result-unknown`, `photo-result-choices`, `capture-limit`, `family-sharing-empty`, `family-sharing-invite`

## Rules
1. The suggested daily target uses the Mifflin-St Jeor formula with NHMRC's activity levels and aims for gradual change.
2. The app never suggests or accepts a target below 1,200 Cal a day.
3. Only people aged 18 or over can set a goal. Anyone pregnant, breastfeeding or with a health condition is told to see their doctor first.
4. "Near target" is within 10% above or below.
5. A milestone is each quarter of the way from the starting weight to the goal weight. Reaching the goal weight brings a final celebration, then the app asks for a new goal.
6. Sprig never shrinks, looks sad or loses anything. Once fully grown, its garden keeps gaining new things.
7. Energy is in calories (Cal) by default, with kilojoules as a setting.
8. Each adult can track their own goal and have their own Sprig in the same family.
9. A day with a meal logged earns growth. A day near target earns extra. An over-target day still earns the logging part.

Rules 2 to 5 are not medical advice. A dietitian should check them before a public release.

## Acceptance criteria

Goal
- AC-1: "About you" asks once each for age, height, gender, weight now and activity level, using standard iPhone pickers and rows. The age picker starts at 18.
- AC-2: Gender offers Male, Female and Prefer not to say. With Prefer not to say, the person types their own target and no suggestion is shown.
- AC-3: The goal screen asks only for a goal weight. Lose or gain is worked out from the two weights and shown, for example "8 kg to lose". A goal equal to the weight now cannot be saved.
- AC-4: The suggested target matches the published Mifflin-St Jeor formula multiplied by the NHMRC activity level, is labelled a suggestion and not medical advice, and can be changed. The saved figure is the one shown on Today.
- AC-5: No suggested, typed or stepped target below 1,200 Cal can be saved.
- AC-6: Before the first goal is saved, the app tells anyone pregnant, breastfeeding or with a health condition to see their doctor first.
- AC-7: A first-time user completes both goal screens in under two minutes.

Logging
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

Sprig
- AC-20: Growth follows rule 9, and Sprig grows steadily from daily habits.
- AC-21: Reaching a milestone shows the tracker a celebration with Sprig's new stage and what is new. Milestones follow rule 5.
- AC-22: Nothing Sprig has is ever removed, and no state shows sadness, illness or shrinking, whatever is logged or missed.
- AC-23: Reaching the goal weight shows a final celebration and asks for a new goal. Daily growth continues without one.

Family
- AC-24: A child sees only Sprig, play actions and celebrations. No calories, food, weight, goals or wording that implies them appears.
- AC-25: No family member's device receives calorie, food, weight or goal data, checked by a test on the shared data.
- AC-26: Play actions match what Sprig has at its stage.
- AC-27: An adult family member sees Sprig and celebrations. In version one no calories, meals, photos, weight or goals are shared with them.
- AC-28: An adult can send a cheer, after which the button reads "Cheer sent". The tracker sees who cheered.
- AC-29: The tracker can invite a person, mark them Child or Adult, and remove them. Removing them stops further access.
- AC-30: Each adult can have their own goal and Sprig, and each person's data is separate.

Data and look
- AC-31: The app works with no network connection, apart from photo analysis that needs Apple's servers and family updates.
- AC-32: Data is kept on the phone and is included in the iPhone's own backup, so restoring a backup to a new iPhone brings it back. The app itself stores no health information in iCloud: only Sprig, celebrations, cheers and family membership go there.
- AC-33: Text contrast is at least 4.5:1, body text is at least 15pt and every touch target is at least 44pt.
- AC-34: The app uses one iPhone portrait layout with standard controls, and a tab bar with an icon and word for Today, Family and Goal.
- AC-35: Text is in Australian English and dates are dd/mm/yyyy.

Added with the architecture, agreed 29/12/2026
- AC-37: On the Goal tab, a person can record their weight now with a standard picker. It shows the last weight and its date, and drives milestones.
- AC-38: Tapping a meal on Today lets the person change or delete it. Sprig loses nothing.
- AC-39: Every photo, label and CloudKit call ends within its time limit and leaves a usable screen.
- AC-40: Only calls that are safe to repeat are retried, at most three tries with jitter. PCC is not called again on a day its limit was reported.
- AC-41: A goal weight below the healthy range for the person's height cannot be saved, and the app suggests seeing a doctor.
- AC-42: What the family sees never says whether growth came from logging, a target or weight, and carries no date.
- AC-43: Settings has a "Require Face ID" switch, off by default. When it is on, opening the app, or returning after more than one minute away, needs Face ID or the iPhone passcode before any health data shows. The app switcher never shows health data while it is on. The switch cannot be turned on if the iPhone has no passcode.

Food list, asked for by the owner on 30/12/2026
- AC-44: "Log a meal" slides a short panel up over Today with one option a row: "Search foods" and "Type it in". Once they exist, "Scan a label" and "Take a photo" are listed above them.
- AC-45: Food search works with no network connection and updates as the person types, ignoring letter case and accents.
- AC-46: Each match shows the food's name, its usual serve and that serve's energy. A long list is capped with "Show more".
- AC-47: A chosen food offers its serve sizes with a number of serves, or a weight in grams. The energy updates with every change.
- AC-48: "Save meal" stores the food's name and exactly the energy shown. Nothing is stored before it is tapped.
- AC-49: A search always offers "Type it in". With no match, the screen says so and the typed text is filled in as the name.
- AC-50: The app credits the food data's source with the wording its licence requires.
- AC-51: Until something is typed, "Search foods" lists the five most recent different meals, newest first. Tapping one opens it filled in, and nothing is stored before "Save meal" is tapped.
- AC-52: Today and the Goal tab have a gear button, "Settings", at the top right whatever the tab shows. It opens a Settings page with the "Show energy in kJ" and "Require Face ID" switches, and "Done" returns to the same tab. The switches are nowhere else.

Meals with several foods, asked for by the owner on 31/12/2026
- AC-53: Logging a food by search, by typing or from a recent meal offers "Save meal" and, below it, "Add another food". A meal of one food takes no more taps than before.
- AC-54: "Add another food" opens "Your meal": each food with its amount and energy and a remove button, the ways to add another, the meal type, and a total equal to the sum of the foods. A food added from there has "Add to meal". Nothing is stored before "Save meal", and cancelling with foods listed asks first.
- AC-55: Every meal is Breakfast, Lunch, Dinner or Snack, filled in from the time: Breakfast from 4 am, Lunch from 11 am to 3 pm, Dinner from 5 pm to 9 pm, and Snack at any other time or when that meal is already logged that day. The person can change it, and a type they chose is never replaced.
- AC-56: Today shows each meal's type with its foods below. Tapping a meal opens it, to change its type, add, change or remove foods, or delete it. A meal saved before this keeps its name and energy and shows as one food.
- AC-57: A label result asks for a name for the food. Left blank, it is saved as "Packaged food". It offers "Add another food" as in AC-53.
- AC-58: "Check your meal" fills in the meal type as in AC-55. Tapping a food's name opens it, to change its serve or grams, choose a different food or remove it. A photo taken from "Your meal" adds its foods to that meal.
- AC-59: A food in a photo that is not in the food list shows "Not in the food list" and "Choose a food". Its energy is not counted, and "Save meal" stays off until a food is chosen or it is removed.
- AC-60: On a day Apple's photo limit is reached, the Food camera says so in a line of text, not an alert, and photos can still be taken.
- AC-64: When the phone's own label reader is sure of a figure, it is shown as before and Apple's AI is not asked.
- AC-65: When that reader finds no figure or is not sure, Apple's on-device AI reads the nutrition panel, with no network. A figure from it always shows "Check this number" and cannot be saved until it is confirmed or corrected. A percentage, a figure with no unit, or one out of range is never offered.
- AC-66: If Apple's AI is unavailable, declines, finds nothing or passes its 10 second limit, what the phone's own reader found stands, or the screen says why there is no figure, with "Retake photo" and "Type it in".
- AC-67: A photo taken under Food that shows a nutrition panel opens "Check the label", the same as one taken under Label. Any other photo taken under Food is read for foods as before, also when its text cannot be read.

Naming foods in two steps, approved by the owner on 02/01/2027
- AC-68: A well-known dish made of several foods, such as a Caesar salad, is listed once by its name and not as its parts. Any other food beside it stays listed.
- AC-69: When Apple's AI gives a food only a vague name, such as "pie", "cake" or "pasta", it is asked again and can only answer from the app's list of that kind of food. Its first choice is shown as the food, with "Or is it" and up to two other choices below. One tap on a choice changes the food and the total.
- AC-70: If the second question is unavailable, declined or fails, or its 10 seconds for the photo are up, the first answer stands, so a plain "pie" still shows "Choose a food". It is asked for at most two foods of a photo, with no network.
- AC-71: Each choice is a button at least 44 points high, says to VoiceOver which food it would replace, and stays readable at the largest text size. The choices go once another food is chosen by hand.

History and saved meals, asked for and approved by the owner on 02/01/2027
- AC-72: A calendar button beside the gear on Today opens History: each earlier day with a meal, and each of the seven days before today even with none, newest first and grouped by month, with its weekday, date, number of meals and total. A long list is capped with "Show more".
- AC-73: History starts with the average of the logged days among the seven days before today, how many of them were logged, and the daily target now in force when there is one. With none logged it says so and shows no average.
- AC-74: Opening a day shows its weekday and date, its total against the target now in force, and its meals. Tapping a meal opens it, to change or delete it as on Today.
- AC-75: A day in History offers "Add a missed meal", with the same ways to log as today. The meal is saved on that day and counts in its total. It gives Sprig no growth, also when it brings that day near its target.
- AC-76: Any saved meal can be kept with "Save to my meals", under a name that is filled in from its foods and can be changed. Saving it does not log anything.
- AC-77: Any saved meal offers "Log it again today", which adds the same foods to today in one tap as a new meal, with the type filled in as in AC-55.
- AC-78: "Log a meal" starts with up to three saved meals, the latest used first, each with its name, foods, energy and a + button. One tap on + adds that meal and closes the panel. "See all" lists the rest. With none saved, the panel is as before.
- AC-79: A saved meal can be renamed or removed from my meals. Meals already logged from it do not change.
- AC-80: Saved meals are kept only on the phone, beside the meals and under the same protection. A store from the version before opens with nothing lost, and a saved meal that cannot be read hides no other.

Deferred
- AC-36: The tracker can choose, per adult, to share Calories, Meals and photos, or Weight and goal. Every option starts off. Deferred by the owner on 29/12/2026 until Apple says whether this data may be shared through iCloud.

## Success measures
The four-week measures in `intent.md` are checked with the owner's family after release, not by a build test.
