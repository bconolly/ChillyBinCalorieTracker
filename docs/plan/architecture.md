# Architecture

Written 29/12/2026 from `intent.md`, `ux.md` and `research.md`. Apple limits and prices come from `research.md`. Anything marked **to verify** is from memory, and the named task checks it before code relies on it.

## In short
- One native Swift app with no server of ours. Two Apple services: Private Cloud Compute (PCC) for some photos, and CloudKit for the family's Sprig.
- Health data lives in one store on the phone. The code that talks to CloudKit is built separately and cannot see health types.
- The family receives two things about a tracker: a name and one growth number.
- Rules and numbers sit in a plain Swift package that is tested without a simulator.
- No third-party packages.
- Nine slices. The food list (S7) is built between S2 and S3, and the Settings page (S8) between S3 and S4. Meals with several foods (S9) are built after T4.1 and T4.3, before the rest of S4. S1 is: launch, type in a meal, see it on Today with Sprig.

## Domains and their language

| Domain | Owns | Words |
|---|---|---|
| Food log | Meals, items, portions, energy | Meal, Item, Portion, Energy, Draft (a photo or label result not yet saved) |
| Goal | About you, target, weigh-ins, milestones | Profile, Goal, Target, Weigh-in, Milestone |
| Sprig | Growth and what Sprig has | Growth points, Stage, Garden item, Play action |
| Family | Who can see a Sprig, and cheers | Tracker (the person whose Sprig it is), Member, Role, Family level, Cheer |

The first three hold or derive from health data and share one package target, `Tracking`. Family is a separate target, `FamilySharing`.

## Tiers and the APIs between them

| Tier | Where | Does | May import |
|---|---|---|---|
| Screens | `App/ChillyBin/Screens` | Show state, pass on taps. No rules. | SwiftUI, `Tracking`, `FamilySharing` |
| Use cases and rules | `Domain/Sources/Tracking` | All tracking logic. Returns the changes to save. | Foundation, `FamilySharing` |
| Family rules | `Domain/Sources/FamilySharing` | Shared types, roles, membership. | Foundation only |
| Phone adapters | `App/ChillyBin/Adapters` | Storage, camera, Vision, Apple's models. | Apple frameworks, `Tracking` |
| CloudKit adapter | `FamilyCloud` (its own local package) | Reads and writes the family's records. | CloudKit, `FamilySharing` only |

`FamilyCloud` does not depend on `Tracking`, so sending a meal or weight does not compile. The one crossing point is `FamilySnapshot(growth:name:)` in `Tracking`.

## Ports

| Port | Methods, in words | Real adapter | Fake |
|---|---|---|---|
| `TrackerStore` | read; commit a set of changes, all or nothing | SwiftData | in memory |
| `PhotoSource` | get one photo | camera | fixed image |
| `FoodRecogniser` | image to proposed foods and counts | on-device model, and PCC | scripted answers |
| `FoodChooser` | image, a vague name and a list of foods to the likeliest of them | on-device model | scripted answers |
| `LabelTextReader` | image to lines of text | Vision | scripted lines |
| `LabelAsker` | nutrition panel to the figures as printed | on-device model | scripted answers |
| `FamilyShare` | publish, fetch, invite, remove, cheer | CloudKit | in memory |
| `DeviceUnlock` | can this phone check its owner; check now | Face ID with the passcode as fallback | scripted answers |
| `Clock` | now, and today's local date | system | fixed |

There is no scheduler port because nothing runs in the background. Day-end work happens when the app opens.

## Rules with one home

| What | Home | First task |
|---|---|---|
| kJ and Cal conversion, rounding, display | `Energy.swift` | T1.3 |
| Local day and dd/mm/yyyy dates | `LocalDay.swift` | T1.3 |
| Every tunable number: 1,200 floor, multipliers, near-target 10%, growth points, stage costs, plausibility limits, time limits | `Rules.swift` | T2.3 |
| Seeded test generator | `Domain/Sources/TestSupport/SeededGenerator.swift` | T1.3 |
| Colours and text sizes, with the contrast test | `Theme.swift` | T1.5 |
| Time limit wrapper for slow calls | `TimeLimit.swift` in `FamilySharing`, usable by both adapters | T4.3 |
| What may be shared | `FamilySnapshot.swift` | T6.2 |

Energy is stored as whole kJ. Typed Cal survive the round trip exactly. Totals add kJ first, then round once for display.

## The daily target
- Resting energy (Mifflin-St Jeor): `10 x kg + 6.25 x cm - 5 x age`, then `+5` for male or `-161` for female. Confirmed in T2.2. The study covered ages 19 to 78.
- Multiplied by NHMRC's activity levels: 1.4 mostly sitting, 1.6 some walking and standing, 1.8 mostly on foot, 2.0 heavy work or very active. The owner chose these on 30/12/2026 (D-8). At the owner's request the app names them Light, Moderate, Active and Very active, each with a short description. They may run slightly high, because NHMRC applies them to basal energy.
- To lose: minus 500 Cal a day. That sits in the 480 to 960 range Australian guidance calls modest (`research.md`). The exact figure is a choice, checked in T2.2.
- To gain: plus 300 Cal a day. UK NHS advice, checked in T2.2. No Australian figure was found.
- Rounded to the nearest 50, then raised to 1,200 if lower. The same floor is checked again when saving, however the figure was entered.
- Prefer not to say: no suggestion. The person types a target.
- A saved target changes only when the person changes it.

## How Sprig grows

One number, growth points, only ever goes up. All values live in `Rules.swift` and are tuning choices, not facts.

| Event | Points | Limit |
|---|---|---|
| First meal saved on a day | +2, straight away | once per date |
| Day finished within 10% of target | +1, when the app next opens after that day | once per date |
| Milestone, before Garden | + the full cost of the current stage, so Sprig always moves up at least one stage | once per quarter per goal |
| Milestone, in Garden | +18, which is three garden items | once per quarter per goal |

| Stage | Total points | Days to get here on habits alone |
|---|---|---|
| Seed | 0 | |
| Sprout | 4 | 2 |
| Leafy | 18 | 6 to 9 |
| Flower | 38 | 13 to 19 |
| Garden | 64 | 22 to 32 |
| Each further garden item | +6 | 2 to 3 days each |

- Within a stage, the tracker's Sprig gets slightly bigger with each point, so every logged day shows.
- Play actions depend on stage: wave from Seed, water from Sprout, smell the flower from Flower, chase the butterfly from Garden.
- The near-target extra waits until the day is over because a day's total can still change.
- One weigh-in can pass several quarters. Each counts for growth, with one celebration for the highest. Going back past a quarter and reaching it again earns nothing more.
- The celebration headline says "A quarter of the way", "Halfway", "Three quarters" or "You reached your goal".

## State machines
Each is an enum with one transition function. Any move not listed is refused and changes nothing.

**Growth**

| State | Event | Next |
|---|---|---|
| Seed, Sprout, Leafy, Flower | points reach the next total | next stage |
| Seed, Sprout, Leafy, Flower | milestone | next stage or later |
| Garden (n items) | 6 more points | Garden (n + 1) |
| Garden (n items) | milestone | Garden (n + 3) |

Garden is the outcome reached, and it keeps growing. There is no failed state and no move backwards.

**Day**

| State | Event | Next |
|---|---|---|
| Empty | first meal saved | Logged, +2 |
| Logged | meal added, changed or deleted | Logged, no points change |
| Empty, or Logged on an earlier date | a missed meal added later | Closed. An empty date earns nothing, and a logged one is settled without the missed meal (AC-75). |
| Closed | a missed meal added later | Closed, no points change |
| Logged | a later date is seen, total near target | Closed, +1 |
| Logged | a later date is seen, total not near target, or no target | Closed |

End state: Closed. Changing the phone's clock cannot earn a date's points twice.

**Goal**

| State | Event | Next |
|---|---|---|
| None | save goal | Active (0 quarters) |
| Active (q) | weigh-in passes a higher quarter, below 4 | Active (higher q) |
| Active (q) | weigh-in reaches the goal weight | Reached |
| Active (q) | save the same goal weight with a different target | Active (q) with the new target. Progress is kept (AC-4). |
| Active (q) | save a different goal weight | Replaced, and a new Active starts from the weight now |

End states: Reached (outcome met) and Replaced (closed early). After Reached, Today shows calories with no target and asks for a new goal, and logging still grows Sprig.

**Photo or label draft**

| State | Event | Next |
|---|---|---|
| Analysing | foods or label found | Proposed |
| Analysing | nothing found, time limit, no network or quota | Unavailable (reason) |
| Proposed | portion, item or number changed | Proposed |
| Proposed | Save meal, every item has calories | Saved |
| Unavailable | retake | Analysing |
| Any but Saved | cancel or type it in | Discarded |

End states: Saved (outcome met) and Discarded. A late answer to a discarded draft is ignored. Only Saved writes a meal.

**Member**

| State | Event | Next |
|---|---|---|
| Invited | accepts | Joined |
| Invited, Joined | remove tapped | Removing |
| Removing | CloudKit confirms | Removed |
| Removing | call fails | Removing, tried again, shown as "Removing" |

End state: Removed (access ended). The app never says Removed before CloudKit confirms it.

**App lock**, used only when the Face ID switch is on

| State | Event | Next |
|---|---|---|
| Locked | Face ID or passcode succeeds | Unlocked |
| Locked | check fails or is cancelled | Locked, with a button to try again |
| Unlocked | app reopened, or back after more than one minute | Locked |

There is no end state. The app starts Locked. Its contents are covered whenever it leaves the front, so the app switcher shows no health data.

## Photos to calories

**Recommendation: the model names the foods and counts the pieces or serves of each, and a food table on the phone supplies the weight and energy.**

| | Food table on the phone (recommended) | Model estimates calories |
|---|---|---|
| For | Each figure can be traced. The same food always gives the same number. Portion changes are plain arithmetic. | Copes with any dish. No data to bundle or license. |
| Against | Mixed dishes match poorly. Needs a licence and a list to maintain. | Cannot be explained or checked. May vary between photos of the same meal. |

- The model counts pieces or serves rather than estimating grams. In a try-out its grams were mostly the same guess of 150 g, while about 9 in 10 counts were right (`research.md`). `everyday-foods.txt` holds what one serve of each everyday food weighs. Where the table has no fitting serve, that weight is our own estimate.
- Portion size is likely to be the larger error either way, so correcting a portion must be quick.
- The table also supplies the food list (S7), so it is built there, in T7.1.
- Source: FSANZ's AUSNUT 2023, under CC BY 4.0, which allows commercial use with credit (`research.md`, Food data). Every food is kept except two just over 3,700 kJ per 100 g, with energy per 100 g and its usual serves.
- A food not in the table shows "Not in the food list". The person chooses a food for it or removes it before saving. "Add another food" can also type one in.
- Accuracy is checked as the owner uses the app, by the owner's choice on 31/12/2026 ("We can just do the check as we go"). When it suits, the owner weighs a meal and compares it with the photo's estimate. Only the number of meals and the typical error go in `research.md`, never photos, weights or meals. If the median error over the first 20 is above 40%, work on photos stops and the owner decides. For scale, the best 2024 models were off by about 36%.

**Two steps**
1. The on-device model names the main item as a menu would, then lists the foods and counts them. Where that name is a dish in `dishes.txt`, it replaces the listed foods that are the dish's usual parts. With none of them listed, the name is not trusted and the list stands.
2. A food whose name says only its kind, such as "cake", is asked about again, with the foods of that kind in `food-kinds.txt`. The model can only answer with names from that list, and the app drops anything else. It gives its three likeliest: the first becomes the food and the others are offered as choices. This is done for at most two foods, within 10 seconds altogether, and a failure leaves the first answer.

**Order of attempts**
1. On-device model, in the two steps above.
2. PCC, only if the first finds nothing or finds a food not in the table, and PCC is available.
3. "Type it in" or "Retake photo".

| PCC state | What the person sees |
|---|---|
| Available | Nothing extra |
| Daily limit reached | A line on the capture screen, not an alert: "Apple's photo limit is reached for today. You can still take photos, but fewer foods may be recognised." On-device analysis continues, and PCC is not called again that day. |
| No network | On-device only |
| Not entitled or not supported | On-device only |

The model's answer is untrusted: at most 8 foods, names up to 40 characters, a count of 1 to 20 each, no tools, plain text only. Photos are never stored, on the phone or elsewhere. A saved meal is names, portions and energy.

## Reading labels

**Recommendation: Vision reads the text on the phone, and our own parser finds the numbers.** It works offline, uses no quota and can be tested on Linux with saved text.

**When the parser is not sure or finds nothing, the on-device model copies the figures from the nutrition panel.** In a try-out on 38 labels it read 34 right where the parser read 16, but 4 were wrong and 2 of those still passed the checks below (`research.md`). So the parser goes first, and a figure from the model is always checked by the person.
- Vision's words say where the panel is, and only that part of the photo goes to the model.
- The model only copies what is printed, as text. Our own code turns that text into a figure, and drops a percentage, a figure with no unit and one out of range.
- If the model is unavailable, declines, is too slow or finds nothing, the parser's reading stands.
- The same words tell a label from food in a photo taken under Food. Asking the model what kind of photo it is failed often.

Checks before a number is offered:
- Energy per 100 g is above 0 and no more than 3,700 kJ, that of pure fat (confirmed in T2.2).
- Per serve agrees with per 100 g and the serving size, within 10%.
- If both kJ and Cal are printed, they agree within 5%.

A number that fails is shown as "Check this number" and must be confirmed or corrected before saving.

## Family sharing

### What crosses to CloudKit

| Record | Fields | Written by |
|---|---|---|
| Snapshot | format version, tracker's display name (up to 30 characters), family level | tracker |
| Cheer | family level it cheers | adult member |
| Share | members and their permission | tracker, through Apple's sharing |

Names typed for members stay on the tracker's phone. A cheer's sender comes from CloudKit's own record of who created it, matched to that list.

### Stopping leaks by inference
- **Family level** is one whole number: 0 to 3 for Seed to Flower, then 4 plus one for every three garden items. Item-by-item updates would show who hit their target, because 6 points take two near-target days or three others.
- Never sent: points, dates, reasons for growth, near-target days, milestones, the final celebration.
- The family's celebration is worked out on their own device: level went up, so "Sprig grew!". Habits and weight milestones look the same.
- Family sees "Alex's Sprig grew", with no date (D-3).
- **What remains:** CloudKit stamps records with a change time, and unusually fast growth could hint at a milestone. That comes with a character that grows on real progress. The owner accepted it in D-3.

### Roles
- The inviter picks Child or Adult. It is stored as the CloudKit permission on that person's share: Child is read only, Adult is read and write.
- A phone reads its role from that permission. CloudKit enforces it, so changing the app or its local data does not let a child's phone write. T6.1 confirms a member cannot raise their own permission.
- Missing or unreadable role means the child view.
- A phone with no goal of its own that accepts a Child invite shows only the child view, with no tabs. That stays after removal. A phone that already has a goal keeps its own tabs, so a mistaken role cannot lock an adult out of their data.
- **Both roles receive exactly the same data in version one.** A wrong role would only add the cheer button. If AC-36 goes ahead, adult details need a second share that children are never in. The role must never be used just to hide data already on the phone.
- Adults can write to the share, so the tracker's phone treats its own copy of Sprig as the truth and never reads the snapshot back.

### How it works
- Each tracker has one private CloudKit zone with one share. Two adults who both track have two separate shares.
- The app fetches when opened or brought to the front. There are no push notifications in version one.
- Removing someone removes them from the share. Their phone clears its copy at the next fetch. Nobody can recall what was already seen.

## Data stores and transactions

| Store | Holds | Protection |
|---|---|---|
| SwiftData, Application Support folder | Profile, goals, weigh-ins, meals, saved meals, days, growth, unit setting, member names, last Sprig seen for each family | iOS complete file protection. Included in the iPhone backup. |
| CloudKit private zone | The records above | Invited people only |

- SwiftData's own CloudKit sync must be **switched off explicitly**. Once the app has the iCloud capability, the default may turn sync on (**to verify** in T1.4) and would send health data to iCloud. T1.4 tests the setting.
- One transaction each: save meal (meal, day, growth, "needs publishing" mark), record weight (weigh-in, quarters, growth, mark), save goal (old goal closed, new goal), change or delete meal, add a missed meal (close past days, meal), log a saved meal (day, meal, when it was last used, growth), close past days.
- If the store cannot be opened, the app says so and stops. It never deletes or recreates the store.
- Later slices only add fields. A store from the previous slice must open with nothing lost.

## Events
Plain values passed in the app within one transaction. No event bus.

| Event | From | Used by |
|---|---|---|
| Day logged, Day near target | Food log | Sprig |
| Milestone reached | Goal | Sprig, celebration |
| Family level rose | Sprig | Family, which publishes when a network is available |

## Resilience

| Call | Time limit | Retry | Circuit breaker |
|---|---|---|---|
| On-device model | 10 s | None. The person retakes. | No, it is local |
| PCC | 15 s, and 20 s for both attempts together | None, because each try uses the person's quota | Yes: after the daily limit is reported, no calls until the next day |
| Vision text | 5 s | None | No, it is local |
| On-device model, for a label | 10 s, after the text | None. The parser's reading stands. | No, it is local |
| CloudKit fetch, publish, cheer, remove | 10 s | Up to 3 tries. Waits of about 1, 2 and 4 s with jitter, or Apple's requested wait if longer. Then at the next app open. | No, 3 tries per app open is the cap |
| CloudKit create invite | 10 s | None. The person taps again. | No |

- Retried calls are safe to repeat because each record has a fixed id.
- Liveness and readiness endpoints: n/a, the project serves no API.
- Failures never block logging. The family screen shows the last Sprig received.

## New acceptance criteria
Agreed by the owner on 29/12/2026 and added to `ux.md`.

- AC-37: On the Goal tab, a person can record their weight now with a standard picker. It shows the last weight and its date, and drives milestones. (D-2)
- AC-38: Tapping a meal on Today lets the person change or delete it. Sprig loses nothing. (D-2)
- AC-39: Every photo, label and CloudKit call ends within its time limit and leaves a usable screen.
- AC-40: Only calls that are safe to repeat are retried, at most three tries with jitter. PCC is not called again on a day its limit was reported.
- AC-41: A goal weight below the healthy range for the person's height cannot be saved, and the app suggests seeing a doctor. (D-4)
- AC-43: Settings has a "Require Face ID" switch, off by default. When it is on, opening the app, or returning after more than one minute away, needs Face ID or the iPhone passcode before any health data shows. The app switcher never shows health data while it is on. The switch cannot be turned on if the iPhone has no passcode. (Asked for by the owner on 29/12/2026.)
- AC-52: Today and the Goal tab have a gear button, "Settings", at the top right whatever the tab shows. It opens a Settings page with the "Show energy in kJ" and "Require Face ID" switches, and "Done" returns to the same tab. The switches are nowhere else. (Asked for by the owner on 30/12/2026.)
- AC-53: Logging a food by search, by typing or from a recent meal offers "Save meal" and, below it, "Add another food". A meal of one food takes no more taps than before. (Asked for by the owner on 31/12/2026.)
- AC-54: "Add another food" opens "Your meal": each food with its amount and energy and a remove button, the ways to add another, the meal type, and a total equal to the sum of the foods. A food added from there has "Add to meal". Nothing is stored before "Save meal", and cancelling with foods listed asks first. (Asked for by the owner on 31/12/2026.)
- AC-55: Every meal is Breakfast, Lunch, Dinner or Snack, filled in from the time: Breakfast from 4 am, Lunch from 11 am to 3 pm, Dinner from 5 pm to 9 pm, and Snack at any other time or when that meal is already logged that day. The person can change it, and a type they chose is never replaced. (Asked for by the owner on 31/12/2026.)
- AC-56: Today shows each meal's type with its foods below. Tapping a meal opens it, to change its type, add, change or remove foods, or delete it. A meal saved before this keeps its name and energy and shows as one food. (Asked for by the owner on 31/12/2026.)
- AC-57: A label result asks for a name for the food. Left blank, it is saved as "Packaged food". It offers "Add another food" as in AC-53. (Asked for by the owner on 31/12/2026.)
- AC-42: What the family sees never says whether growth came from logging, a target or weight, and carries no date. (D-3)

Three smaller gaps are filled with standard controls:
- "Your name" on the first invite sheet, for "Alex's Sprig".
- A kJ switch in Settings.
- A form with a name and calories behind "Type it in".

## How to run it
- **Boot:** `bash scripts/app-test.sh` builds the app and runs it in an iPhone simulator. It needs a Mac with Xcode 27, or the App tests workflow, which is started by hand.
- **Flow:** open the app, tap Log a meal, tap Type it in, enter "Toast" and 250 Cal, tap Save meal. Today shows 250 Cal, Toast and Sprig.
- **Proof:** `dist/proof/s1-today.png`, uploaded by the App tests workflow as the artifact `proof`.

## Commands
Proposed for the Project section of `CLAUDE.md`, which the owner updates.

| Line | Command | Runs on |
|---|---|---|
| Test | `swift test --package-path Domain` | Linux or Mac |
| App tests | `bash scripts/app-test.sh` (wraps `xcodebuild test`) | Mac only |
| Lint | `swift format lint --strict --recursive Domain App FamilyCloud` | Linux or Mac |

- Warnings are treated as errors in both builds.
- `swift format` should come with the Swift toolchain, so there is nothing to install (**to verify** in T1.1).
- Whether cloud build sessions can install Swift has not been checked. If not, domain tests run in CI on Linux.
- Property tests use a small seeded random generator (about 10 lines) inside Swift Testing. Each runs 500 cases and prints the seed on failure. This avoids an unverified dependency, at the cost of no automatic shrinking of failing cases.

## CI and deployment
- New `.github/workflows/ci.yml` with two jobs: **domain** (Linux: lint, tests), **security** (gitleaks, hidden characters, Semgrep). `docs/security-checks.md` describes a `ci.yml`, but the repository does not have one yet.
- The existing dependency check does not read Swift packages. CI therefore fails on any remote package in a `Package.swift` or the Xcode project.
- Pull request jobs get a read-only token and no secrets, because the repository is public.
- To the phone: from Xcode on the owner's Mac at first, then TestFlight once enrolled. No signing key goes into GitHub.
- Real meal photos, weights and family names never go into the repository.

## Cost

| Item | Cost | Source |
|---|---|---|
| Apple Developer Program | 99 USD a year | `research.md`, Cost |
| CloudKit | No charge expected: up to 1 PB per app with membership | `research.md`, Cost |
| PCC | No API cost for eligible developers | `research.md`, Photo analysis |
| CI | Free while the repository is public. If private, macOS is 0.062 USD a minute beyond any allowance. | `research.md`, Cost |
| Food table | No charge: CC BY 4.0 | `research.md`, Food data |
| Dietitian check before public release | unknown | |

## Only the owner can do these

| | Job | Blocks |
|---|---|---|
| O-1 | Turn on the Actions policy for `check.yml`, make checks required, and merge CI changes | S1 |
| O-2 | Install the app on your iPhone from Xcode | T2.1, and logging real meals |
| O-3 | Weigh a meal now and then and compare it with the photo's estimate. Keep the photos off GitHub. | Nothing. It is done as you go. |
| O-4 | Enrol in the Apple Developer Program (done, 29/12/2026) | O-5, O-6, O-8, all of S6 |
| O-5 | Join the Small Business Program (applied 29/12/2026) | O-6 |
| O-6 | Request the PCC entitlement | T5.1 and T5.6. The rest of S5 works without it. |
| O-7 | Lend a second iPhone with a child's Apple Account for a short test | T6.1, and so the rest of S6 |
| O-8 | Set up TestFlight | Family members trying S6 |
| O-9 | Ask App Review whether calorie and weight data may go through iCloud, and whether the iPhone's own backup counts | AC-36 and public release |
| O-10 | Dietitian check, privacy policy and store listing that does not target children | Public release |

Request O-6 early, because Apple's approval times are unknown.

## Slices and tasks
Spikes answer a question and write findings to `research.md`. Their code is not shipped.

### S1 Walking skeleton
Try it: type in a meal and see it on Today with Sprig.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T1.1 | Spike: CI runner check | S1 | AC-34 | `.github/workflows/runner-check.yml`, `docs/plan/research.md` | 60 | n/a: no logic, only checks for Xcode 27, an iPhone simulator and swift format |
| T1.2 | Project and CI | S1 | AC-34 | `.github/workflows/ci.yml`, `Domain/Package.swift`, `App/ChillyBin.xcodeproj/project.pbxproj`, `App/ChillyBin/ChillyBinApp.swift`, `scripts/app-test.sh`, `scripts/check-no-remote-packages.sh`, `.gitignore` | 390 | n/a: configuration only |
| T1.3 | Energy, meals and dates | S1 | AC-9, AC-35 | `Domain/Sources/Tracking/Energy.swift`, `Domain/Sources/Tracking/Meal.swift`, `Domain/Sources/Tracking/LocalDay.swift`, `Domain/Sources/TestSupport/SeededGenerator.swift`, `Domain/Tests/TrackingTests/EnergyTests.swift` | 300 | Whole Cal to kJ and back is unchanged; a day's total equals the sum of its meals in any order; parsing typed numbers never crashes on any text |
| T1.4 | Phone store | S1 | AC-31, AC-32 | `Domain/Sources/Tracking/TrackerStore.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/SwiftDataStoreTests.swift` | 320 | What is saved is what is read back after reopening; a failed commit changes nothing; CloudKit sync is off; the store is not excluded from backup |
| T1.5 | Today and typed meal | S1 | AC-9, AC-31, AC-33, AC-35 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Theme.swift`, `App/Tests/UI/TypedMealFlowTests.swift`, `App/Tests/ThemeTests.swift` | 380 | Every text and background colour pair is at least 4.5:1. The flow test writes the proof screenshot. |

If T1.1 finds no Xcode 27 on GitHub's runners, stop and tell the owner. The fallback is running the app tests on the owner's Mac.
S1 is reviewed per task, because it sets up CI.

### S2 Goals
Try it: set a goal in under two minutes and see calories against your target.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T2.1 | Real iPhone checks | S2 | AC-32, AC-43 | `docs/plan/research.md` | 60 | n/a: checks by hand on the owner's phone |
| T2.2 | Check the health numbers | S2 | AC-4, AC-5, AC-41 | `docs/plan/research.md` | 40 | n/a: sources only, for every figure marked to verify against T2.2 |
| T2.3 | Target calculator | S2 | AC-4, AC-5 | `Domain/Sources/Tracking/Rules.swift`, `Domain/Sources/Tracking/TargetCalculator.swift`, `Domain/Tests/TrackingTests/TargetCalculatorTests.swift` | 260 | Never below 1,200 for any valid person; more activity never lowers it; a lose target is never above a gain target for the same person |
| T2.4 | Goal rules | S2 | AC-2, AC-3, AC-5, AC-41 | `Domain/Sources/Tracking/Goal.swift`, `Domain/Tests/TrackingTests/GoalTests.swift` | 280 | Only listed moves are possible; equal weights, age under 18 and any target below 1,200 are always refused |
| T2.5 | About you screen | S2 | AC-1, AC-2, AC-7, AC-33 | `App/ChillyBin/Screens/AboutYouScreen.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/UI/AboutYouTests.swift` | 340 | n/a: screen only, rules tested in T2.4 |
| T2.6 | Goal screen | S2 | AC-3, AC-4, AC-5, AC-6, AC-7, AC-33 | `App/ChillyBin/Screens/GoalScreen.swift`, `App/Tests/UI/GoalFlowTests.swift` | 340 | n/a: screen only. The flow test writes a screenshot. |
| T2.7 | Today against target, and kJ | S2 | AC-8, AC-19, AC-34 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `Domain/Sources/Tracking/Energy.swift`, `App/Tests/UI/TodayTests.swift` | 300 | Changing unit never changes stored energy |
| T2.8 | Change or delete a meal | S2 | AC-38 | `Domain/Sources/Tracking/EditMeal.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `Domain/Tests/TrackingTests/EditMealTests.swift` | 260 | Only the chosen meal changes; deleting asks first; the total always equals what is left |
| T2.9 | Face ID lock | S2 | AC-33, AC-43 | `Domain/Sources/Tracking/AppLock.swift`, `App/ChillyBin/Adapters/FaceIDUnlock.swift`, `App/ChillyBin/Screens/LockScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `Domain/Tests/TrackingTests/AppLockTests.swift` | 300 | Only a successful check moves Locked to Unlocked; with the switch on, any time away over one minute, or a clock moved backwards, locks |

T2.1 is file protection, Face ID, the camera and real labels on the owner's own iPhone. It comes before any real meal is logged. It does not hold up S5 or S6.
The owner times AC-7 on the phone.
S2 is reviewed per task, because T2.8 deletes a person's data and T2.9 guards access to it.

### S7 Food list
Built after S2 and before S3. Try it: search for toast, pick two slices and save it, with no network.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T7.1 | Food data | S7 | AC-12, AC-46, AC-50 | `docs/plan/research.md`, `scripts/build-food-table.py`, `Domain/Sources/Tracking/FoodTable.swift`, `Domain/Sources/Tracking/Resources/foods.json`, `Domain/Package.swift`, `Domain/Tests/TrackingTests/FoodTableTests.swift` | 390 | Every row has a unique name, energy between 0 and 3,700 kJ per 100 g, and at least one serve above 0 g |
| T7.2 | Food search and serves | S7 | AC-45, AC-47, AC-48 | `Domain/Sources/Tracking/FoodSearch.swift`, `Domain/Sources/Tracking/Serve.swift`, `Domain/Tests/TrackingTests/FoodSearchTests.swift` | 300 | A food is always found by its own full name; adding letters never adds matches; more serves or grams never means less energy; no typed text crashes it |
| T7.3 | Find a food screens | S7 | AC-33, AC-44, AC-45, AC-46, AC-47, AC-48, AC-49, AC-50 | `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/FoodServeScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/Tests/UI/FindFoodFlowTests.swift` | 390 | n/a: screens only, rules tested in T7.2. The flow test writes a screenshot. |

T7.1 checks the licence first, word for word, and stops if it does not allow use in an app that will be sold. The source file's address and checksum are recorded.
S7 is reviewed per task, because it brings in outside data.

### S3 Sprig grows
Try it: log for two days and watch Sprig sprout. Record a weight and celebrate a milestone.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T3.1 | Growth rules | S3 | AC-20, AC-22, AC-23, AC-26 | `Domain/Sources/Tracking/Growth.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/GrowthTests.swift` | 300 | Points, stage and items never go down for any run of events; a milestone always moves up a stage or adds three items; every play action uses something Sprig has |
| T3.2 | Day points | S3 | AC-20, AC-22, AC-23 | `Domain/Sources/Tracking/DayLedger.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Tests/TrackingTests/DayLedgerTests.swift`, `App/Tests/SwiftDataStoreTests.swift` | 340 | A date earns each award at most once, in any order and with any clock change; an over-target day still earns 2; a store from S2 opens with every meal |
| T3.3 | Sprig drawings | S3 | AC-8, AC-22, AC-26 | `App/ChillyBin/Assets.xcassets/Sprig`, `App/ChillyBin/Screens/SprigView.swift`, `App/Tests/SprigViewTests.swift` | 380 | Every stage and any number of garden items has a drawing |
| T3.4 | Weigh-ins and milestones | S3 | AC-21, AC-23, AC-37 | `Domain/Sources/Tracking/WeighIn.swift`, `Domain/Sources/Tracking/Goal.swift`, `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Tests/TrackingTests/WeighInTests.swift` | 320 | Each quarter counts once per goal whatever the weight does; losing and gaining mirror each other; weigh-in and growth save together or not at all |
| T3.5 | Record weight | S3 | AC-33, AC-37 | `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/Screens/WeighInSheet.swift`, `App/Tests/UI/WeighInTests.swift` | 240 | n/a: screen only, rules tested in T3.4 |
| T3.6 | Celebrations | S3 | AC-21, AC-22, AC-23, AC-33 | `App/ChillyBin/Screens/CelebrationScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/CelebrationTests.swift` | 300 | n/a: screen only. The flow test writes a screenshot. |
| T3.7 | Log a meal options | S3 | AC-33, AC-44, AC-51 | `Domain/Sources/Tracking/RecentMeals.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `Domain/Tests/TrackingTests/RecentMealsTests.swift`, `App/Tests/UI/FindFoodFlowTests.swift` | 340 | Never more than five, no two alike, newest first, and each is a meal that was logged. The flow test writes a screenshot. |

Review: S3 once per slice, the tasks share one set of growth rules and none touches access, CI, deletion or outside accounts

### S8 Settings page

Built after S3 and before S4, asked for by the owner on 30/12/2026. Try it: tap the gear on Today, turn on kJ and see Today change.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T8.1 | Settings page | S8 | AC-19, AC-33, AC-43, AC-52 | `App/ChillyBin/Screens/SettingsScreen.swift`, `App/ChillyBin/Screens/SettingsCard.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/GoalScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/SettingsTests.swift` | 280 | n/a: screen only, the switches keep their rules. The flow test writes a screenshot. |

### S9 Meals with several foods

Built after T4.1 and T4.3 and before the rest of S4, asked for by the owner on 31/12/2026. Try it: before 11 am, log toast and a banana as one meal and see "Breakfast" on Today.

- A meal holds its type and 1 to 30 foods. A food is a name, an amount in words and its energy, all fixed when it is added. The meal's energy is the sum of its foods.
- The type is worked out once, when the meal is started, by `MealType` from the clock and that day's meals.
- The store gets a new schema version. An earlier meal becomes one food with its old name and energy, and its type comes from the time it was logged.
- The draft of a photo or label (T4.2) ends by giving foods to the meal being built, so there is one way to save.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T9.1 | Meal types and foods | S9 | AC-54, AC-55 | `Domain/Sources/Tracking/MealType.swift`, `Domain/Sources/Tracking/MealFood.swift`, `Domain/Sources/Tracking/Meal.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/MealTypeTests.swift` | 360 | A meal's energy always equals the sum of its foods; every time of day gives exactly one type; a type already logged that day is never filled in again, except Snack |
| T9.2 | Building and changing a meal | S9 | AC-38, AC-51, AC-53, AC-54, AC-55, AC-56 | `Domain/Sources/Tracking/MealBuilder.swift`, `Domain/Sources/Tracking/EditMeal.swift`, `Domain/Sources/Tracking/RecentMeals.swift`, `Domain/Tests/TrackingTests/MealBuilderTests.swift` | 380 | After any run of adding, changing and removing foods the total equals what is left; a chosen type is never replaced; saving twice saves one meal |
| T9.3 | Store meals with foods | S9 | AC-32, AC-56 | `App/ChillyBin/Adapters/SwiftDataStore.swift`, `Domain/Sources/Tracking/TrackerStore.swift`, `Domain/Sources/TestSupport/TrackerStoreContract.swift`, `App/Tests/SwiftDataStoreTests.swift` | 380 | What is saved is what is read back; a store from S8 opens with every meal, name and energy unchanged |
| T9.4 | Your meal screen | S9 | AC-33, AC-53, AC-54, AC-55 | `App/ChillyBin/Screens/YourMealScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/Screens/FindFoodScreen.swift`, `App/ChillyBin/Screens/FoodServeScreen.swift`, `App/ChillyBin/Screens/TypeMealScreen.swift`, `App/Tests/UI/YourMealTests.swift` | 390 | n/a: screens only, rules tested in T9.2. The flow test writes a screenshot. |
| T9.5 | Today and changing a meal | S9 | AC-33, AC-38, AC-56 | `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/Tests/UI/TodayTests.swift` | 320 | n/a: screens only, rules tested in T9.2. The flow test writes a screenshot. |

S9 is reviewed per task, because it changes stored health data.

### S4 Labels
Try it: photograph a food label and save the meal, with no network.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T4.1 | Label parser and checks | S4 | AC-17 | `Domain/Sources/Tracking/LabelParser.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/LabelParserTests.swift` | 380 | Never crashes on any text; a generated label reads back to its own numbers; a number that fails a check is never offered as confirmed |
| T4.2 | Draft states | S4 | AC-14, AC-16 | `Domain/Sources/Tracking/MealDraft.swift`, `Domain/Tests/TrackingTests/MealDraftTests.swift` | 260 | Only Saved produces a meal; late answers to a discarded draft change nothing; only listed moves are possible |
| T4.3 | Label text reader | S4 | AC-17, AC-18, AC-39 | `App/ChillyBin/Adapters/VisionLabelReader.swift`, `Domain/Sources/FamilySharing/TimeLimit.swift`, `App/Tests/VisionLabelReaderTests.swift` | 220 | Every call ends by its time limit |
| T4.4 | Camera and capture screen | S4 | AC-10, AC-33, AC-44 | `App/ChillyBin/Adapters/CameraPhotoSource.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/Tests/UI/CaptureTests.swift` | 360 | n/a: camera and screen only. With camera access refused, Type it in still works. |
| T4.5 | Label result screen | S4 | AC-14, AC-16, AC-17, AC-33, AC-57 | `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/Tests/UI/LabelFlowTests.swift` | 340 | n/a: screen only. The flow test writes a screenshot. |

The Food side of the capture switch appears in S5, which completes AC-10.
S4 is reviewed per task, because it asks for camera permission.

### S5 Food photos
Try it: photograph dinner, fix a portion and save it.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T5.1 | Spike: photos on PCC | S5 | AC-18 | `Spikes/PhotoAccuracy`, `docs/plan/research.md` | 120 | n/a: throwaway. Does PCC accept images, and is it better on a few of the owner's meals? |
| T5.3 | Match foods and portions | S5 | AC-12, AC-13, AC-59 | `Domain/Sources/Tracking/FoodMatcher.swift`, `Domain/Sources/Tracking/PhotoMeal.swift`, `Domain/Tests/TrackingTests/FoodMatcherTests.swift`, `Domain/Tests/TrackingTests/PhotoMealTests.swift` | 380 | Total equals the sum of items after any edits; a bigger portion never has less energy; any model answer is cut to the limits without crashing; a food not in the list is never saved |
| T5.4 | On-device recogniser | S5 | AC-18, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/Tests/FoodRecogniserTests.swift` | 260 | Every call ends by its time limit |
| T5.5 | Camera switch and photo result | S5 | AC-10, AC-11, AC-12, AC-13, AC-14, AC-15, AC-16, AC-33, AC-44, AC-58 | `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 390 | n/a: screen only. The flow test checks four taps and writes a screenshot. |
| T5.7 | Fix one food of a photo | S5 | AC-13, AC-33, AC-58, AC-59 | `App/ChillyBin/Screens/PhotoFoodScreen.swift`, `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 300 | n/a: screen only. The flow test writes a screenshot. |
| T5.6 | PCC and daily limit | S5 | AC-16, AC-18, AC-39, AC-40, AC-60 | `App/ChillyBin/Adapters/PCCFoodRecogniser.swift`, `Domain/Sources/Tracking/RecogniserPolicy.swift`, `Domain/Tests/TrackingTests/RecogniserPolicyTests.swift` | 320 | PCC is never called before the on-device model, more than once per photo, or again on a day its limit was reported |

The food table comes from T7.1. Build order: T5.3, T5.4, T5.5, T5.7, then a pull request. The model may not run in the simulator, so screen tests use a scripted answer, and recognising real food is tried on the owner's iPhone.
T5.1 and T5.6 wait for the PCC entitlement (O-6) and come in their own pull request, without holding up S6. T5.6 goes ahead only if T5.1 shows PCC accepts images. Otherwise photos stay on-device and the owner is told. The owner times AC-11 on the phone.
S5 is reviewed per task, because it sends photos outside the phone and uses an entitlement.

### S10 Apple's AI for labels
Try it: photograph a can under Food or Label and check the figure it offers.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T10.1 | Panel and AI answer checks | S10 | AC-65, AC-67 | `Domain/Sources/Tracking/LabelAnswer.swift`, `Domain/Sources/Tracking/LabelParser.swift`, `Domain/Sources/Tracking/LabelCrop.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/LabelAnswerTests.swift`, `Domain/Tests/TrackingTests/LabelCropTests.swift` | 380 | Any answer text never crashes and never gives a figure out of range or one that needs no checking; a percentage or a figure with no unit never gives one; a printed figure reads back to itself; the panel's crop is always inside the picture and round every panel word |
| T10.2 | Ask the AI when unsure | S10 | AC-64, AC-65, AC-66, AC-67 | `Domain/Sources/Tracking/LabelAsker.swift`, `Domain/Sources/Tracking/LabelKeeper.swift`, `Domain/Sources/Tracking/MealDraft.swift`, `Domain/Tests/TrackingTests/LabelKeeperTests.swift` | 360 | A sure reading never asks the AI; an AI figure is never given before it is confirmed or corrected; any failure of the AI leaves the phone's own reading; an answer for an earlier photo changes nothing |
| T10.3 | On-device label AI | S10 | AC-65, AC-66, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceLabelAsker.swift`, `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/LabelAskerTests.swift` | 340 | Every call ends by its time limit |
| T10.4 | Labels from either setting | S10 | AC-33, AC-64, AC-65, AC-66, AC-67 | `App/ChillyBin/Screens/CaptureScreen.swift`, `App/ChillyBin/Screens/LabelResultScreen.swift`, `App/ChillyBin/ScriptedCamera.swift`, `App/Tests/UI/LabelFlowTests.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 340 | n/a: screens only, rules tested in T10.2. The flow test writes a screenshot. |

The model may not run in the simulator, so screen tests use a scripted answer, and reading a real label is tried on the owner's iPhone. Photos of the owner's own packets are never committed.
S10 is reviewed per task, because a wrong figure from the model would end up in health data.

### S11 Naming foods in two steps
Try it: photograph a slice of cake and tap another of its choices.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T11.1 | Lists for vague names | S11 | AC-62, AC-69 | `Domain/Sources/Tracking/Resources/everyday-foods.txt`, `Domain/Sources/Tracking/Resources/food-kinds.txt`, `Domain/Sources/Tracking/FoodKinds.swift`, `Domain/Sources/Tracking/FoodMatcher.swift`, `Domain/Tests/TrackingTests/FoodKindsTests.swift`, `Domain/Tests/TrackingTests/EverydayFoodsTests.swift` | 360 | Every choice is a name in the everyday list; amounts and filler around a vague name never change its list; a name that says which food it is never gets a list |
| T11.2 | Name a dish whole | S11 | AC-68 | `Domain/Sources/Tracking/Resources/dishes.txt`, `Domain/Sources/Tracking/Dishes.swift`, `Domain/Sources/Tracking/FoodRecogniser.swift`, `Domain/Tests/TrackingTests/DishesTests.swift` | 280 | A food that is not one of the dish's parts is never dropped; a name that is not a listed dish changes nothing; the list is never longer than before |
| T11.3 | Ask again and keep the choices | S11 | AC-69, AC-70 | `Domain/Sources/Tracking/FoodChooser.swift`, `Domain/Sources/Tracking/PhotoKeeper.swift`, `Domain/Sources/Tracking/PhotoMeal.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/PhotoKeeperTests.swift`, `Domain/Tests/TrackingTests/PhotoMealTests.swift` | 390 | Only names on the list are ever used; any failure leaves the first answer; never more than two questions a photo; the total equals the sum of the foods after any choice; an answer for an earlier photo changes nothing |
| T11.4 | On-device wording and choice | S11 | AC-68, AC-69, AC-70, AC-31, AC-39 | `App/ChillyBin/Adapters/OnDeviceFoodRecogniser.swift`, `App/ChillyBin/Adapters/OnDeviceFoodChooser.swift`, `App/Tests/FoodRecogniserTests.swift`, `App/Tests/FoodChooserTests.swift` | 300 | Every call ends by its time limit |
| T11.5 | Show the other choices | S11 | AC-33, AC-69, AC-70, AC-71 | `App/ChillyBin/Screens/PhotoResultScreen.swift`, `App/ChillyBin/Screens/CaptureScreen.swift`, `App/ChillyBin/ScriptedCamera.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/PhotoFlowTests.swift` | 300 | n/a: screen only, rules tested in T11.3. The flow test writes a screenshot. |

The wording and the lists were chosen by trying them on photos (`research.md`), so changing either needs trying again. Screen tests use a scripted answer. The built app is checked on photos it was not chosen with, and timed on the owner's iPhone. Photos are never committed.
S11 is reviewed per task, because a wrong food from the model would end up in health data.

### S12 History and saved meals
Try it: open yesterday, add a missed snack, save a breakfast to my meals and add it today in one tap.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T12.1 | Look back | S12 | AC-72, AC-73, AC-74 | `Domain/Sources/Tracking/History.swift`, `Domain/Sources/Tracking/LocalDay.swift`, `Domain/Sources/Tracking/Rules.swift`, `Domain/Tests/TrackingTests/HistoryTests.swift`, `Domain/Tests/TrackingTests/LocalDayTests.swift` | 340 | Every readable meal of an earlier day is counted in exactly one day; day totals add up to the meals; the average lies between the lowest and highest logged day; a day moved back and forward is the same day; weekdays repeat every seven days |
| T12.2 | Missed meals | S12 | AC-75, AC-77 | `Domain/Sources/Tracking/MealBuilder.swift`, `Domain/Sources/Tracking/MealType.swift`, `Domain/Sources/Tracking/TodayLog.swift`, `Domain/Tests/TrackingTests/MissedMealTests.swift`, `Domain/Tests/TrackingTests/MealBuilderTests.swift` | 300 | A meal added to an earlier day never changes growth or what that day has earned, in any order with other changes; it changes no other day |
| T12.3 | Saved meals | S12 | AC-76, AC-77, AC-78, AC-79, AC-80 | `Domain/Sources/Tracking/SavedMeal.swift`, `Domain/Sources/Tracking/TrackerStore.swift`, `Domain/Sources/Tracking/TodayLog.swift`, `Domain/Sources/TestSupport/InMemoryTrackerStore.swift`, `Domain/Tests/TrackingTests/SavedMealTests.swift` | 390 | A saved meal survives keeping and reading unchanged; changing or removing it never changes a logged meal; the latest used is always first; using one logs exactly its foods |
| T12.4 | Keep saved meals on the phone | S12 | AC-79, AC-80 | `App/ChillyBin/Adapters/SwiftDataStore.swift`, `App/Tests/SwiftDataStoreTests.swift` | 300 | n/a: the same changes as T12.3 against the real store. A store from S9 opens with everything in it |
| T12.5 | History and day screens | S12 | AC-33, AC-72, AC-73, AC-74 | `App/ChillyBin/Screens/HistoryScreen.swift`, `App/ChillyBin/Screens/DayScreen.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/HistoryTests.swift` | 390 | n/a: screen only, rules tested in T12.1. The flow test writes a screenshot. |
| T12.6 | Add a missed meal | S12 | AC-33, AC-75, AC-77 | `App/ChillyBin/Screens/DayScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/MissedMealTests.swift` | 320 | n/a: screen only, rules tested in T12.2. The flow test writes a screenshot. |
| T12.7 | Save a meal and add it in a tap | S12 | AC-33, AC-76, AC-78, AC-79 | `App/ChillyBin/Screens/SavedMealScreens.swift`, `App/ChillyBin/Screens/EditMealScreen.swift`, `App/ChillyBin/Screens/LogMealSheet.swift`, `App/ChillyBin/TodayModel.swift`, `App/Tests/UI/SavedMealTests.swift` | 390 | n/a: screen only, rules tested in T12.3. The flow test writes a screenshot. |

- Targets of earlier days are not kept, so every day is shown against the target now in force.
- A missed meal is saved without a "first meal" event, after every earlier day is closed in the same transaction, so nothing it does can reach Sprig.
- Its time is when it was logged. Its type starts as the first of breakfast, lunch and dinner that the day lacks, else a snack.
- A saved meal is a copy of a meal's foods under a name. It has no link to the meals logged from it.
S12 is reviewed per task, because T12.3 and T12.4 change how health data is stored.

### S6 Family
Try it: invite your family, let the kids play with Sprig and get a cheer.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T6.1 | Spike: child accepts a share | S6 | AC-24, AC-29 | `Spikes/FamilyShare`, `docs/plan/research.md` | 250 | n/a: throwaway, on real phones. Can a child's Apple Account accept? Can a single-use link carry the role? Can a member raise their own permission? |
| T6.2 | What the family receives | S6 | AC-25, AC-27, AC-42 | `Domain/Sources/FamilySharing/FamilySnapshot.swift`, `Domain/Sources/Tracking/FamilySnapshot+Growth.swift`, `Domain/Tests/FamilySharingTests/FamilySnapshotTests.swift` | 240 | Encodes and decodes unchanged; only version, name and level are ever present; level never goes down as Sprig grows; any two trackers at the same level and name send identical data |
| T6.3 | Roles and members | S6 | AC-24, AC-29 | `Domain/Sources/FamilySharing/Role.swift`, `Domain/Sources/FamilySharing/Member.swift`, `Domain/Tests/FamilySharingTests/MemberTests.swift` | 260 | Any unknown permission gives Child; only listed moves are possible; Removed is reached only after confirmation |
| T6.4 | Publish and fetch | S6 | AC-25, AC-30, AC-31, AC-39, AC-40 | `FamilyCloud/Package.swift`, `FamilyCloud/Sources/FamilyCloud/CloudKitFamilyShare.swift`, `Domain/Sources/FamilySharing/RetryPolicy.swift`, `FamilyCloud/Tests/FamilyCloudTests/RecordMappingTests.swift`, `App/ChillyBin.xcodeproj/project.pbxproj` | 390 | Record keys are exactly the allowed list; never more than 3 tries; waits stay within the cap; every call ends by its time limit |
| T6.5 | Invite and remove | S6 | AC-29, AC-34, AC-39 | `FamilyCloud/Sources/FamilyCloud/CloudKitInvites.swift`, `App/ChillyBin/Screens/FamilyScreen.swift`, `App/ChillyBin/Screens/InviteSheet.swift`, `App/Tests/UI/InviteTests.swift` | 390 | A failed remove never shows as removed |
| T6.6 | Child view | S6 | AC-24, AC-26, AC-33, AC-42 | `App/ChillyBin/Screens/ChildScreen.swift`, `App/ChillyBin/ChillyBinApp.swift`, `App/Tests/UI/ChildViewTests.swift` | 340 | No text in the child view contains a word from the calorie, food, weight or goal list, at any level |
| T6.7 | Adult view and cheers | S6 | AC-27, AC-28, AC-30, AC-33, AC-42 | `App/ChillyBin/Screens/FamilyMemberScreen.swift`, `FamilyCloud/Sources/FamilyCloud/CloudKitCheers.swift`, `App/ChillyBin/Screens/TodayScreen.swift`, `App/Tests/UI/CheerTests.swift` | 390 | At most one cheer per adult per level; "Cheer sent" shows only after CloudKit confirms |

Tests use the in-memory share, never a real iCloud account. After T6.7 the owner checks invite, cheer and remove on two real phones.
If a child's account cannot accept a share, stop after T6.1. The likely fallback is a child view opened on a parent's phone.
S6 is reviewed per task, because it covers roles, access and real accounts.

### Criteria that span slices
- AC-33 and AC-35 apply to every screen as it is built.
- AC-34 completes in S6 with the Family tab. AC-10 completes in S5.
- AC-31 is checked again in S5 and S6 with the network off.
- The restore half of AC-32 is an owner check on a real phone before public release.
- AC-36 is deferred by the owner until Apple answers O-9.

## Left out, not needed yet
- Our own server or accounts: Apple's services cover version one.
- CKSyncEngine: a tracker publishes one small record.
- Push notifications and weigh-in reminders: no criterion asks for them.
- Stored meal photos: no agreed screen shows them.
- Weight charts and history: no criterion asks for them.
- Apple Health: no criterion asks for it.
- Third-party packages, including for property tests.
- An abstraction for other AI providers: Apple only, by decision.
- Payments: the owner will charge later, and nothing here prevents it.
- AC-36 adult sharing: its second share is described above, not built.

## Decisions
Answered by the owner on 29/12/2026.

| | Question | Answer |
|---|---|---|
| D-1 | Where should calories in a food photo come from? | A food table on the phone |
| D-2 | Add recording weight later, and changing or deleting a meal? | Both |
| D-3 | What should family see at a weight milestone? | "Alex's Sprig grew", with no date or reason. This accepts that very fast growth could hint at a milestone. |
| D-4 | Refuse a goal weight below the healthy range for the person's height? | Yes, and suggest a doctor |
| D-5 | Is there a Mac that runs Xcode 27? | Yes. The owner installs test versions from it, and no signing key goes into GitHub. |
| D-6 | Should Face ID be able to open the app? | Yes, as a switch |
| D-7 | When should a searchable food list be added? | Right after goals (30/12/2026) |
| D-8 | Which activity levels should the suggested target use? | Official Australian figures (30/12/2026) |

No questions are open.
