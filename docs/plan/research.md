# Research

Facts checked on 29/12/2026, with sources. Recheck before relying on them.

## Storage and sharing
- App Review guideline 5.1.3(ii): apps "may not store personal health information in iCloud". It gives no definition. https://developer.apple.com/app-store/review/guidelines/
- No Apple answer was found on whether calorie or weight logs, CloudKit private databases, or the iPhone's own iCloud Backup are covered.
- iCloud Backup "includes app data for the apps you've downloaded". https://support.apple.com/en-in/108770
- A SwiftData store can be put in a folder that is excluded from iCloud Backup (Apple staff). https://developer.apple.com/forums/thread/853306
- SwiftData does not support sharing between iCloud users (Apple staff, 2024). https://developer.apple.com/forums/thread/765107
- CloudKit shares whole record zones or record hierarchies through CKShare. A record can be in only one share. Permissions can be set per participant, and a private share admits only invited people. https://developer.apple.com/documentation/cloudkit/shared-records.md
- CKSyncEngine supports a person's private and shared databases (iOS 17 or later), with one engine per database. https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5.md
- Not stated in the pages read: participant limits, and whether a child's Apple Account can accept a share.

## Photo analysis
- The Foundation Models framework accepts images in prompts, from June 2026 updates. The exact OS version and devices are not stated there. https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting.md
- Private Cloud Compute (PCC) needs iOS 27, a device with Apple Intelligence, the App Store Small Business Program, fewer than 2 million first-time downloads, and the entitlement `com.apple.developer.private-cloud-compute`, which the owner requests. No API cost for eligible developers. https://developer.apple.com/private-cloud-compute/
- PCC has a daily limit per person. The number is not published. When it is reached, the app gets `quotaLimitReached` and must show the status in its interface, not in an alert. With no network, Apple says to retry on the on-device model. https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute.md
- Not stated: whether PCC accepts images.
- Acceptable use bans "inaccurate or dangerous outputs" with a material impact in high-risk domains, including medical, without human supervision. https://developer.apple.com/apple-intelligence/acceptable-use-requirements-for-the-foundation-models-framework/
- Photo calorie estimates by 2024 AI models were off by about 36% at best on 52 photos, and underestimated more as portions grew. https://pmc.ncbi.nlm.nih.gov/articles/PMC12513282/
- No accuracy figures were found for Apple's models.

## Health
- Mifflin-St Jeor predicted resting energy within 10% for 82% of 337 adults. https://pubmed.ncbi.nlm.nih.gov/23631843/
- Australian guidance calls 1,000 to 1,200 kcal a day a low energy diet, and a deficit of 480 to 960 kcal a day a modest one. https://diabetessociety.com.au/wp-content/uploads/2024/07/Australian-Obesity-Management-Algorithm-July-2024.pdf

## Children
- Outside the Kids Category, the store listing cannot imply children are the main audience. Apps that can share personal information from a minor need a privacy policy and must follow children's privacy laws (guideline 5.1.4). https://developer.apple.com/app-store/review/guidelines/
- Apps should tell people to check with a doctor, and must disclose the method behind health measurements (guideline 1.4.1). Same source.

## Cost
- Apple Developer Program: 99 USD a year. Enrolling is needed to use iCloud capabilities. https://developer.apple.com/support/enrollment/
- CloudKit: "up to 1PB of free storage for each app" with membership. https://developer.apple.com/programs/whats-included/
- GitHub standard runners, including macOS, are free for public repositories, and this repository is public. Private repositories pay 0.062 USD a minute for macOS beyond any allowance. https://docs.github.com/en/billing/reference/actions-runner-pricing

## Build machines
Checked 29/12/2026. Image contents change often, so these are facts about the images listed, not promises.

- The runner label for Xcode 27 is `xcode-27` (macOS 27, Apple Silicon only). It has been generally available since 15/10/2026. https://github.blog/changelog/2026-10-15-xcode-27-runner-image-generally-available/
- `macos-latest` and `macos-26` are the macOS 26 image, so CI must name `xcode-27`. https://github.com/actions/runner-images
- `xcode-27` is a standard runner, and standard runners are free and unlimited for public repositories. https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- Image 20261216.0451.1 lists Xcode 27.0, 27.1 (default), 27.2 and 27.3, iOS 27 simulator SDKs, and iPhone simulators on iOS 27.0 (including iPhone 17 and iPhone 18 Pro), 27.1 and 27.2. It does not list the Swift or `swift format` version. It lists SwiftFormat 0.64.8, which is a different tool. https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md
- The Ubuntu 24.04 image 20261129.29.1 lists Swift 6.4.3. It does not mention `swift format`. https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Readme.md

What a run of `.github/workflows/runner-check.yml` showed on 29/12/2026 (attempt 2). https://github.com/bconolly/ChillyBinCalorieTracker/actions/runs/52520377410

| Question | Result |
|---|---|
| Xcode 27 with an iOS 27 SDK on `xcode-27` | Yes: macOS 27.0.1, default Xcode 27.1 (27A9275), iOS 27.1 simulator SDK |
| An available iPhone simulator on iOS 27 | Yes: including iPhone 17 on iOS 27.0. No iPhone 16 is listed. iOS 27.1, the default SDK, has only the iPhone Duo simulator, so app tests name iPhone 17 with `OS=27.0`. |
| `swift --version` and `swift format --version` on `xcode-27` | Apple Swift 6.4. `swift format` is present and prints `main` as its version. |
| `swift` and `swift format` on `ubuntu-24.04` | Both present: Swift 6.4.3, `swift format` 6.4.3 |

- A macOS job cancelled with "The job was not acquired by Runner of type hosted even after multiple attempts" means no machine started it: re-run it, it is not a code failure. Attempt 1 of this run failed that way after 15 minutes, and others report it for Xcode 27. https://github.com/orgs/community/discussions/215089
- `swift format` reports different versions on macOS and Linux, so lint runs on one platform only (Linux).
