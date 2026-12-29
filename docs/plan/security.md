# Security plan

## Authentication

Who signs in, and how? Cover social logins and multi-factor authentication. Write the answer here.

## Authorisation

What may each signed-in user do, and what must be refused? Write the answer here.

## Roles

Which roles exist, and what can each one reach? Write the answer here.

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
| (example) Browser to Worker | Spoofing | Access token checked on every request | `auth_rejects_missing_token` | mitigated |
| Phone to CloudKit | Information disclosure | The CloudKit package cannot import health types. Only version, name and family level are sent. | Record key test and snapshot properties (T6.2, T6.4) | open, planned |
| Phone to CloudKit | Information disclosure (automatic sync) | SwiftData's own CloudKit sync is switched off explicitly | Store configuration test (T1.4) | open, planned |
| Phone to CloudKit | Information disclosure (inference) | No dates, reasons, points or milestones are sent. Garden growth is sent in groups of three. Record change times and unusually fast growth can still hint at progress. | Snapshot properties (T6.2), and the owner's answer to D-3 for the remaining risk | open, owner to accept |
| Phone to CloudKit | Denial of service | 10 s limit, three tries with jitter, then wait for the next app open. Logging never waits for it. | Retry and time limit properties (T6.4) | open, planned |
| CloudKit to family phone | Elevation of privilege | Role comes from the share permission that CloudKit enforces: Child is read only. Unknown means Child. Both roles receive the same data. | Role properties (T6.3), and a real-phone check that a member cannot raise their own permission (T6.1) | open, planned |
| CloudKit to family phone | Information disclosure (after removal) | Removal is done on the share, shown only once confirmed, and the removed phone clears its copy at the next fetch | Member state tests (T6.3), owner check on two phones after T6.7 | open, planned |
| CloudKit to tracker's phone | Tampering | Adults can write to the share, so the tracker's phone never reads its snapshot back. Cheers are checked for level and limited to one per adult per level. | Cheer tests (T6.7) | open, planned |
| CloudKit to tracker's phone | Repudiation and spoofing | A cheer's sender comes from CloudKit's creator field, never from text in the record | Cheer sender test (T6.7) | open, planned |
| Invite link to app | Spoofing | The share is private and admits only invited people. The aim is a single-use link that carries the role. | Checked on real phones (T6.1) | open, depends on spike |
| Phone to Private Cloud Compute | Information disclosure | Only the photo and a fixed prompt are sent, only to Apple, and only after the on-device model falls short. No profile, goal or name is included. | Request content test (T5.6) | open, planned |
| Phone to Private Cloud Compute | Denial of service | 15 s limit, one call per photo, none after the daily limit is reported. Typed entry always works. | Policy properties (T5.6) | open, planned |
| Photo or label to app | Tampering | Text in a photo could try to steer the model. Its answer is limited in count, length and range, it has no tools, and the person confirms before saving. | Limit properties (T5.3), label checks (T4.1), draft state tests (T4.2) | open, planned |
| App to phone storage | Information disclosure | Complete file protection. Photos are not stored. Health values, names and invite links are never logged. | File protection test (T1.4), review of log calls in every task | open, planned |
| App to phone storage | Tampering and loss | Each change saves completely or not at all. A store that will not open is never deleted. Older stores must still open. | Store tests (T1.4, T3.2) | open, planned |
| Phone to iPhone backup | Information disclosure | Health data is in the iPhone's own backup by the owner's choice. Whether Apple's iCloud rule covers it is unanswered. | Owner asks App Review (O-9) before public release | open, owner |
| Pull request to CI | Elevation of privilege | Read-only token, no secrets, actions pinned by commit, workflow changes merged only by the owner | Workflow review (T1.2) | open, planned |
| Pull request to CI | Tampering (dependencies) | No third-party packages. CI fails on any remote Swift package. | `scripts/check-no-remote-packages.sh` (T1.2) | open, planned |
| Public repository | Information disclosure | No real meal photos, weights, names or signing keys are committed | gitleaks (T1.2), review of spike files (T2.1, T6.1) | open, planned |

Status is one of: mitigated, accepted by you, or open. The inquisitor checks that every row has a mitigation, a test or a risk you have signed off.
