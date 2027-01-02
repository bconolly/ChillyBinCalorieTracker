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
- Not stated: whether PCC accepts images, which devices take images in prompts, any limit on their size or number, and whether the model runs in the simulator (checked again 31/12/2026).
- Read from the iOS 27.3 SDK on the owner's Mac, 31/12/2026: images go in with `Attachment`, and `capabilities.contains(.vision)` says whether a model takes them. PCC has the same check, but it has not been run. The on-device model says it is available with images on that Mac and in its iPhone simulator. No photo has been tried yet.
- Apple's advice: try the on-device model first, ask for a list of the foods rather than "What's in this image?", and give the photo's orientation. The framework scales images itself. https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting.md
- Tried on the owner's Mac, 31/12/2026, with 28 freely licensed photos and Apple's on-device model, one run each. Asked for grams, it mostly answered 150 g. Asked for a count, about 9 in 10 were right for the foods it named correctly. Asked first whether the photo shows food, it kept no invented food in 6 photos with none; without that question it invented some in all 3. It took about 2 to 7 seconds a photo. An iPhone may differ.
- Tried on the owner's Mac (M1 Pro, AFM 3 Core, the model Apple lists for the iPhone 16 family), 01/01/2027, with 76 photos, 69 of them of food, no errors. Counted by hand, the main food was right in about 37 with the wording of 31/12/2026 and about 59 with two steps: asking for the menu name first, then offering a list for a vague name. The second figure joins separate runs, on the photos the wording and lists were chosen with, so it is likely to flatter. On 17 baked foods the first choice was right for 13, and for 4 before.
- The built app on the same 76 photos, in the iPhone 17 simulator on the same Mac, 02/01/2027: at 6f8a601 the main food was right in about 50 of 69, and one photo of sushi ran out of time. Good dish names such as "latte" and "sandwich" were being ignored. With those used, and at most 8 foods a photo, about 56 of 69 and none out of time, at 19b9b6d. Typically 4 s a photo, 10 s at most. The fixes were chosen on these photos, so new ones will do worse. Not timed on an iPhone.
- The order of the list matters: reversed, 11 of the 17 were right. That is why the other choices are shown. A larger picture, asking the model for its own alternatives and hints from Apple's image classifier did not help. The first step took about 3 to 4 seconds and the second about 2.4. An iPhone may differ.
- On the owner's iPhone, 01/01/2027: the protection check said all 4 items were complete, twice; the lock and privacy steps worked; four different labels were each read right, and quickly.
- Labels tried on the owner's Mac, 01/01/2027, on 38 labels with an energy figure (2 real cans, 36 made up) and 3 packets without. Our parser was right on 16, wrong on 1 that it marked to be checked, and found nothing on 21. Shown only the nutrition panel, Apple's on-device model was right on 34 and wrong on 4, and gave no figure for the 3 without. 2 of the 4 wrong ones still agreed between columns. It took about 3.6 seconds a label. It did worse with the whole photo, with the text alone or beside the photo, and with a longer answer form. Not tried on an iPhone.
- The built app on the same labels, in the iPhone simulator on the owner's Mac, 01/01/2027, at 89a40cb: 30 of 38 right, 4 wrong and all 4 marked to be checked, 4 with no figure. The 3 packets without energy gave none. About 5 seconds a label where the model was asked, 0.7 where it was not. As photos taken under Food, 35 of the 38 were seen as labels. Not tried on an iPhone.
- Acceptable use bans "inaccurate or dangerous outputs" with a material impact in high-risk domains, including medical, without human supervision. https://developer.apple.com/apple-intelligence/acceptable-use-requirements-for-the-foundation-models-framework/
- Photo calorie estimates by 2024 AI models were off by about 36% at best on 52 photos, and underestimated more as portions grew. https://pmc.ncbi.nlm.nih.gov/articles/PMC12513282/
- No accuracy figures were found for Apple's models.

## Health
- Mifflin-St Jeor predicted resting energy within 10% for 82% of 337 adults. https://pubmed.ncbi.nlm.nih.gov/23631843/
- Australian guidance calls 1,000 to 1,200 kcal a day a low energy diet, and a deficit of 480 to 960 kcal a day a modest one. https://diabetessociety.com.au/wp-content/uploads/2024/07/Australian-Obesity-Management-Algorithm-July-2024.pdf

## Health numbers
All pages opened 30/12/2026 (some as the fetch tool's stored copy). 1 Cal = 1 kcal. These check the figures; they are not medical advice.

Sources:
- [MSJ] Mifflin et al. 1990, abstract. https://pubmed.ncbi.nlm.nih.gov/2305711/
- [REV] Frankenfield et al. 2005 review, abstract. https://pure.psu.edu/en/publications/comparison-of-predictive-equations-for-resting-metabolic-rate-in-/
- [NRV] NHMRC, Eat for Health, Dietary energy. https://www.eatforhealth.gov.au/node/14
- [FAO] FAO/WHO/UNU, Human energy requirements, ch. 5. https://www.fao.org/4/y5686e/y5686e07.htm
- [CPG] NHMRC 2013 obesity guidelines (copy on WHO's site, part read). https://extranet.who.int/ncdccs/Data/AUS_D1bic_n57-obesity-guidelines-.pdf
- [ALG] Australian Obesity Management Algorithm 2024. https://diabetessociety.com.au/wp-content/uploads/2024/07/Australian-Obesity-Management-Algorithm-July-2024.pdf
- [NIH] US NHLBI, practical guide to obesity. https://www.nhlbi.nih.gov/files/docs/guidelines/prctgd_c.pdf
- [NHS] UK NHS, healthy ways to gain weight. https://www.nhs.uk/live-well/healthy-weight/managing-your-weight/healthy-ways-to-gain-weight/
- [DOH] Australian health department, BMI and waist. https://health.gov.au/topics/overweight-and-obesity/bmi-and-waist
- [HD] healthdirect, underweight. https://healthdirect.gov.au/what-to-do-if-you-are-underweight
- [VIC] Better Health Channel, BMI. https://www.betterhealth.vic.gov.au/health/healthyliving/body-mass-index-bmi
- [S11] Food Standards Code, Schedule 11 (FSANZ). https://www.legislation.gov.au/F2015L00481/2024-10-29/2024-10-29/text/original/epub/OEBPS/document_1/document_1.html
- [EFH] Eat for Health, questions. https://www.eatforhealth.gov.au/food-essentials/frequently-asked-questions
- [NIST] NIST SP 811, appendix B.8. https://www.nist.gov/pml/special-publication-811/nist-guide-si-appendix-b-conversion-factors/nist-guide-si-appendix-b8

Findings:
- Mifflin-St Jeor, 10 x kg + 6.25 x cm - 5 x age, +5 male, -161 female: matches [MSJ] exactly. It gives resting energy, from 498 healthy people aged 19 to 78, 234 of them obese. **Confirmed with a limit:** 18 and over 78 are outside that range. [REV] found it the most reliable of four equations, including in obese adults, but with large errors for some people, and older adults and US ethnic minorities under-represented.
- Activity factors 1.2, 1.375, 1.55, 1.725: no official source found for this set, and no original study found. Official figures multiply basal energy (close to resting). [NRV]: 1.2 chair or bed bound, 1.4-1.5 seated work with little leisure activity, 1.6-1.7 with some walking and standing, 1.8-1.9 mostly on foot, 2.0-2.4 heavy work or highly active; add 0.3 for sport 4 to 5 times a week. [FAO]: 1.40-1.69 sedentary or light, 1.70-1.99 moderate, 2.00-2.40 vigorous. **Not supported** as official figures; 1.2 is below the official range for ordinary sedentary life.
- Minus 500 Cal a day: [ALG] calls 2,000-4,000 kJ (480-960 Cal) a modest deficit. [CPG] recommends 2,500 kJ (about 600 Cal by our conversion) for adults with overweight or obesity. [NIH]: 500-1,000; 300-500 if overweight but not obese. **Confirmed with a limit:** inside [ALG]'s range, a little under [CPG]'s figure. [ALG] is an expert group's algorithm, not a government guideline.
- Plus 300 Cal a day: [NHS] suggests about 300 to 500 extra for underweight adults, added gradually. No Australian figure found ([HD] gives food tips only). **Confirmed with a limit:** UK advice, bottom of its range.
- 1,200 Cal floor for all adults: no official adult minimum found. [ALG] calls 1,000-1,200 a low energy diet, and under 800 a very low energy diet. [NIH] gives 1,000-1,200 for most women and 1,200-1,600 for men and for women of 75 kg (165 lb) or more, or who exercise. **Confirmed with a limit:** a fair lowest line, but it is diet-for-weight-loss intake, and for men the bottom of the US range. No Australian figure for men found.
- Healthy weight BMI 18.5 to 24.9 (kg / m2): [NRV], [DOH], [HD], [CPG] agree. [DOH]: the range is generally higher for older people and Polynesian backgrounds, lower for Asian backgrounds; it gives no numbers. [CPG] suggests an upper threshold over 23 for South Asian, Chinese and Japanese people. [NRV] says 22-27 may suit the elderly; [VIC] cites 22-26 for over 70s. [HD]: athletes, pregnant people, older people and some ethnic groups should not rely on BMI for underweight, and should ask a doctor. No ethnic-group lower limit found. **Confirmed with a limit:** 18.5 works as "below the healthy range", but may be low for people over 70.
- At most 3,700 kJ per 100 g: [S11] gives fat 37 kJ/g, the highest factor in its tables. **Confirmed.**
- kJ to Cal, 4.184: [NIST] says 1 thermochemical calorie = 4.184 J exactly. [S11] S11-2(4) says labels that show Cal use kJ / 4.18 (the equation is an image on the page). [NRV] uses 4.18; [EFH] says 4.2. **Confirmed with a limit:** labels may differ from our figure by under 0.5%.
- Targets as weight changes: [NIH] says energy needs fall as weight falls, so the same intake gives a smaller deficit. [CPG] says to review the plan. **Confirmed with a limit:** a saved target that never changes is allowed, but goes out of date; offering a new suggestion after a weigh-in would fit the guidance.

## Food data
Checked 30/12/2026 on FSANZ's own pages. Not legal advice.

- **Used: AUSNUT 2023.** 3,741 foods with energy per 100 g and 9,816 measures. Files are on FSANZ's data files page: https://www.foodstandards.gov.au/science-data/food-nutrient-databases/ausnut/data-files
- **Licence, word for word** (https://www.foodstandards.gov.au/legal-policies/copyright, updated 29/10/2026): "Unless expressly noted otherwise, material presented on this website is provided under a Creative Commons Attribution 4.0 Australia (CC BY 4.0) licence, except for: the Food Standards Australia New Zealand logo; and third party material." and "You may copy, distribute, transmit and adapt the material covered by the CC BY 4.0 licence for commercial and non-commercial purposes; but you must attribute the work in the following manner: © Food Standards Australia New Zealand. The attribution must not, in any way, suggest that FSANZ endorses you or your use of the work."
- No other licence is noted on the data files page or inside the files used. FSANZ's two AUSNUT 2023 guides state CC BY 3.0 Australia, with the same uses and credit.
- CC BY 4.0 also asks for a link to the licence and a note that the data was changed.
- **Looked at and settled:** an older FSANZ page, last updated 25/02/2025, puts "food composition publications" under a share-alike licence. It names AUSNUT 2007 and 2011-13, not 2023, and the data files page does not link to it. Some of the data is borrowed from others, which FSANZ's terms leave out. The owner looked at this on 30/12/2026 and is satisfied with the licence.
- **Not used: AUSNUT 2011-13**, the first proposal. Its page still states CC BY 3.0 with commercial use, but FSANZ no longer serves its data pages.

| File | Address under https://www.foodstandards.gov.au/sites/default/files/ | SHA-256 |
|---|---|---|
| Food nutrient profiles | `2025-09/AUSNUT%202023%20-%20Food%20nutrient%20profiles.xlsx` | `374650afc59951009d5ddf48fe35f712467458eb07eef513ea9f54c8f110f317` |
| Food measures | `2025-08/AUSNUT%202023%20-%20Food%20measures.xlsx` | `58bee1204610efb72bb831dc7fb65acc23db540b51d056f83c6ac0ce84590475` |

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
