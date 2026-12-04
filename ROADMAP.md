# Movie Library Roadmap

Plans for Movie Library's features, plus what it takes to get it onto TestFlight and the App Store. Milestones 0 to 13 are built; **[Next steps](#next-steps-planned-december-2-2026-built-december-3)** lists what's planned now. Each feature lists what it does, how it would work, what changes in the code, and open questions.

Effort is a rough guess: **S** is a day or less, **M** is a few days, **L** is a week or more.

---

## Contents

1. [Next steps (planned December 2, 2026, built December 3)](#next-steps-planned-december-2-2026-built-december-3)
   - [Milestone 8: Testing catch-up](#milestone-8-testing-catch-up)
   - [Milestone 9: Quick fixes](#milestone-9-quick-fixes)
   - [Milestone 10: Cleaner detail screen](#milestone-10-cleaner-detail-screen)
   - [Milestone 11: Movie posters](#milestone-11-movie-posters)
   - [Milestone 12: Your lists](#milestone-12-your-lists)
   - [Milestone 13: Custom fields](#milestone-13-custom-fields)
   - [Milestone 14: TV app plan](#milestone-14-tv-app-plan)
2. [Recommended order](#recommended-order) (Milestones 0 to 7, built)
3. [App Store and TestFlight readiness](#app-store-and-testflight-readiness)
4. [Feature plans](#feature-plans) (Milestones 0 to 7)
   - [Multiple watch dates](#1-multiple-watch-dates)
   - [New icon for digital copies](#2-new-icon-for-digital-copies)
   - [Trailer link](#3-trailer-link)
   - [Standard shelf search](#4-standard-shelf-search)
   - [Locations for physical copies](#5-locations-for-physical-copies)
   - [Editing locations in settings](#6-editing-locations-in-settings)
   - [Tonight filter for your star rating](#7-tonight-filter-for-your-star-rating)
   - [Shelf sorting](#8-shelf-sorting)
   - [Tags](#9-tags)
   - [Settings screen](#10-settings-screen)
   - ["Own it instead" suggestions](#11-own-it-instead-suggestions)
   - [Family members](#12-family-members)
   - [Following friends](#13-following-friends)
   - [Public or friends-only account](#14-public-or-friends-only-account)
   - [Remove the flip-card carousel](#15-remove-the-flip-card-carousel)
   - [Small fixes: Rewatch and loan return dates](#16-small-fixes-rewatch-and-loan-return-dates)
5. [Open questions](#open-questions)
6. [Ideas parking lot](#ideas-parking-lot)

---

## Next steps (planned December 2, 2026, built December 3)

Milestones 0 to 7 are built. This is the next round: a testing catch-up, quick fixes, a cleaner detail screen, posters, lists, and custom fields. A separate plan for a TV app is in **[TV_APP_PLAN.md](TV_APP_PLAN.md)**.

| Milestone | What's in it | Effort | Why this order |
|---|---|---|---|
| **8. Testing catch-up** | Update every out-of-date test, add tests for Milestones 1 to 7 and Social, make Command-U run everything, run all tests and fix what fails | M | A passing test run first, so the bigger changes below can't quietly break what already works. Tests stay on from here. |
| **9. Quick fixes** | One date style everywhere, the narrow Locations hint, Watched / Not watched on the Shelf, Reviews moved to Profile, Edit profile moved into Settings | S–M | Small, visible, and no saved-data changes. |
| **10. Cleaner detail screen** | Grouped "Your progress" box, separate Family box in a different color, a **Loan out** button, and Edit as a full-screen form | M | Makes room on the detail screen before posters, lists, and custom fields add more to it. |
| **11. Movie posters** | Real posters from TMDB, plus your own uploaded poster for any title | M | The biggest visual upgrade. Starts data version 5. |
| **12. Your lists** | A **Lists** tab replacing Reviews: starts with "Want to watch" and "Watched", plus any list you make, holding shelf titles or any other movie | L | Needs Reviews moved to Profile first (Milestone 9) and looks best with posters (Milestone 11). |
| **13. Custom fields** | Your own fields tracked across every title (like "Region", "Steelbook", or "Signed"), shown on the detail screen and managed in Settings | M–L | Built on the full-screen edit form from Milestone 10. |
| **14. TV app plan** | A plan for a Tonight-only app for Apple TV and other TVs | Written | See TV_APP_PLAN.md. Building it would come after Milestone 13. |

**One update (decided).** Milestones 8 to 13 ship together as one TestFlight update. Posters, lists, and custom fields share a single data version, **`SchemaV5`**, with one lightweight migration from version 4. Build them in milestone order, but don't ship `SchemaV5` to testers until all three are in, so it's never changed after testers have it.

**Testing from here.** Starting with Milestone 8, tests are back on. Each milestone adds tests for what it builds, and every milestone ends with a full test run.

### Status (December 3, 2026): Milestones 8 to 13 built, all 204 tests passing

| Milestone | What was built |
|---|---|
| **8. Testing catch-up** | A shared scheme (`MovieCollection.xcscheme`) and test plan (`MovieCollection.xctestplan`) with both test targets, so Command-U runs everything; neither existed before, which is why the test plan showed 0 tests. Out-of-date tests fixed (search, edit, schema, Tonight Rewatch, a UI test whose tap landed on the tab bar). New tests for watch history, locations and loans, reminders, tags, family, sorting, "Own it instead", Friends (circle, handles, invite links, what's shared, the view model), a version 1 to newest migration, and UI tests for poster taps, Loan out, the Edit form, and lists. |
| **9. Quick fixes** | Every date reads "Nov 9, 2026": `Date.displayText` is pinned to that format, and date pickers are now a `DateRow` that shows that text and opens a calendar, since the system's compact picker switched to "12/16/26" when it chose to. The Locations hint is shorter, so it fits on one line (it was never a narrow column; iOS balanced the two lines). Shelf scopes are All / Not watched / Watched, the poster check means watched, and Tonight's "Seen it?" says "Not watched yet". Profile has **Your reviews**; Edit profile is only in Settings. |
| **10. Cleaner detail screen** | "Your progress" is a bordered box (watched, the 3 newest watches with "See all", review), Family is its own sage-green box, and under the format there's **Loan out** (or **Mark returned**), **Add to list**, and **Watch trailer**. Loan out opens the Move sheet on Loaned out with the cursor in "Who has it?". **Edit** is a full-screen grouped form (`EditTitleView`, `Route.editTitle`) with Cancel and Save, and asks before discarding changes. |
| **11. Movie posters** | TMDB posters on the Shelf, Tonight, Reviews, Add, lists, and the detail screen (`w342` and `w780`), cached by iOS 27's `AsyncImage`. Titles matched to TMDB fill in their posters in the background, including older shelves; "no poster" is remembered. **Change poster** on the detail screen: choose a photo (shrunk and saved with the title), or go back to TMDB's or the letter. The letter tile stays underneath, so offline and hand-entered titles look the same as before. |
| **12. Your lists** | The **Lists** tab replaces Reviews. It starts with 🍿 **Want to watch** and ✅ **Watched** (made once; deleting them sticks). New list with a name, emoji, and color; drag to reorder; swipe to delete. Inside a list: Add movies (shelf and catalog search), a note per movie, your order / A to Z / date added, swipe to remove. Movies not on the shelf open a card with **Add to shelf**, and adding one links it automatically. **Add to list** is on the detail screen and the add form ("Add to a list instead"). Tonight has an **On a list** filter. Deleting a shelf title keeps it on its lists. |
| **13. Custom fields** | **Settings › Organizing › Custom fields**: Text, Number, Yes/No, Date, or Choice; rename, change type (values that fit are kept), reorder, delete. Filled-in fields show with the film info, and the Edit form has **Your fields**. The Shelf filter has Yes/No and Choice fields. Spreadsheet export adds a column per field, and import fills a field from a column with its name. |
| **Data version 5** | `SchemaV5` adds `OwnedTitle.posterPath` and `customPoster` (stored outside the database), `MovieList`, `ListEntry`, `CustomField`, and `CustomFieldValue`. Version 4 is frozen in `Models/SchemaV4.swift`; the upgrade is lightweight and covered by the migration test. |
| **Data version 6** | Before the first TestFlight build, `SchemaV6` added `WatchEvent.includesYou`, so each family member keeps their own watch history ("Log another watch" under their name). Version 5 is frozen in `Models/SchemaV5.swift`; the upgrade is lightweight. |

**Added December 3, after the round:** the app is renamed **Movie Library** (Home Screen, camera prompt, all text, invite links are now `movielibrary://`; the bundle ID, iCloud container, and internal type names are unchanged). The Shelf's sort menu lists number and date custom fields (highest or newest first, empty last). Friends feed cards show the movie's TMDB poster (your own poster photos are never shared). **Change poster** has **Take a photo** on devices with a camera. 205 tests pass.

**Not done, for a later round:** sharing a list with a friend, and push notifications for friend requests. Both need real CloudKit testing first. The bundled 200-movie catalog has no poster column; those titles get posters once a TMDB key is set.

### Milestone 8: Testing catch-up

**Goal.** A full, passing test run, with tests for everything built since testing paused on October 27.

**Update the tests that are out of date** (each was noted in the milestone logs above):
- The search UI test (Shelf search became native iOS search in Milestone 1).
- The filter tests, and Tonight's old "Rating" label (now "Film rating").
- Tests that set `lastWatched` directly (now watch history), call `updateLocation`, or check a single Letterboxd watch date (Milestone 2).
- `TonightTests.defaultsToNotReviewed`, which expects Rewatch to return the 2 reviewed titles (Milestone 7 changed Rewatch to mean "watched before").
- The runtime text check ("1h 39m") that went away with `DeckTests.swift` (Milestone 6).

**Add tests for what's new**
- **Watch history:** logging, editing, and deleting watches, no future dates, and the version 1 upgrade (`upgradeLegacyData`).
- **Locations and loans:** move, loan, mark returned (back to the previous place), due dates, overdue, and the reminders rebuilt after shelf changes.
- **Tags:** unique names ignoring capitals, merge, delete, and the tag filter and search tokens.
- **Family:** seen and ratings, "Who was there?", "Not seen by", Tonight's group picks, and the age-based rating suggestion.
- **Own it instead:** where-to-buy parsing, US store links, and the fallback without data.
- **Social:** `FriendCircle.make` (friends, incoming and outgoing requests, declined, removed, blocked, blocked-by), `SocialHandle` rules and invite links, `sharedItems` following the sharing switches and never including family, and the view model against `InMemorySocialService`.
- **Data migrations:** a version 1, 2, 3, and 4 store each opens as the current version with nothing lost.
- **UI tests:** a poster tap opens the detail screen, loaning a disc with a due date, and the Friends screen with sample friends.

**Make Command-U run everything.** Add both test targets to the main scheme and set the unit tests' Host Application, as noted under "Nice to have before beta". Build the app scheme before running unit tests, since they link the app's debug library.

**Done when** every unit and UI test passes on iPhone and on a 13-inch iPad simulator.

### Milestone 9: Quick fixes

| Fix | What changes |
|---|---|
| **One date style** | Every date reads like **"Nov 9, 2026"** (month abbreviation, day without a leading zero, year; decided). Most text already does (`Date.displayText`). The leftovers are the system date pickers, which shrink to "11/23/26" when space is tight: give every picker row the label-plus-full-date layout from the Due back fix, and check imports, the CSV export, notifications, and Friends. Add one shared format (`.dateTime.month(.abbreviated).day().year()`) so nothing drifts again. |
| **Narrow Locations hint** | A fix went in on December 2 (the "Where it is" picker now fills its column), but it hasn't been checked on a device. Check the add form, Edit, and Move on iPhone and iPad; if the hint still wraps early, give it the full row width there too. |
| **Watched / Not watched on the Shelf** | The Shelf's **All / Not reviewed / Reviewed** become **All / Not watched / Watched** (based on whether a title has any logged watch). The poster's check badge shows **watched** instead of reviewed. To match (decided): Tonight's **Seen it?** keeps "Rewatch" and swaps "Not reviewed yet" for **"Not watched yet"**. Reviews stay on the detail screen for anyone who wants them, but nothing on the Shelf depends on them, which suits people who review on Letterboxd. |
| **Reviews on Profile** | Profile gets a **Your reviews** row (with the count) that opens today's Reviews screen. The detail screen's "See review" keeps working. This has to land before the Reviews tab is replaced in Milestone 12. |
| **Edit profile in Settings** | Remove the **Edit profile** button from Profile. Name and photo are edited only in **Settings › Account › Edit**, which already exists. |

**Effort: S–M.** No saved-data changes. Tests to update: the Shelf scope tests and any UI test that taps "Reviewed".

### Milestone 10: Cleaner detail screen

**Goal.** The detail screen has a lot going on. Group it so each part is easy to find.

- **"Your progress" box.** One grouped card on the app's surface color, holding the Watched check, "Last watched … · 3 times", the review stars (or **Add a review**), and the watch history. Show the 3 newest watches with **See all** for the rest, and **Log a watch** at the bottom.
- **Family box.** Its own grouped card in a **different color** (the sage-green secondary tint, `Theme.Colors.tintSecondary`), so it's clearly separate from your own progress. It holds the "Not seen by" summary and one row per member.
- **Loan out button.** A clear action button near the top for DVDs: **Loan out** opens the Move sheet already set to Loaned out, with "Who has it?" focused and the Due back switch ready. While it's loaned, the same spot shows **Mark returned**. Hidden for Digital and Streaming titles.
- **Edit as a full-screen form.** **Edit** pushes a full screen (a standard grouped iOS form) instead of the pop-up sheet, with **Cancel** and **Save** in the toolbar and a "Discard changes?" check if you leave with unsaved edits. Sections: Details, How you have it, Where it is, Tags, Your review, and (from Milestone 13) Your fields. It reuses `EditTitleViewModel`; `EditTitleSheet` becomes a pushed `Route.editTitle`.
- **Suggested order on the screen:** poster and title, the Loan out / Watch trailer actions, Your progress, Family, Where it is and tags, film info, then "Own it instead".

**Effort: M.** No saved-data changes. On iPad, Your progress and Family go in the right-hand column as today.

### Milestone 11: Movie posters

**Goal.** Real posters on the Shelf, detail screen, Tonight, Lists, and Friends, with the option to use your own image for any title. This replaces the letter placeholder, which an earlier decision kept to avoid network images.

**How it works**
- **From TMDB.** Titles matched to TMDB get its poster. The catalog already returns a `poster_path`; save it on the title and load images from TMDB's image server at the right size (`w342` for the grid, `w780` for the detail screen).
- **Your own poster.** On the detail screen and in the edit form: **Change poster** › *Choose a photo*, *Take a photo* (handy for a special edition case), *Use the TMDB poster*, or *Use the letter*. Your image is shrunk and saved with the title, and always wins over TMDB.
- **Fallback.** No poster, offline with nothing cached, or a hand-entered title: today's letter art, so nothing looks broken.
- **Caching.** Posters are cached on the phone so the Shelf scrolls smoothly and works offline after the first load.
- **Imports.** Spreadsheet, Letterboxd, and cover-scan imports pick up TMDB posters for matched titles. The bundled 200-movie catalog gets a poster column too.

**Data changes (`SchemaV5`).** `OwnedTitle` gets `posterPath: String?` (TMDB) and `customPoster: Data?`, stored outside the database with `@Attribute(.externalStorage)` so the store stays small.

**Other changes.** The TMDB credit already covers images. The privacy policy notes that poster images load from TMDB's image server. Custom posters stay on the phone and aren't shared with friends. Friends' feed items can show TMDB posters, which needs the TMDB ID in the shared item.

**Effort: M.**

### Milestone 12: Your lists

**Goal.** Replace the **Reviews** tab with **Lists**: lists you make out of your movies or any movie, like "Want to watch", "Watched", "Want to buy", or "Show Babe these movies".

**How it works**
- **The Lists tab** (icon `list.bullet.rectangle`) shows every list with its name, count, and a strip of its first posters. It starts with **Want to watch** and **Watched** (decided), which can be renamed or deleted like any other list. **Watched** is for movies you've seen anywhere, including ones that aren't on your shelf (in theaters, at a friend's house). Shelf titles already keep their own watch history, so adding one to Watched doesn't log a watch. **New list** makes your own, with a name and a color or emoji.
- **Any movie can go on a list,** whether or not it's on your shelf. Add from:
  - a title's detail screen (**Add to list**),
  - Add › search results, for movies you don't own (**Add to a list** instead of adding to the shelf),
  - inside a list (**Add movies**, with the same catalog and TMDB search).
- **Inside a list:** a poster grid or rows, a note per movie ("Babe will love the ending"), drag to reorder, swipe to remove, and sort by your order, A to Z, or date added. Tapping a shelf title opens its detail screen; tapping a movie you don't own opens a simple catalog view with **Add to shelf**.
- **"Got it."** On a list item you don't own, **Add to shelf** opens the add form already filled in. Once it's on your shelf, the list item links to it automatically.
- **Tonight:** an optional **On a list** filter (for example, only "Want to watch").
- **Export:** each list can be shared as text or CSV.

**Data changes (`SchemaV5`).** A new `MovieList` (name, color or emoji, sort order, date made) and `ListEntry` (list, sort order, note, date added, and either a shelf `OwnedTitle` or a catalog snapshot: TMDB ID, title, year, poster path). Deleting a shelf title keeps its list entries by turning them into catalog snapshots.

**Navigation.** `AppTab.reviews` becomes `.lists`. The Reviews screen stays as a pushed screen, opened from Profile (Milestone 9) and the detail screen's "See review".

**Later:** sharing a list with a friend through Social.

**Effort: L.**

### Milestone 13: Custom fields

**Goal.** Track anything you want across every title: "Region", "Steelbook", "Signed copy", "Bought from", "Watched in theaters". Each one shows up on every title's detail screen as another field.

**How it works**
- **Settings › Organizing › Custom fields:** add, rename, reorder by dragging, and delete (with a confirmation saying how many titles have a value). Each field has a type:
  - **Text** (like "Bought from"),
  - **Number** (like "Price paid"),
  - **Yes/No** (like "Steelbook"),
  - **Date** (like "Watched in theaters"),
  - **Choice**, picked from options you list (like "Region": A, B, Free).
- **Detail screen:** filled-in fields appear with the film info, for example "Region: A". Empty ones are hidden, so they don't add clutter.
- **Edit form:** a **Your fields** section with the right control for each type: a text field, a number field, a switch, a date picker, or a menu.
- **Shelf:** filter by a field ("Steelbook: Yes") and, for number and date fields, sort by it.
- **Spreadsheet import and export:** each custom field becomes a CSV column by name, so a collection spreadsheet round-trips.
- **Changing a type** asks first and converts what it can (for example, Text to Choice keeps values that match an option).

**Data changes (`SchemaV5`).** A new `CustomField` (name, type, choice options, sort order) and `CustomFieldValue` (field, title, and the value stored as text, number, yes/no, or date). Deleting a field or a title removes its values. Custom fields stay on the phone and aren't shared with friends.

**Name (decided).** **Custom fields** everywhere in the app. In spreadsheet import and export, each one is still a column.

**Effort: M–L.**

### Milestone 14: TV app plan

Written as **[TV_APP_PLAN.md](TV_APP_PLAN.md)**: a Tonight-only app for Apple TV first, then Google TV / Android TV and Fire TV, with others (Samsung, LG, Roku) after that. You sign in from the phone, pick filters and a movie, and **Watch this** opens the streaming app or shows where the DVD is, and logs the watch.

### Decisions for this round (December 2, 2026)

1. **Date style:** "Nov 9, 2026", with no leading zero.
2. **Tonight's "Seen it?":** "Not reviewed yet" becomes **"Not watched yet"**, matching the Shelf.
3. **Starter lists:** everyone starts with **Want to watch** and **Watched**.
4. **Name:** **Custom fields**.
5. **Shipping:** Milestones 8 to 13 go out together in **one update**, with one data version (`SchemaV5`).

---

## Recommended order

The goal is to get a beta into testers' hands quickly, then ship improvements as TestFlight updates.

| Milestone | What's in it | Why this order |
|---|---|---|
| **0. Beta foundation** | Developer account, final bundle ID, remove the hard-coded "Ella" user, onboarding, data versioning, privacy policy, first TestFlight build | Testers can't use an app that's someone else's shelf. Data versioning must come before testers have real data. |
| **1. Quick wins** | Cloud icon, trailer link, shelf sorting, Tonight star filter, standard search, settings screen | Small, visible improvements that don't change saved data much. |
| **2. Collection depth** | Multiple watch dates, locations, tags | These change the saved data, so they're grouped into one data update. |
| **3. Family** | Family members, who has seen what, family ratings | Builds on watch history from milestone 2. |
| **4. Own it instead** | Subscription suggestions, buy links | Needs real "where to buy" data, which comes with the catalog upgrade. |
| **5. Social** (built) | Accounts, following friends, public or friends-only | Needs a server, sign-in, and extra App Store rules. Biggest piece. |
| **6. Straight to details** (built) | Remove the flip-card carousel: tapping a movie anywhere opens its detail screen | Doesn't depend on anything else and is small. |
| **7. Small fixes** (built) | Tonight's "Rewatch" means "watched before"; loan return dates with a reminder | Answers to open questions 2 and 3. Small and on-device only. |

**Order from here (decided November 9, 2026):** Milestone 6, then 7, then 5. Social waits for the Apple Developer Program membership, since CloudKit and Sign in with Apple can't be tried on a device without it.

**Update (December 2, 2026):** Every milestone is now built, and the small leftovers are fixed. You've enrolled in the Apple Developer Program. Social is in the code with its capabilities; to try it, pick your team and follow the Friends setup in TESTFLIGHT.md.

### Milestone 1 status (October 27, 2026): built

| Feature | What was built |
|---|---|
| Cloud icon | Digital shows `icloud` (filled on poster badges), Streaming shows `tv`, DVD keeps the disc. |
| Trailer link | **Watch trailer** on the detail screen and the flip-card back opens a YouTube search for "<title> <year> official trailer". Exact trailers wait for the TMDB key. |
| Shelf sorting | Sort menu: A to Z (default, ignoring The/A/An), Last watched (never watched first, then oldest), Recently added, Your rating. Remembered between launches. |
| Tonight star filter | **Your rating**: Any, 3★ and up, 4★ and up, 4.5★ and up, Not rated. If it contradicts "Reviewed it?", the other filter adjusts and a note explains why. The old "Rating" row is now labeled "Film rating". |
| Standard search | Native iOS search on Shelf with a large "Your shelf" title. One box searches title, director, cast, genre, and year; suggestions become tokens; All / Not reviewed / Reviewed are scopes while searching. A Search button opens it (or pull the shelf down). Format, service, and film rating moved to a Filter sheet. |
| Settings | A gear on Profile opens Settings: Account, Streaming services, Data (import, **export shelf as CSV**, load or remove sample movies, delete all data), and About. |

**Not yet tested.** Tests are paused, and the old search UI test, filter tests, and the Tonight "Rating" label will need updating when tests resume.

### Milestone 2 status (November 3, 2026): built

| Feature | What was built |
|---|---|
| Data version 2 | `SchemaV2` adds `WatchEvent`, `StorageLocation`, and `Tag`. Version 1 is frozen in `Models/SchemaV1.swift`; the upgrade is a lightweight migration (`lastWatched` is renamed `legacyLastWatched`). On launch, `CollectionStore.upgradeLegacyData()` turns each old date into the first watch and puts every DVD on the Shelf. Checked on the simulator's existing version 1 shelf. |
| Multiple watch dates | The detail screen's Watched check is still one tap, and below it the watch history lists "3rd watch · Oct 21, 2026" rows, newest first. Tap a watch to change its date or note, or delete it. **Log another watch** adds one. Unchecking with several watches asks first. Future dates aren't allowed. The flip-card back and detail show "Last watched … · 3 times". Letterboxd diary imports bring in every logged watch. |
| Locations | DVDs get **Where it is**: Shelf, Loaned out (who has it and since when), or a custom place. It's in the add and edit forms, and on the detail screen with **Move** and **Mark returned** (back to where it was). The detail screen's old "Location:" label is now "Format:". The filter sheet has a "Where it is" filter. |
| Editing locations | **Settings › Organizing › Locations**: add, tap to rename, drag to reorder, swipe to delete (discs move to Shelf after a confirmation). Shelf and Loaned out can be renamed but not deleted. Settings also lists what's loaned out right now. |
| Tags | Tags as colored chips on the detail screen, flip-card back, and forms, chosen in a tag picker that can also make new ones. Names are unique, ignoring capitals. Filter by tags on the Shelf (filter sheet, search text, and "Tag:" search tokens) and on Tonight. **Settings › Organizing › Tags**: add, rename, recolor, merge, delete. |
| Import and export | The CSV export adds Where, Times Watched, and Tags columns. The spreadsheet import reads Where and Tags back, making new locations and tags as needed. |

**Still open:** whether Tonight's "Rewatch" should mean "watched before" instead of "reviewed" (unchanged for now). **Tests are out of date** where they set `lastWatched` directly, call `updateLocation`, or check the Letterboxd watch date; catch these up when tests resume.

### Milestone 3 status (November 9, 2026): built

| Feature | What was built |
|---|---|
| Data version 3 | `SchemaV3` adds `FamilyMember` and `FamilyRating`, plus `WatchEvent.viewers` (who was there) and `OwnedTitle.familyRatings`. Version 2 is frozen in `Models/SchemaV2.swift`; the upgrade is lightweight, since it only adds tables and empty relationships. |
| Settings › Family | Add up to 15 members with a name, an optional age, and an avatar color. Tap to edit, drag to reorder, swipe (or **Remove** in the edit sheet) to delete. Removing someone asks first and says how many ratings and watches it affects; your own watches stay. Each row shows how many titles they've seen. |
| Detail screen | A **Family** section (shown once you've added someone) with "Not seen by: Sam, Riley" or "Everyone has seen it", and one row per member: a seen check, "Last watched … · 2 times" or "Seen", and their own half-star rating. Rating something marks it seen. Unchecking someone who rated it or was at logged watches asks first. Long-press their stars to clear a rating. |
| Who was there | The watch sheet (**Log another watch** or tapping a watch) has **Who was there?** chips. Watch history rows say "with Sam and Riley". The one-tap Watched check doesn't tick anyone. |
| Shelf filter | **Not seen by** in the filter sheet. Picking several shows titles none of them have seen. |
| Tonight | **Who's watching?** at the top. With two or more picked: "None of them have seen it" or "Most haven't seen it" (at least half). If the youngest has an age under 17, a chip like "G and PG for Sam (8)" limits picks to fitting ratings (under 13: G, PG, TV-Y, TV-G, TV-PG; 13 to 16: also PG-13 and TV-14). Titles without a film rating are left out while it's on. Tap the chip to turn it off for that group, or turn the suggestion off entirely in Settings › Family. |
| You in the family | Once you're signed in and have added family, your profile name and photo appear first in Tonight's **Who's watching?** and the Shelf's **Not seen by**, and in the detail screen's "Not seen by" summary. What you've seen is your own Watched check (any logged watch). Turn it off with the switch at the top of Settings › Family. You're not in "Who was there?", since every logged watch is already yours, and you don't count toward the 15. |
| Privacy | Family data stays on the phone and isn't in the CSV export. `docs/privacy.md` now lists it. Delete all data removes family members too. |

**Decided along the way:** open question 5 (family ages) is answered as "suggest ratings, with an off switch". Ages are stored as typed and don't increase on their own, so they need editing as kids get older. **Tests weren't added or run.** No existing test uses the changed APIs, but family features have no tests yet.

### Milestone 4 status (November 9, 2026): built

| Feature | What was built |
|---|---|
| "Own it instead" card | On a **Streaming** title's detail screen, below Family: "Keep it even if you leave Netflix", a **Search eBay for a disc** button (eBay search for "<title> <year> DVD Blu-ray"), and **Buy digitally** links to the stores that sell it. **Bought it? Change it to DVD or Digital** opens Edit. |
| Where-to-buy data | TMDB's watch providers (JustWatch data) for the phone's country, falling back to the US. Streaming-only titles show **"No way to own this yet"**, plus a note that eBay may still have a disc. Checked live: Inception lists Amazon, Apple TV, Google Play, YouTube, and Fandango at Home; Glass Onion lists none. Results are remembered for the session. |
| Store links | TMDB doesn't give per-store links, so in the US each store opens its own search for the movie (Apple TV, Amazon, Google Play, YouTube, Fandango at Home). Other stores and other countries open TMDB's where-to-watch page. |
| Without data | TV shows, hand-entered titles, no TMDB key, or offline: the card still shows eBay, plus Apple TV and Amazon searches. |
| Settings | New **Suggestions** section with an **Own it instead** switch (on by default). The JustWatch credit is on the card and in About. `docs/privacy.md` says what's sent to TMDB for this. |

**Not built (later extras):** affiliate links and the "Subscription check-up" screen. **Open question 11** is answered for now as "the phone's country, US fallback", but store search links are US sites only. **Tests weren't added or run.** `RemoteMovieCatalog` gained `purchaseOptions(movieID:region:)` with a default, so existing test fakes still compile.

### Milestone 6 status (November 9, 2026): built

| Change | What was done |
|---|---|
| Straight to details | Tapping a Shelf poster (with any search, review chip, filter, or sort) opens the title's detail screen, zooming in from the poster. Back returns to the Shelf as it was. There's no next or previous anywhere. |
| Removed | `TitleDeckView`, `TitleDeckViewModel`, `FlipCard`, `Route.titleDeck`, `DeckTests.swift`, and the `testFlipCardAndStepThroughDeck` UI test. |
| Kept from the card back | Genres and runtime ("Romance, Drama · 1h 39m") were only on the card back, so they now show under the poster on the detail screen. Everything else was already there. |
| Other screens | Tonight and Reviews already opened the detail screen; they don't zoom, since only Shelf posters are zoom sources. |

**Tests:** the runtime text check ("1h 39m") lived in `DeckTests.swift` and went with it; add it back with the other tests later, along with a UI test that a poster tap opens the detail screen. The app and test targets build.

### Milestone 7 status (November 9, 2026): built

| Change | What was built |
|---|---|
| Rewatch on Tonight | The group is now **Seen it?**: Not reviewed yet, Anything, Rewatch. Rewatch means at least one logged watch. Rewatch with "Not rated" now works together (watched but not reviewed); only "Not reviewed yet" with a star level still adjusts the other filter. On the sample shelf, Rewatch shows 11 titles instead of 2. |
| Loan return dates | Loaning a disc (Move, Edit, or the add form) has a **Due back** switch. Turning it on picks a date two weeks out, which you can change; past dates aren't allowed. The detail screen shows a separate "Due back Nov 23, 2026" tag, or "Overdue since …" once it's late. Settings lists the due date with each loaned disc. Mark returned clears it. |
| Reminders | A notification at 9 AM on the due day: "Ask Sam for Inception back". Permission is asked the first time a due date is set, not at launch. Reminders are rebuilt after every shelf change, so returns, new dates, deleted titles, and Delete all data stay correct. UI tests and previews never schedule real ones. |
| Data version 4 | `SchemaV4` adds `OwnedTitle.loanDueOn`. Version 3 is frozen in `Models/SchemaV3.swift`; the upgrade is lightweight. |
| VoiceOver fix | Shelf posters' accessibility frames were about 252 pt wide (overlapping their neighbors) because the poster art's corner circle hung past the edge. It's now drawn in a Canvas, so each frame matches its poster (174 pt on iPhone 17). |
| Layout fix | The Move sheet no longer shrinks to a narrow column when Shelf is picked. |

**Checked on the simulator:** poster frames, loaning with a due date and marking it returned, and the Tonight changes. The reminder itself wasn't tried, since the test mode used turns notifications off. **Tests are out of date:** `TonightTests.defaultsToNotReviewed` expects Rewatch to return the 2 reviewed titles. **Small leftovers (fixed December 2, 2026):** the "Since" and "Due back on" pickers now both show the full "Nov 9, 2026" style, and the Locations hint wraps at the column's edge.

### iPad and resizable layouts (November 18, 2026): built

| Change | What was done |
|---|---|
| iPad | The app now runs on iPad (`TARGETED_DEVICE_FAMILY = 1,2`) in all four orientations, with a generated launch screen and no full-screen lock, so it also works in Split View and Stage Manager. The code had no legacy screen-size APIs to replace. |
| Readable width | Screens keep their content in a centered column up to 720 pt wide (`readableWidth()` in ScreenChrome, sizes in `Theme.Layout`), so text and forms don't stretch across a 13-inch screen. The scroll area stays full width. Sheets already appear as centered form sheets. |
| Detail screen | With regular width (iPad, or a wide window) it's two columns up to 1040 pt: poster and info on the left, progress, family, and "Own it instead" on the right. Narrow windows and iPhone stack them as before. |
| Shelf | The poster grid fills the width: 6 columns on a 13-inch iPad in portrait, 8 in landscape. |
| Tab bar and Tonight | The tab buttons and the "Pick one for me" bar stay grouped in the middle (up to 640 pt). On iPad, Tonight's Mood and Genre rows wrap instead of scrolling sideways. |

**Checked on the iPad Pro 13-inch simulator** in portrait and landscape: Shelf, detail, Tonight, Add, Reviews, Profile, and Settings, with no overlap or crashes.

**Redesigned for iPad (same day).** On iPad full screen or a large window (`usesWideLayout`: regular width and height), the app now:
- Uses a **sidebar** on the left ("Movie Library" and the five tabs) instead of the bottom bar.
- Draws everything **two text sizes larger** than the person's own setting.
- Shows **bigger Shelf posters** (3 across in portrait, 4 in landscape) and a 300 × 450 poster on the detail screen, whose right column opens with the title as a large heading.
- Puts **Tonight's filters beside a results panel** with the match count, "Pick one for me", and every matching poster, updating as filters change.
- Lays out **Settings, Profile, Reviews, and Add in two columns**.

iPhone, iPhone landscape, and narrow iPad windows (Split View) keep the phone layout. The tab highlight now switches instantly, without fading through a brown blend. Checked again on the 13-inch simulator in both orientations. Not yet tried: iPad mini, Split View sizes, and a real iPad. **Small leftovers:** fixed December 2, 2026: in two columns, the poster, genres, and format now line up on the left with the info rows. iPhone keeps the centered poster as the design's hero. Very long titles still shorten on Shelf tiles. That's on purpose for a fixed-size poster, and VoiceOver reads the full title.

### Milestone 5 status (December 2, 2026): built, needs CloudKit setup

| Feature | What was built |
|---|---|
| Sign in with Apple | Profile › Friends (or Settings › Account › Set up Friends) shows what Friends does and a **Sign in with Apple** button. Only the name scope is asked for. The Apple user ID is kept on the phone, and at launch the app checks it's still valid, signing out of Friends if it was revoked. The on-phone profile stays as it is, and its name becomes the friends account's name (kept in step when it's edited). The profile photo isn't uploaded. |
| @handle | After signing in: "Pick your handle", suggested from the profile name. 3 to 20 lowercase letters, numbers, or underscores, and unique (each handle is its own CloudKit record, so a second claim fails). Can't be changed later. |
| Mutual friends | **Find people** looks up an exact @handle. Only Public accounts are found, unless you opened their invite link or they asked you first. **Add friend** sends a request; they **Accept** or **Decline** under **Requests (n)**. Requests you sent can be cancelled. Friends can be removed. |
| Invite links | **Invite** shares `movielibrary://friend/<handle>` through the share sheet. Tapping it opens Friends with that person ready to add, even if they're Friends only. |
| Feed | Newest first: reviews (the dark review card, with stars and text), watches ("Watched Paddington 2 (2017)" with the note), and shelf titles ("Added Arrival (2016) · DVD"). Pull to refresh. |
| Sharing | Settings › Account › Friends: **Friends only** (default) or **Public**, and switches for reviews and ratings, shelf, and watch activity (all on). The shelf is republished two seconds after any change, sending only what changed; turning a switch off removes those items. Up to 100 recent watches are shared. Who watched with you, family ratings, locations, loans, tags, and services are never sent. |
| Report and block | Every person and feed item has **Report** (an email to `AppInfo.feedbackEmail` with their handle and the item) and **Block** (hides them both ways and stops requests, after a confirmation). Report appears once the feedback email is set. |
| Delete account | Settings › Account › **Delete friends account** removes the handle, account, friendships, and everything shared, after a confirmation (App Store guideline 5.1.1(v)). **Sign out of Friends** leaves the account in iCloud. "Delete all data" signs out of Friends without deleting it. |
| Sample friends | Removed (`FriendReview` and its samples). Previews and UI tests use `InMemorySocialService`, which has three sample people. |
| How it's stored | CloudKit's public database, four record types: `Account`, `Handle`, `FriendLink`, `Activity`. Each person writes only their own records, since only a record's creator can change it. A friendship is two `FriendLink`s, one each way, both in the `friend` state. See DATA_DESIGN.md. |
| Shelf stays local | The app now has CloudKit, so the SwiftData store sets `cloudKitDatabase: .none` to keep the shelf on the phone. Without it the store wouldn't open. |

**Checked:** the app and test targets build, and the Friends previews (signed in with sample friends, and signed out) render. **Not yet tried:** real CloudKit and Sign in with Apple, which need the team picked, an iCloud-signed-in device, and the CloudKit indexes (TESTFLIGHT.md › Set up Friends). Two accounts are needed to try requests end to end. **Tests:** none added; `ModelTests` "Friend initials" now checks `SocialAccount.initials` since the sample reviews are gone.

**Fixed the same day:**
- **Friends only is now enforced by iCloud.** Shared items moved out of the public database into a "Shared" zone in each person's *private* database, shared with a zone-wide `CKShare` (`publicPermission = .none`). On every refresh, the share's participants are set to exactly the current friends (added read-only by their iCloud user ID), so removing or blocking someone takes their access away. Each phone accepts its friends' shares and reads them from the shared database. The share link is on the public Account record, which is safe because only added participants can open it. Public now means "can be found by @handle"; either way only friends see what's shared. `CKSharingSupported` is in the Info.plist. Still public: names, handles, sharing switches, and friend links, which are needed to find people and send requests.
- **Sign in with Apple is revoked on account deletion.** Delete friends account asks the person to confirm with Apple, sends the fresh one-time code to `supabase/functions/revoke-apple-signin` (a stateless Supabase Edge Function that holds the Sign in with Apple key), and the function trades the code for a token and revokes it. No database. If `AppInfo.appleRevocationURL` isn't set or the call fails, the data is still deleted and the person is told how to turn off Sign in with Apple in Settings. Setup is in TESTFLIGHT.md.

**Still to know:**
- **A friend's items show up after both phones refresh,** since each phone adds the other to its share and accepts theirs.
- **Handles can't be changed,** and search is exact @handle only.
- **No push notifications** for new requests yet; they show next time Friends is opened. (The iCloud capability added `aps-environment`, which CloudKit subscriptions could use later.)

Milestones 0 and 1 together are the fastest path to a useful beta. Social features can wait for a later beta, and they bring the most App Store review requirements.

---

## App Store and TestFlight readiness

### Milestone 0 status (October 27, 2026)

All the code work is done. What's left needs your Apple and TMDB accounts. Follow **[TESTFLIGHT.md](TESTFLIGHT.md)** step by step.

**On hold (Oct 27):** the TMDB key and deployment steps wait until closer to beta. TMDB asks for a hosted app or website before issuing a key. Until then the app uses the bundled 200 movies, and everything else works without the key.

| Item | Status |
|---|---|
| Developer account | **To do (you):** join the program and pick your team in Signing & Capabilities. |
| Bundle ID | **Decided:** keeping `brownk1.MovieCollection`. |
| Replace hard-coded Ella | **Done.** First launch is empty, with no sample data and no sign-in. Guests use Shelf, Add, Tonight, and Reviews with their own movies, and empty states point them to Add. Profile and Friends show a sign-in page instead (name and photo, then services). Signing in keeps everything they already added. Signed-in users can load or remove the sample movies in Profile › About. Friends is labeled "coming soon". "Sign in" currently saves the profile on the phone only; real accounts that back up and sync come with Milestone 5. |
| Data versioning | **Done.** `SchemaV1` and `RewindClubMigrationPlan` in `Models/SchemaVersions.swift`. Every store goes through `CollectionStore.makeContainer`. |
| Movie data | **Done in code. Needs your key.** Live TMDB search in the add form, cover scanner, and spreadsheet import, with the bundled 200 movies as the offline fallback. The TMDB credit is on the Add tab and in Profile › About. **To do (you):** TESTFLIGHT.md step 2. |
| Privacy policy and support page | **Written:** `docs/privacy.md` and `docs/index.md`, ready for GitHub Pages. **To do (you):** host them, then set `AppInfo.privacyPolicyURL` (TESTFLIGHT.md step 3). |
| Feedback link | **Done in code.** "Send feedback" appears in Profile › About once `AppInfo.feedbackEmail` is set. |
| Export compliance | **Done.** `ITSAppUsesNonExemptEncryption = NO`. |
| Privacy manifest | **Done.** `PrivacyInfo.xcprivacy` declares the UserDefaults reason (CA92.1) and no tracking. |
| Devices | **Changed November 18, 2026:** iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`). "Designed for iPhone" on Mac and Vision Pro is still off. |
| App category | **Done.** Entertainment. |
| Formatter cleanup | **Done.** `.swift-format` matches the project's 4-space style; all 249 style issues fixed. |
| TestFlight text | **Written:** the beta description and "What to Test" are in TESTFLIGHT.md. |
| First TestFlight upload | **To do (you):** TESTFLIGHT.md steps 4–6. |
| Tests | **Paused** while features are built. The guest and sign-in changes are covered by the last test run. |

### Things that block the first TestFlight build

1. **Join the Apple Developer Program.** It costs $99 a year. In Xcode, sign in under Settings › Accounts, then pick your team under the target's Signing & Capabilities.

2. **Choose the final bundle ID before the first upload.** It's currently `brownk1.MovieCollection`. An App Store app record is tied to its bundle ID forever, so pick the real one now, for example `com.kyleebrown.movielibrary`. The project and target can keep the name "MovieCollection". Only the bundle ID and display name matter to users.

3. **Replace the hard-coded "Ella Lauren" user.** Right now every tester would see Ella's photo, name, and 30 seeded movies.
   - Add a short onboarding flow covering your name, an optional photo, and which streaming services you pay for. The services part reuses the new subscriptions sheet.
   - Start with an empty shelf, plus a "Load a sample shelf" option for people who want to look around. The seeder already exists. It just needs to become opt-in.
   - Hide or label the sample Friends reviews, for example "Coming soon", until social features exist.
   - Code changes:
     - `UserProfile.ella` becomes a saved, editable profile.
     - `ShelfSeeder` runs only on request.
     - `ProfileView` reads the saved profile.

4. **Version the saved data before testers have any.** SwiftData can upgrade data between app versions if the models are versioned.
   - Wrap the current models in a `VersionedSchema` (version 1) and add a `SchemaMigrationPlan`.
   - Milestone 2 then becomes version 2 with a planned migration, for example turning each existing `lastWatched` into the first watch event.
   - Without this, a later update could wipe or crash testers' shelves.

5. **Check the movie data license.**
   - The 200-movie catalog comes from a Kaggle dataset built from TMDB (The Movie Database) data. TMDB's terms require attribution, and commercial use needs approval.
   - For a beta, the safest path is to switch the catalog to the TMDB API with the required credit line: "This product uses the TMDB API but is not endorsed or certified by TMDB." See [the catalog note](#a-note-on-the-catalog).
   - The film ratings (G, PG, PG-13, and so on) in the current file were filled in by hand. TMDB's certification data should replace them.

6. **Write a privacy policy and host it at a URL.** Every app needs one, even one that collects nothing. For the beta:
   - Everything is stored only on the device.
   - The camera is used only to read case text on the phone.
   - Nothing is sent anywhere.
   - That changes once social features or the TMDB API arrive, so update the policy then.

7. **Add the export compliance key.** Add `ITSAppUsesNonExemptEncryption = NO` to the Info.plist. Otherwise App Store Connect asks about encryption on every upload.

8. **Decide on iPhone only, or iPhone and iPad.** The target currently includes iPad, which is device family 1 and 2.
   - Either make it iPhone-only for the beta, or test the layouts on iPad first.
   - iPhone-only is faster. iPad can come later.

### Uploading a beta

1. Create the app in App Store Connect under My Apps, then the plus button. Use the final bundle ID and the name "Movie Library". Check that the name is available, since App Store names must be unique.
2. In Xcode, choose "Any iOS Device" as the destination. Then choose Product › Archive, then Distribute App › App Store Connect › Upload.
3. **Internal testing.** You can invite up to 100 people on your App Store Connect team with no review. It's best for the first round.
4. **External testing.** You can invite up to 10,000 people with a public link. The first build needs a quick Beta App Review, usually about a day. Fill in the beta description, what to test, and a feedback email.
5. TestFlight builds expire after 90 days, so plan to upload updates regularly.
6. **Optional: Xcode Cloud.** It can build, test, and upload to TestFlight automatically on each push.

### Nice to have before beta

- ~~**An in-app feedback link.**~~ Done; set `AppInfo.feedbackEmail` to turn it on.
- **Tests on Command-U.** Add both test targets to the main scheme and set the unit tests' Host Application in Xcode. Then Command-U runs every test.
- ~~**Formatter cleanup.**~~ Done.
- **A real-device check.** See TESTFLIGHT.md step 7.

### Before public App Store release, not needed for TestFlight

- **Screenshots** at the currently required iPhone sizes, plus an app description, keywords, support URL, and marketing URL.
- **The age rating questionnaire.** Social features with posted content can raise the age rating.
- **App Privacy labels.** These are the "nutrition label" in App Store Connect, and they must match what the app really collects.
- **If social features ship,** the [social requirements](#app-store-rules-for-social-features) apply.

---

## Feature plans

### 1. Multiple watch dates

**Goal.** Log every time a title is watched: 1st watch, 2nd watch, and so on, each with its own date.

**How it works**
- The detail screen's "Watched" check becomes a **Watch history** section:
  - It lists "1st watch · Sep 25, 2024", "2nd watch · Oct 21, 2026", and so on, newest first.
  - **Log a watch** adds one, with a date picker that defaults to today.
  - Swipe or tap a watch to edit or delete it.
  - The first tap on an unwatched title still works as a one-tap check-off.
- The shelf card and flip-card back show the latest watch, plus a count like "Watched 3 times".
- Letterboxd diary imports can bring in every logged watch, not just the latest. Diary rows already mark rewatches.

**Data changes**
- **A new `WatchEvent` model** stores a date and an optional note, with a link to its title. Deleting a title deletes its watches.
- **Watch info becomes calculated.** `OwnedTitle.lastWatched` becomes the newest watch event, and a new `watchCount` counts them.
- **Existing data upgrades.** The migration turns each existing `lastWatched` into one watch event.
- **Ready for family.** A watch event can later record which family members were there.

**Code touch points**
- **Detail screen.** `TitleDetailViewModel.setWatched` changes, and the detail screen gets a watch history list.
- **Progress bar.** `AppViewModel.watchedCount` stays the same, since a title counts once it has any watches.
- **Tonight.** "Rewatch" could mean "watched before" instead of "reviewed". This is worth deciding.

**Edge cases.** Unchecking Watched on a title with several watches asks "Remove all 3 watches?" first. Dates in the future aren't allowed.

**Tests.** Ordinal labels (1st, 2nd, 3rd, 11th, 21st), latest-date calculation, migration from one date, and Letterboxd diary import.

**Effort: M**

---

### 2. New icon for digital copies

**Problem.** The download arrow on "Digital" looks like a button that downloads or plays the movie.

**Options**

| Icon (SF Symbol) | Reads as | Notes |
|---|---|---|
| `icloud` (recommended) | "In the cloud" | Familiar and passive. Matches your idea. |
| `cloud.fill` | Same, bolder | Better at small badge sizes on posters. |
| `externaldrive.badge.icloud` | "Stored online" | More literal, but busy at small sizes. |
| `square.stack` | "In your library" | Neutral, but less clearly "digital". |

**Recommendation.** Use `icloud` on tags and `cloud.fill` on small poster badges.

**Also consider changing the streaming icon.** The current cast icon, `airplayvideo`, has the same problem, since it looks like you can play to a TV. Options:
- `tv` is a TV screen.
- `play.tv` is less passive.
- `antenna.radiowaves.left.and.right` means a service.

The DVD disc icon is fine, since it already reads as a thing you own.

**Code change.** This is one line per format in `MediaFormat.systemImage`, in `Views/Components/Tags.swift`.

**Effort: S**

---

### 3. Trailer link

**Goal.** A **Watch trailer** button on the detail screen and the flip-card back, since your family loves trailers.

**How it works**
- **Now, with no API needed.** The button opens a YouTube search for "<title> <year> official trailer". It works for every title, including hand-entered ones.
- **Later, with the TMDB catalog.** TMDB's videos endpoint gives the exact official trailer for each movie, so the button can open that video directly.
- The link opens in the YouTube app if it's installed, otherwise in Safari.
- **Optional extra.** An in-app player using `SafariViewController`, so viewers stay in Movie Library, plus a "Trailer night" mode on Tonight that queues trailers for the matching movies.

**Code changes**
- Add `TitleDisplay.trailerURL(title:year:)`, next to the existing `imdbURL`.
- Add a button next to the IMDb link.

**Effort: S**, or **M** with the TMDB exact-trailer version.

---

### 4. Standard shelf search

**Goal.** Make search work the way people expect from iOS apps.

**Today.** Tapping the fake search bar opens a big custom panel that mixes search text and every filter.

**Proposed**
- **A real search field.** Tap it and start typing right on the shelf. It has a clear button, a Cancel button, and the keyboard's Search key, and results update live in the grid.
- **One search box for everything.** Typing searches title, director, cast, genres, and tags at once. No separate Actor, Director, and Year boxes are needed.
- **Suggestions while typing.** For example "Director: Christopher Nolan" or "Genre: Comedy". Tapping one turns it into a search token, a chip inside the field, which is the standard iOS pattern.
- **Filters move to a separate Filter button** with a count badge, next to the search field. It opens a sheet with format, service, rating, location, and tags.
- **Review chips become search scopes.** All, Not reviewed, and Reviewed become the standard segmented scope bar under the field.
- **"No results" uses Apple's built-in search empty state,** with a "Clear filters" button.
- **Recent searches** are optional.

**Design choice to make.** SwiftUI's built-in `.searchable` needs the system navigation bar, which the app currently hides for the custom headers.
- **Option A, native.** Show the system bar on the Shelf only, with a large "Your shelf" title and `.searchable`. It's the most "standard", and you get scopes, tokens, and suggestions for free.
- **Option B, custom.** Keep the custom header, but make the search field real and inline with the same behaviors. It matches the current design more closely.
- **Recommendation: Option A,** because it's closest to iOS best practices and less code to maintain.

**Code changes**
- The search panel in `ShelfSearchOverlay.swift` is mostly replaced.
- `ShelfViewModel.Filters` simplifies to one query, tokens, and filter-sheet settings.

**Effort: M**

---

### 5. Locations for physical copies

**Goal.** For DVDs and Blu-rays, track where the disc physically is. "Shelf" and "Loaned out" come built in, and you can add your own, like "Living room cabinet" or "Grandma's house".

**How it works**
- **Edit and add forms.** Physical copies get a **Location** picker: Shelf, Loaned out, and any custom locations.
- **Loaned out details.** Choosing **Loaned out** asks who has it, either a typed name or a family member, and since when. The detail screen then shows "Loaned to Sam since Oct 3". A **Mark returned** button moves it back to its previous location.
- **Showing the location.** The detail screen and flip-card back show it, for example "Location: Living room cabinet".
- **Filtering.** The shelf filter sheet gets a Location filter. One useful view is "what's loaned out right now".

**Data changes**
- **A new `StorageLocation` model** stores a name, a sort order, and whether it's built in, either Shelf or Loaned out.
- **Title links.** An `OwnedTitle` gets a location for DVDs, a loaned-to name, and a loaned-on date.
- **Existing data upgrades.** The migration sets every existing DVD to "Shelf".

**Naming conflict to fix.** The detail screen already uses "Location:" for how you own it, like "Owned · DVD". That label should become **"Format:"** or **"How you have it:"**, so "Location" can mean the physical place.

**Effort: M**

---

### 6. Editing locations in settings

**How it works.** **Settings › Locations** lists every location.
- **Add** a location with a name.
- **Rename** a location by tapping it.
- **Reorder** locations by dragging.
- **Delete** a location by swiping. Discs stored there move back to "Shelf", after a confirmation like "3 discs will move to Shelf".
- "Shelf" and "Loaned out" can be renamed but not deleted, since they're the defaults the app relies on.

**Effort: S**, once location data from feature 5 exists.

---

### 7. Tonight filter for your star rating

**Goal.** Filter Tonight's picks by your own star rating, for example "only movies I rated 4 stars or more".

**How it works**
- A new **Your rating** row of chips with these options: **Any**, **3★ and up**, **4★ and up**, **4.5★ and up**, and **Not rated**.
- Choosing a star level only makes sense for reviewed titles. If "Reviewed it?" is set to "Not reviewed yet", the app switches it to "Anything" and shows a short note, so the filters don't cancel each other out.
- Today the "Rewatch" option means "reviewed". With feature 1, it can mean "watched before", which pairs nicely with this filter.

**Code changes**
- Add `TonightViewModel.minimumRating` and include it in `fits(_:)`.
- Add one more chip group in `TonightView`.

**Effort: S**

---

### 8. Shelf sorting

**Goal.** A sort menu on the Shelf.

**Sort options**

| Sort | Order | Notes |
|---|---|---|
| **A to Z** (default) | Title order, ignoring "The", "A", and "An" | So "The Matrix" sorts under M. |
| **Last watched** | Longest since you watched it first | Great for finding rewatch ideas. |
| Recently added | Newest first | Optional extra. |
| Your rating | Highest first | Optional extra. |

**Undecided: never-watched titles in "Last watched".** Do they go first, since it's been "forever", or at the end? A third option is a separate "Never watched" group at the top. Recommendation: a "Never watched" group first, then oldest watch first. See the [open questions](#open-questions).

**How it works**
- A **Sort** button next to the search field opens a menu with a checkmark on the current choice.
- The choice is remembered between launches.
- The current sort shows subtly, for example "Sorted by last watched".

**Code changes**
- Add a `ShelfViewModel.sortOrder` enum, saved with `@AppStorage`.
- `visibleTitles` sorts after filtering.

**Effort: S**

---

### 9. Tags

**Goal.** Make your own tags, like "Christmas", "Comfort movie", "Date night", or "Kids' favorites", and put any number on each title.

**How it works**
- **Adding tags.** The detail screen shows a title's tags as chips. **Add tag** picks existing tags or creates a new one inline. The edit and add forms get the same picker.
- **Filtering.** The shelf filter sheet and search tokens filter by tag. Tonight gets an optional Tags row too, like "something from Date night".
- **Managing tags.** **Settings › Tags** lists every tag with how many titles use it. You can rename, recolor, delete, or merge two tags into one.

**Data changes**
- **A new `Tag` model** stores a name and a color picked from the theme palette.
- **Many tags per title.** Each title can have many tags, and each tag many titles.
- **Unique names.** Tag names are unique, ignoring capitals, so "christmas" and "Christmas" are the same tag.

**Tests.** Creating, renaming, merging, deleting a tag that's in use, filtering by tag, and that tag names are unique.

**Effort: M**

---

### 10. Settings screen

Profile is filling up, so settings get their own screen. A gear button on Profile opens a **Settings** screen with these sections:

| Section | Contents | Feature |
|---|---|---|
| Account | Name, photo, public or friends-only | onboarding, 14 |
| Streaming services | The existing subscriptions sheet | done |
| Locations | Manage locations | 6 |
| Tags | Manage tags | 9 |
| Family | Manage family members | 12 |
| Suggestions | "Suggest ways to own subscription movies" toggle | 11 |
| Data | Import, export your collection as CSV, delete all data | export is new |
| About | Privacy policy, send feedback, TMDB credit, version | App Store |

Simple on and off choices are saved with `@AppStorage`. Lists like locations, tags, and family are saved with SwiftData.

**Effort: S** for the screen, with each section counted in its own feature.

---

### 11. "Own it instead" suggestions

**Goal.** For movies you only have through a subscription, suggest ways to own it, so you can eventually drop subscriptions. It's on by default, with a toggle in Settings.

**How it works.** On the detail screen of a **Streaming** title, a card titled "Own it instead" shows:
- **Search eBay** opens an eBay search for "<title> <year> DVD Blu-ray".
- **Buy digitally** links to where it's sold digitally, such as Apple TV, Amazon, or Fandango at Home.
- If the movie can't be bought anywhere, which is common for streaming originals, it says **"No way to own this yet."**

**Where the data comes from**
- **The simple version.** Always show eBay and store search links. It works today, but it can't know when something is streaming-only.
- **The accurate version.** TMDB's "watch providers" data, which comes from JustWatch, lists per country where a movie can be streamed, rented, or bought. If there are no "buy" options, the card shows "No way to own this". It needs the TMDB catalog upgrade. TMDB requires crediting JustWatch for this data.
- **Region.** Use the user's country, starting with the US.

**Possible later extras**
- **Affiliate links,** through the eBay Partner Network or Amazon Associates. This could earn a little money, but it needs a disclosure in the app.
- **A "Subscription check-up" screen.** It lists each subscription with how many of your movies depend on it. This helps decide which service to cancel.

**Effort: S** for the simple version, **M** for the accurate version with TMDB.

---

### 12. Family members

**Goal.** Add up to 15 family members, each with a name and age. You can then see who has seen each movie, when they last watched it, and their own star rating. This is just for you. Family members don't have accounts, and nothing is shared.

**How it works**
- **Settings › Family.** Add, edit, or remove family members, up to 15. Each gets a name, an age, and a color for their avatar circle.
- **A Family section on the detail screen** has one row per member:
  - Seen or not seen, with a quick check.
  - Their last watch date.
  - Their own half-star rating, using the existing star picker.
- **Logging a watch** (feature 1) can tick who was there, which updates everyone at once.
- **Shelf filter: "Not seen by".** Pick one or more family members to find what they haven't seen.
- **Tonight: "Who's watching?"** Tap the family members on the couch to show only movies none of them have seen, or ones most of them haven't.
  - It can also suggest a rating cap from the youngest viewer's age, for example under 13 suggests G and PG. You can turn that suggestion off.
- **Detail screen summary,** such as "Not seen by: Sam, Riley".

**Data changes**
- **A new `FamilyMember` model** stores a name, an age, a color, and a sort order. The app enforces the limit of 15.
- **A watch event records** which members were there.
- **A new `FamilyRating` model** links a member, a title, and a rating.
- **Deleting a member** removes their ratings and their place in past watches, after a confirmation.

**Privacy.** Family names and ages, which may include children, should stay **on the device only**, even after social features exist. That keeps the app clear of children's data rules and is simpler to explain in the privacy policy.

**Effort: L**

---

### 13. Following friends

> **Decided November 9, 2026** (these replace the options below where they differ):
> - **Server:** CloudKit. **Sign-in:** Sign in with Apple only.
> - **Friends are mutual,** like Facebook: you send a request, and accepting it makes you friends both ways. There's no one-way following.
> - **Shared with friends:** reviews and ratings, your shelf, and watch activity ("Watched Inception · Oct 21"). Each one has its own switch in Settings › Account, all on by default. No "currently watching" status. Family data is never shared.
> - **Finding people:** search by @handle (Public accounts only) and invite links shared by text or AirDrop. No contacts matching.
> - **Reports and blocking:** reports go to the feedback email for review; you can remove posts or accounts. Block is in the app. The feedback email isn't set yet: you're making a dedicated address (not a personal inbox), then it goes in `AppInfo.feedbackEmail`.
> - **Moving over:** Sign in with Apple turns today's on-phone profile into the account, keeping the name and photo. The sample friends go away.
> - **Blocked on:** the Apple Developer Program membership (not enrolled yet).

**Goal.** Follow real friends and see what they're watching and reviewing. This replaces today's sample Friends screen.

**What it needs.** This is the first feature that needs a **server and accounts**. Everything before it works on the device alone.

| Option | Good | Watch out for |
|---|---|---|
| **CloudKit** (Apple) | No server to run, cheap or free at small scale, uses the person's iCloud, Apple handles security | Apple devices only. Public search and following need careful design in CloudKit's public database. |
| **Supabase** or **Firebase** | Full control, easy search, works on Android and the web later | Another service to run and pay for. You handle sign-in, security rules, and moderation tools. |

**Recommendation.** Start with **CloudKit plus Sign in with Apple** for the beta, since it's Apple-only (iPhone and iPad) and cheapest to run. Choose Supabase if an Android version or website is likely soon.

**How it works**
- **A profile handle,** like @kylee, made during onboarding when social features ship.
- **Finding people.** Search for people. Only public accounts appear in search (see feature 14). You can also share an invite link.
- **Following.** Follow and unfollow. Following a friends-only account sends a request, and they approve or decline.
- **A Friends feed** shows reviews and ratings from people you follow, newest first, using the existing friend review cards.
- **Choosing what you share,** like reviews, ratings, and your shelf, plus "currently watching" if wanted. Family data is **never** shared.

#### App Store rules for social features

- **Guideline 1.2, user-generated content.** Apps where people post content must have:
  - A way to **report** content.
  - A way to **block** people.
  - A way to filter objectionable content.
  - Published contact info.
- **Guideline 5.1.1(v), account deletion.** If people can make an account, they must be able to **delete it from inside the app**.
- **Guideline 4.8, Sign in with Apple.** If you offer Google or other social sign-in, you must also offer Sign in with Apple or an equivalent private sign-in.
- **Privacy.** The privacy policy and App Privacy labels must be updated for account data and shared reviews.

**Effort: L**, the largest feature in this plan.

---

### 14. Public or friends-only account

**Goal.** Control who can find you and see your stuff.

| Setting | Searchable | Who can see your reviews and shelf |
|---|---|---|
| **Public** | Yes | Anyone |
| **Friends only** (recommended default) | No | Only people you've approved |

**How it works**
- **The toggle lives in Settings › Account.**
- **Switching to Friends only** hides you from search right away. It also hides your content from anyone you haven't approved.
- **Switching from Public to Friends only** asks whether to keep current followers or review them.
- **Your profile shows a small badge** for which mode you're in.

**Default.** Friends only (decided). People can switch to Public. Since friends are mutual, Public means searchable and anyone can see your reviews and shelf; becoming friends still takes an accepted request.

**Effort: M**, as part of feature 13.

---

### 15. Remove the flip-card carousel

**Goal.** No left-and-right carousel of movies anywhere in the app. Tapping a movie, including while the Shelf is narrowed to All, Not reviewed, or Reviewed, goes straight to that movie's detail screen.

**Today.** Tapping a Shelf poster opens the flip-card viewer (`TitleDeckView`): cards side by side with neighbors peeking in, swipe or arrow buttons for next and previous, and tap to flip a card to its details. This is the only carousel in the app. Tonight, Reviews, and search results already open the detail screen.

**How it works**
- **Tapping a Shelf poster** opens the detail screen, the same one Tonight and Reviews use. The back button returns to the Shelf, with its search, review chips, filters, sort, and scroll position kept.
- **The poster zoom** into the detail screen can stay, so the move still feels connected. It just lands on details instead of a card.
- **No next or previous** on the detail screen. To see another movie, go back and tap it.
- **Nothing is lost.** Everything on the flip-card back (film info, last watched and watch count, tags, where a disc is, trailer, IMDb, Watched and Reviewed checks) is already on the detail screen.

**Code changes**
- `ShelfView`: the poster tap pushes `.titleDetail(id)` instead of `.titleDeck(ids:startID:)`.
- Remove `Route.titleDeck`, its case in `RootTabView`, `Views/Deck/TitleDeckView.swift`, `ViewModels/TitleDeckViewModel.swift`, and `Views/Components/FlipCard.swift` (only the deck uses it). Move `cardZoomTransition` onto the detail screen route.
- `TitleDetailViewModel.detailRows(for:)` is shared with the flip-card back. It stays, used only by the detail screen.
- Update README (feature list and the Components folder note) and remove "the flip-card viewer follows it" from the shelf sorting notes.
- **Tests:** `DeckTests.swift` and the UI test `testFlipCardAndStepThroughDeck` get removed. A UI test that a poster tap opens the detail screen replaces them, once tests resume.

**Rubric.** Flip cards were a class rubric item (Project 1 Option B), but grading doesn't need them anymore (open question 12), so this is clear to build.

**Effort: S**

---

### 16. Small fixes: Rewatch and loan return dates

**Rewatch on Tonight.** The "Reviewed it?" group becomes "Seen it?" with **Not reviewed yet**, **Anything**, and **Rewatch**, where Rewatch means at least one logged watch. The automatic adjustments with "Your rating" are rechecked, since a rewatch no longer implies a rating.

**Loan return dates.** Loaning a disc (Move › Loaned out) gets an optional **Due back** date. On that day a notification says "Ask Sam for Inception back". It's cancelled when you mark the disc returned. The detail screen shows "Loaned to Sam since Oct 3 · due Nov 1". Notification permission is asked the first time a due date is set, not at launch.

**Data changes.** A `loanDueOn` date on the title, which means data version 4 (a lightweight upgrade).

**Effort: S**

---

### A note on the catalog

Several features work much better with real movie data from the TMDB API instead of the bundled 200-movie file:
- Exact trailers.
- Where to buy or stream.
- Official film ratings.
- Posters, which could replace the letter tiles if wanted.
- Any movie, not just 200.

**What the upgrade involves:**
- A free TMDB API key.
- The required credit in About.
- Saving results on the device, so the app works offline.

Keeping a small bundled catalog as an offline fallback is a good idea.

**Effort: M**

---

## Open questions

1. ~~**Last-watched sort.**~~ Decided: never-watched titles first, then the longest since watching.
2. ~~**"Rewatch" on Tonight.**~~ Decided: "watched before" (at least one logged watch). "Not reviewed yet" stays as its own option. Milestone 7.
3. ~~**Loaned out.**~~ Decided: keep who and since when, and add an optional return date when loaning, with a notification that day. Milestone 7.
4. ~~**Search style.**~~ Decided: native iOS search with the system navigation bar on Shelf.
5. ~~**Family ages.**~~ Decided: suggest film ratings from the youngest viewer's age on Tonight, with an off switch in Settings › Family.
6. ~~**Social server.**~~ Decided: CloudKit, with Sign in with Apple only.
7. ~~**Account default.**~~ Decided: Friends only.
8. ~~**Beta catalog.**~~ Decided: switch to the TMDB API in Milestone 0, with the bundled 200 movies as the offline fallback.
9. ~~**Developer account.**~~ Enrolled (December 2, 2026). Pick the team in Signing & Capabilities before trying Friends or uploading to TestFlight. (Bundle ID decided: keep `brownk1.MovieCollection`.)
10. ~~**Devices.**~~ Decided: iPhone only for the beta, then changed on November 18, 2026 to iPhone and iPad.
11. ~~**Buy-link region.**~~ Decided for now: the phone's country, falling back to the US. Store search links are US sites; other countries use TMDB's where-to-watch page.
12. ~~**Flip cards and the class rubric.**~~ Decided: grading doesn't need them anymore, so Milestone 6 can remove the carousel.
13. **Feedback and report email.** You're setting up a dedicated address. Send it over to fill in `AppInfo.feedbackEmail`, which turns on "Send feedback" and gives Social's reports somewhere to go.

---

## Ideas parking lot

More ideas to add here later:

-
