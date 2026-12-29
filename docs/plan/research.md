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
