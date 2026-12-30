<p align="center">
  <img src="docs/readme/logo.png" alt="ChillyBin logo: Sprig up close on dark green" width="128">
</p>

<p align="center">
  <img src="docs/readme/hero.svg" alt="ChillyBin: track your calories, watch Sprig grow. Sprig is shown as a seed, a sprout and a full garden." width="100%">
</p>

An iPhone calorie tracker for adults, with a character the whole family can enjoy. Log your meals, and Sprig grows from a seed into a garden. Miss a day and Sprig loses nothing.

> **In development.** Not on the App Store yet. Please don't log real meals or weights until its privacy protections have been checked on a real iPhone.

## Working now

| Start the day | Type in a meal | See it on Today |
|:---:|:---:|:---:|
| <img src="docs/readme/today-empty.png" alt="Today screen with no meals logged" width="220"> | <img src="docs/readme/type-meal.png" alt="Typing in a meal and its calories" width="220"> | <img src="docs/readme/today.png" alt="Today screen showing toast at 250 Cal" width="220"> |

## Coming next

These are design mock-ups, not the finished app.

| Food photos | Food labels | Celebrations | Family fun |
|:---:|:---:|:---:|:---:|
| <img src="docs/plan/mockups/photo-result.png" alt="Mock-up: a photographed meal split into foods with estimated calories" width="180"> | <img src="docs/plan/mockups/label-result.png" alt="Mock-up: energy read from a nutrition label" width="180"> | <img src="docs/plan/mockups/celebration.png" alt="Mock-up: Sprig celebrating halfway to a goal weight" width="180"> | <img src="docs/plan/mockups/family-child.png" alt="Mock-up: a child's view, with Sprig and play buttons only" width="180"> |

| Stage | Status |
|---|---|
| Type in a meal | ✅ Done |
| Goals, daily target, kJ and Face ID lock | 🔎 [In review](https://github.com/bconolly/ChillyBinCalorieTracker/pull/3) |
| Food list to search | ⬜ Next |
| Sprig grows | ⬜ Planned |
| Food labels | ⬜ Planned |
| Food photos | ⬜ Planned |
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

This is the full design; photos and family sharing aren't built yet. The app has no server and no accounts of its own. Meals, weight and goals stay out of what family sees, and are included in your iPhone's own backup.

## Run it

You need a Mac with Xcode 27. The app is for iPhone 16 or newer on iOS 27.

```sh
open App/ChillyBin.xcodeproj          # then press Run
swift test --package-path Domain      # test the rules
bash scripts/app-test.sh              # test the app in a simulator
```

## Look deeper

[What it's for](docs/plan/intent.md) · [Screens and rules](docs/plan/ux.md) · [Architecture](docs/plan/architecture.md) · [Security](docs/plan/security.md) · [Build plan](docs/plan/plan.md)
