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

- Two phones or iPads (iOS 18 or later), three for the optional second adult, each signed in to
  iCloud with a different Apple Account. One account must be a child's.
- On each one, turn on Developer Mode (Settings, Privacy & Security, Developer Mode) and restart.
- Open `FamilyShareTest.xcodeproj` in Xcode, choose your team under Signing & Capabilities, and
  run the app on each device. Do not commit the team id that Xcode then writes into the project.
- The app uses its own container, `iCloud.io.bconolly.chillybin.familytest`. It is reported that
  Apple's developer account can hide a container but not delete it (not confirmed).

## Steps, in this order

1. **Owner**: press Start. Two people show as pending: one read only, one read and write.
2. **Owner**: press Child link and send it to the child's device, for example by Messages.
3. **Child**: open the link and agree. The app opens and logs Accept (A, B).
4. **Child**: press Read, Try to write a cheer, Try to become an adult, then Try to open the share
   to all, then Try to write a cheer again (C). A refusal is the good result.
5. **Second adult** (optional): open the same, used child link (D). The system may refuse it
   before the app sees it. Note what the screen says. The owner's own account also shows
   something, but only another account answers D.
6. **Owner**: press Adult link and send it to the second adult, who accepts, reads and writes a
   cheer (B). Skip this without a third account.
7. **Owner**: press Refresh, then Remove on the read only person (E).
8. **Child**: without closing the app, press Read again, then Try to write a cheer (E). Both
   should now fail, and the error they log is what we want to see.
9. On every device, press Share results and send the text back.
10. **Owner**: press Delete everything.

The results hold no links, names, emails or ids. The links themselves let whoever opens them first
join, so send them only to the people testing.
