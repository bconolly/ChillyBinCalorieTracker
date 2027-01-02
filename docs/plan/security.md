# Security plan

## Authentication

Confirmed by the owner on 29/12/2026.

- The app has no accounts, passwords or sign-in of its own. A person using it alone never signs in.
- Family sharing uses the Apple Account already signed in on each iPhone, through iCloud. Apple handles its password and two-factor authentication.
- Social logins do not apply.
- Health data on the phone is encrypted by iOS whenever the phone is locked. The person can also turn on "Require Face ID", with the iPhone passcode as the fallback. The owner asked for this on 29/12/2026.

## Authorisation

Confirmed by the owner on 29/12/2026.

- A tracker can read and change only their own data.
- Family members can see a tracker's name and Sprig, and nothing else. An adult can also send a cheer. A child cannot write anything.
- Only invited people can open a share. Only the tracker can invite or remove people.
- Refused: opening a share without an invitation, any write by a child, raising your own role, and any health data going to iCloud.

## Roles

Confirmed by the owner on 29/12/2026.

| Role | Can reach |
|---|---|
| Tracker (adult, 18 or over) | Their own health data on their phone, their Sprig, their family list |
| Adult family member | The tracker's name, Sprig and cheers |
| Child family member | The tracker's name and Sprig, to look at and play with |

The tracker picks the role when inviting, and CloudKit enforces it. An unknown role is treated as Child.

## Guidance applied

| Guidance | How it applies |
|---|---|
| OWASP Top 10, access control | Roles come from CloudKit permissions, not from data on the phone |
| OWASP Top 10, supply chain | No third-party packages, CI fails on any, and CI actions are pinned by commit |
| OWASP Top 10, input handling | Answers from the AI and text on labels are limited, checked and confirmed by the person |
| OWASP Mobile Top 10, privacy and data storage | Health data stays on the phone, photos are not stored, and nothing sensitive is logged |
| NIST Secure Software Development Framework | Tests first, two reviews of every slice, and security checks in CI before merge |

Software bill of materials: the app uses Apple's frameworks only. CI proves it by failing on any remote package.

## STRIDE table

Fill this in at the architecture step, before the approval gate. Use one row per trust boundary and threat. A trust boundary is any point where data or a request crosses between parts of the system with different levels of trust, such as browser to server or server to database.

| Threat | Property broken | Question to ask |
|---|---|---|
| Spoofing | Authentication | Can someone pretend to be the owner, a service or a callback? |
| Tampering | Integrity | Can data, a request or a stored file be changed without detection? |
| Repudiation | Non-repudiation | Can an action happen with no record of who did it? |
| Information disclosure | Confidentiality | Can secrets, tokens or user data leak through logs, errors or responses? |
| Denial of service | Availability | Can someone exhaust quota, storage or the scheduler? |
| Elevation of privilege | Authorisation | Can a lower-trust caller reach a higher-trust action? |

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Phone to CloudKit | Information disclosure | The CloudKit package cannot import health types. Only version, name and family level are sent. | Record key test and snapshot properties (T6.2, T6.4) | open, planned |
| Phone to CloudKit | Information disclosure (automatic sync) | SwiftData's own CloudKit sync is switched off explicitly | Store configuration test (T1.4) | mitigated |
| Phone to CloudKit | Information disclosure (inference) | No dates, reasons, points or milestones are sent. Garden growth is sent in groups of three. Record change times and unusually fast growth can still hint at progress. | Snapshot properties (T6.2). Remaining risk accepted in D-3 on 29/12/2026. | accepted by you |
| Phone to CloudKit | Denial of service | 10 s limit, three tries with jitter, then wait for the next app open. Logging never waits for it. | Retry and time limit properties (T6.4) | open, planned |
| CloudKit to family phone | Elevation of privilege | Role comes from the share permission that CloudKit enforces: Child is read only. Unknown means Child. Both roles receive the same data. | Role properties (T6.3), and a real-phone check that a member cannot raise their own permission (T6.1) | open, planned |
| CloudKit to family phone | Information disclosure (after removal) | Removal is done on the share, shown only once confirmed, and the removed phone clears its copy at the next fetch | Member state tests (T6.3), owner check on two phones after T6.7 | open, planned |
| CloudKit to tracker's phone | Tampering | Adults can write to the share, so the tracker's phone never reads its snapshot back. Cheers are checked for level and limited to one per adult per level. | Cheer tests (T6.7) | open, planned |
| CloudKit to tracker's phone | Repudiation and spoofing | A cheer's sender comes from CloudKit's creator field, never from text in the record | Cheer sender test (T6.7) | open, planned |
| Invite link to app | Spoofing | The share is private and admits only invited people. The aim is a single-use link that carries the role. | Checked on real phones (T6.1) | open, depends on spike |
| Phone to Private Cloud Compute | Information disclosure | Only the photo and a fixed prompt are sent, only to Apple, and only after the on-device model falls short. No profile, goal or name is included. | Request content test (T5.6) | open, planned |
| Phone to Private Cloud Compute | Denial of service | 15 s limit, one call per photo, none after the daily limit is reported. Typed entry always works. | Policy properties (T5.6) | open, planned |
| Photo or label to app | Tampering | Text in a photo could try to steer the model. Its answer is limited in count, length and range, it has no tools, and the person confirms before saving. A second answer about a vague food is used only where it is a name on the app's own list. A label figure from the model must be confirmed or corrected first. | Limit properties (T5.3, T10.1), label checks (T4.1), label asker tests (T10.2), choice properties (T11.3), draft state tests (T4.2), photo screen tests (T5.5, T5.7) | mitigated |
| Food data file to app | Tampering | The source address and checksum are recorded. `FoodTable` checks ids, names, energy range and serves when the app loads it. The names and serves in `everyday-foods.txt`, and the names in `food-kinds.txt` and `dishes.txt`, are checked against the table by tests, and a weight out of range is not used. The app never downloads food data. | Food table tests (T7.1), everyday food tests (T5.3, T5.4), kinds and dishes tests (T11.1, T11.2) | mitigated |
| App to phone storage | Information disclosure | Complete file protection. Photos are not stored. Health values, names, saved meals and invite links are never logged. | File protection test (T1.4), review of log calls in every task. On the owner's iPhone, 01/01/2027, all 4 items were at complete protection, in two reports. Not recorded: whether one came after a save. | open, one report after a save |
| Person holding the unlocked phone to app | Information disclosure | Optional Face ID lock on opening and after one minute away. Contents are covered in the app switcher. Without the switch, anyone holding the unlocked phone can see the data. | App lock properties and a screen test (T2.9). The owner's lock and privacy steps on a real iPhone worked, 01/01/2027. | mitigated |
| App to phone storage | Tampering and loss | Each change saves completely or not at all. A store that will not open is never deleted. Older stores must still open. Saved meals are limited in number, and one that cannot be read is left in place. | Store tests (T1.4, T3.2, T9.3, T12.4) | mitigated |
| Phone to iPhone backup | Information disclosure | Health data is in the iPhone's own backup by the owner's choice. Whether Apple's iCloud rule covers it is unanswered. | Owner asks App Review (O-9) before public release | open, owner |
| Pull request to CI | Elevation of privilege | Read-only token, no secrets, actions pinned by commit, workflow changes merged only by the owner | Workflow review (T1.2) | open, planned |
| Pull request to CI | Tampering (dependencies) | No third-party packages. CI fails on any remote Swift package. | `scripts/check-no-remote-packages.sh` (T1.2) | mitigated |
| Public repository | Information disclosure | No real meal photos, weights, names or signing keys are committed | gitleaks (T1.2), review of spike files (T5.1, T6.1) | open, planned |

Status is one of: mitigated, accepted by you, or open. The inquisitor checks that every row has a mitigation, a test or a risk you have signed off.
