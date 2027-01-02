<p align="center">
  <img src="docs/readme/logo.png" alt="ChillyBin logo: Sprig up close on dark green" width="128">
</p>

<p align="center">
  <img src="docs/readme/hero.svg" alt="ChillyBin: track your calories, watch Sprig grow. Sprig is shown as a seed, a sprout and a full garden." width="100%">
</p>

An iPhone calorie tracker for adults, with a character the whole family can enjoy. Log your meals, and Sprig grows from a seed into a garden. Miss a day and Sprig loses nothing.

> **In development.** Not on the App Store yet. Please don't log real meals or weights until its privacy protections have been checked on a real iPhone.

## Working now

| Set a goal | Snap a meal | Build a meal | Scan a label | Celebrate | Keep it locked |
|:---:|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/readme/goal.png" alt="Setting a goal weight and daily calories" width="150"> | <img src="docs/readme/photo.png" alt="A photographed meal split into foods, with estimated calories and Save meal" width="150"> | <img src="docs/readme/your-meal.png" alt="A meal of toast and jam, with the calories of each food and the total" width="150"> | <img src="docs/readme/label.png" alt="A nutrition label that was read, with its energy, servings and Save meal" width="150"> | <img src="docs/readme/celebration.png" alt="Sprig celebrating progress towards a goal weight" width="150"> | <img src="docs/readme/locked.png" alt="Lock screen with Sprig and an Unlock button" width="150"> |

| Look back | Add a saved meal |
|:---:|:---:|
| <img src="docs/readme/history.png" alt="History, with the calories of each day and the average of the last 7 days" width="150"> | <img src="docs/readme/my-meals.png" alt="Log a meal, starting with three saved meals that each have a + button" width="150"> |

Photograph a meal, pick foods from the Australian food list, scan a nutrition label or type them in. Amounts from a photo are estimates, and you check them before saving. Save a meal you eat often to add it again in a tap, and look back at any day to fix it or add a meal you missed. You can also switch to kilojoules, change or delete a meal, and choose whether to use the Face ID lock.

## Coming next

This is a design mock-up, not the finished app.

| Family fun |
|:---:|
| <img src="docs/plan/mockups/family-child.png" alt="Mock-up: a child's view, with Sprig and play buttons only" width="180"> |

| Stage | Status |
|---|---|
| Type in a meal | ✅ Done |
| Goals, daily target, kJ and Face ID lock | ✅ Done |
| Food list to search | ✅ Done |
| Sprig grows | ✅ Done |
| Several foods in one meal | ✅ Done |
| Food labels | ✅ Done |
| Food photos | ✅ Done |
| History and saved meals | ✅ Done |
| Family sharing | ⬜ Planned |

## Private by design

```mermaid
flowchart LR
  subgraph phone["📱 Your iPhone"]
    health["Meals, weight and goals"]
    sprig["🌱 Sprig"]
  end
  health -->|growth only| sprig
  sprig -->|iCloud| family["🏡 Family sees Sprig<br>and celebrations"]
  photo["📷 Food photo"] -->|Apple's AI only| health
```

This is the full design; family sharing isn't built yet. Food photos are read on the phone and never saved. The app has no server and no accounts of its own. Meals, weight and goals stay out of what family sees, and are included in your iPhone's own backup.

## Run it

You need a Mac with Xcode 27. The app is for iPhone 16 or newer on iOS 27.

```sh
open App/ChillyBin.xcodeproj          # then press Run
swift test --package-path Domain      # test the rules
bash scripts/app-test.sh              # test the app in a simulator
```

## Look deeper

[What it's for](docs/plan/intent.md) · [Screens and rules](docs/plan/ux.md) · [Architecture](docs/plan/architecture.md) · [Security](docs/plan/security.md) · [Build plan](docs/plan/plan.md)
