# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| T1.1-code-1 | T1.1 | docs/plan/research.md:51 does not say that iOS 27.1 has only the iPhone Duo simulator, so app tests must name iPhone 17 with iOS 27.0 | commissar | fixed in T1.2 |
| T1.1-code-2 | T1.1 | .github/workflows/runner-check.yml:50 only warns when swift or swift format is missing on Linux | commissar | open |
| T1.1-sec-2 | T1.1 | .github/workflows/runner-check.yml:5 push trigger names a working branch, so delete the file or the trigger once app CI exists | inquisitor | open |
| T1.1-sec-3 | T1.1 | .github/CODEOWNERS still has the placeholder handle on every line, so the owner is not told about workflow changes | inquisitor | open |
| T1.2-sec-5 | T1.2 | scripts/check-no-remote-packages.sh is not in the protected list in .github/scripts/check-patterns.sh, so a pull request can weaken it without turning the check red | inquisitor | open |
| T1.3-code-1 | T1.3 | Domain/Sources/Tracking/Meal.swift:50 refuses names with the England, Scotland or Wales flag, and Persian names that use U+200C | commissar | open |
| T1.3-code-2 | T1.3 | Domain/Sources/Tracking/Meal.swift:55 accepts a name made only of blank-looking characters such as U+3164 or U+2800 | commissar | open |
| T1.3-code-3 | T1.3 | Domain/Sources/Tracking/LocalDay.swift:38 skips the 1 to 9999 year check when made from an instant, so a store could not read that day back | commissar | planned in T1.4 |
| T1.3-sec-1 | T1.3 | Domain/Sources/Tracking/Meal.swift lets look-alike names through before label or model text reaches it, same place as T1.3-code-2 | inquisitor | open |
| T1.3-sec-2 | T1.3 | Domain/Sources/Tracking/LocalDay.swift force-unwraps calendar parts for an extreme instant, same place as T1.3-code-3 | inquisitor | planned in T1.4 |
| T1.3-sec-3 | T1.3 | Domain/Sources/Tracking/Meal.swift name check needs extracting, not copying, when family names are added in S6 | inquisitor | open |
