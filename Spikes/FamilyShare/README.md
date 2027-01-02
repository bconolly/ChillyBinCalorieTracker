# Family test

A throwaway app that tries Apple's iCloud sharing on real phones before family sharing is built.
It holds one made-up record and no health data. It is not part of the real app.

## What it checks

- A. Can a child's Apple Account open the link, accept and read?
- B. Does a single-use link carry the role: read only for Child, read and write for Adult?
- C. Can a read only member write a record, or raise their own permission?
- D. Does a used link work for a second person?
- E. Does removing someone stop their access, and does the save that removes them work?

## Before you start

- Two phones or iPads, three for the optional second adult, each signed in to iCloud with a
  different Apple Account. One account must be a child's.
- The owner's device needs iOS 26 or later, to give the links. The others need iOS 18 or later.
- You need the paid Apple Developer team: a free personal team cannot use iCloud.
- On each one, turn on Developer Mode (Settings, Privacy & Security, Developer Mode) and restart.
- Open `FamilyShareTest.xcodeproj` in Xcode and choose your team under Signing & Capabilities.
  Do not commit the team id that Xcode then writes into the project.
- For each device: connect it by cable, tap Trust, pick it at the top of Xcode and press Run.
- Each device should first log `PASS iCloud account: available`.
- If Xcode shows a signing error about iCloud, stop and send it.
- The app uses its own container, `iCloud.io.bconolly.chillybin.familytest`. It is reported that
  Apple's developer account can hide a container but not delete it (not confirmed).

## Steps, in this order

Press Share results after each part and send the text back. The results are only kept while the
app is open.

1. **Owner**: press Start. Two people show as pending, one read only and one read and write, and
   the log says there is a link for each. If Start says FAIL, press Delete everything, then Start
   again.
2. **Owner**: press Child link and send it to the child's device, for example by Messages.
3. **Child**: open the link and agree. The app opens and logs Accept (A, B).
4. **Child**: press Read, Try to write a cheer, Try to become an adult, then Try to open the share
   to all, then Try to write a cheer again (C). A refusal is the good result. UNCLEAR settles
   nothing, so try that button again. If it says UNCLEAR twice, go on and send the results. Only
   RAISED means a permission was raised: if you see it, stop and send the results.
5. **Second adult** (optional): open the same, used child link (D). The system may refuse it
   before the app sees it. Note what the screen says. `PASS Accept` here is the bad result: the
   link worked twice. The owner's own account also shows something, but only another account
   answers D, so the question stays open if you skip this step.
6. **Owner**: press Adult link and send it to the second adult, who accepts, reads and writes a
   cheer (B), then presses Try to open the share to all (C). Skip this without a third account.
7. **Owner**: press Refresh, then Remove on the read only person (E).
8. **Child**: without closing the app, press Read again, then Try to write a cheer (E). Both
   should now fail, and the error they log is what we want to see. If Read still works, wait two
   minutes and try once more; `PASS Read` then is the bad result.
9. **Child** (removed): open the old link again, then press Read (E). It should fail. Note what
   the screen says. `PASS Accept` or `PASS Read` here is the bad result.
10. **Owner**: press Delete everything, on the same day, as an unused link works until then.
11. Check that the owner's log says the zone is gone. Delete the app from each device and turn
    Developer Mode off.

The results hold no links, names, emails or ids. The links themselves let whoever opens them first
join, so send them only to the people testing.
