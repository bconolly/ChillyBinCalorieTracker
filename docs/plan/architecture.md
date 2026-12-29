# Architecture

Written 29/12/2026 from `intent.md`, `ux.md` and `research.md`. Apple limits and prices come from `research.md`. Anything marked **to verify** is from memory, and the named task checks it before code relies on it.

## In short
- One native Swift app with no server of ours. Two Apple services: Private Cloud Compute (PCC) for some photos, and CloudKit for the family's Sprig.
- Health data lives in one store on the phone. The code that talks to CloudKit is built separately and cannot see health types.
- The family receives two things about a tracker: a name and one growth number.
- Rules and numbers sit in a plain Swift package that is tested without a simulator.
- No third-party packages.
- Six slices. S1 is: launch, type in a meal, see it on Today with Sprig.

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
| `FoodRecogniser` | image to proposed foods and grams | on-device model, and PCC | scripted answers |
| `LabelTextReader` | image to lines of text | Vision | scripted lines |
| `FamilyShare` | publish, fetch, invite, remove, cheer | CloudKit | in memory |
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
- Resting energy (Mifflin-St Jeor): `10 x kg + 6.25 x cm - 5 x age`, then `+5` for male or `-161` for female. **To verify** in T2.2.
- Multiplied by activity: 1.2 sedentary, 1.375 light, 1.55 moderate, 1.725 very active. **To verify** in T2.2.
- To lose: minus 500 Cal a day. That sits in the 480 to 960 range Australian guidance calls modest (`research.md`). The exact figure is a choice, **to verify** in T2.2.
- To gain: plus 300 Cal a day. **To verify** in T2.2.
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
- The celebration headline says "A quarter of the way", "Halfway", "Three quarters" or "You reached your goal". The mockup's "5 kg down!" does not match quarters of its 8 kg goal.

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
| Logged | a later date is seen, total near target | Closed, +1 |
| Logged | a later date is seen, total not near target, or no target | Closed |

End state: Closed. Changing the phone's clock cannot earn a date's points twice.

**Goal**

| State | Event | Next |
|---|---|---|
| None | save goal | Active (0 quarters) |
| Active (q) | weigh-in passes a higher quarter, below 4 | Active (higher q) |
| Active (q) | weigh-in reaches the goal weight | Reached |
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

## Photos to calories

**Recommendation: the model names the foods and estimates grams, and a food table on the phone supplies the energy.**

| | Food table on the phone (recommended) | Model estimates calories |
|---|---|---|
| For | Each figure can be traced. The same food always gives the same number. Portion changes are plain arithmetic. | Copes with any dish. No data to bundle or license. |
| Against | Mixed dishes match poorly. Needs a licence and a list to maintain. | Cannot be explained or checked. May vary between photos of the same meal. |

- Portion size is likely to be the larger error either way, so correcting a portion must be quick.
- Proposed source: the FSANZ Australian food composition data. **Licence to verify** in T5.2. Start with about 300 common foods, not the full set.
- A food not in the table appears with its calories blank. The person types them or removes the item before saving.
- T2.1 tests both ways on 20 weighed meals. The table stays unless the model's median error is at least 10 percentage points lower. If the better of the two is over 40%, work on photos stops and the owner decides. For scale, the best 2024 models were off by about 36%.

**Order of attempts**
1. On-device model.
2. PCC, only if the first finds nothing or finds a food not in the table, and PCC is available.
3. "Type it in" or "Retake photo".

| PCC state | What the person sees |
|---|---|
| Available | Nothing extra |
| Daily limit reached | A line on the capture screen, not an alert: "Apple's photo limit is reached for today. You can still type meals in." On-device analysis continues, and PCC is not called again that day. |
| No network | On-device only |
| Not entitled or not supported | On-device only |

The model's answer is untrusted: at most 12 foods, names up to 40 characters, 1 to 2,000 g each, no tools, plain text only. Photos are never stored, on the phone or elsewhere. A saved meal is names, portions and energy.

## Reading labels

**Recommendation: Vision reads the text on the phone, and our own parser finds the numbers.** It works offline, uses no quota and can be tested on Linux with saved text. The model could cope with odd layouts, but it can invent a number.

Checks before a number is offered:
- Energy per 100 g is above 0 and no more than 3,700 kJ, about that of pure fat (**to verify** in T2.2).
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
- The mockup line "Alex reached a milestone, 29/12/2026" becomes "Alex's Sprig grew", with no date. See D-3.
- **What remains:** CloudKit stamps records with a change time, and unusually fast growth could hint at a milestone. That comes with a character that grows on real progress. The owner accepts or rejects it in D-3.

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
| SwiftData, Application Support folder | Profile, goals, weigh-ins, meals, days, growth, unit setting, member names, last Sprig seen for each family | iOS complete file protection. Included in the iPhone backup. |
| CloudKit private zone | The records above | Invited people only |

- SwiftData's own CloudKit sync must be **switched off explicitly**. Once the app has the iCloud capability, the default may turn sync on (**to verify** in T1.4) and would send health data to iCloud. T1.4 tests the setting.
- One transaction each: save meal (meal, day, growth, "needs publishing" mark), record weight (weigh-in, quarters, growth, mark), save goal (old goal closed, new goal), change or delete meal, close past days.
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
| CloudKit fetch, publish, cheer, remove | 10 s | Up to 3 tries. Waits of about 1, 2 and 4 s with jitter, or Apple's requested wait if longer. Then at the next app open. | No, 3 tries per app open is the cap |
| CloudKit create invite | 10 s | None. The person taps again. | No |

- Retried calls are safe to repeat because each record has a fixed id.
- Liveness and readiness endpoints: n/a, the project serves no API.
- Failures never block logging. The family screen shows the last Sprig received.

