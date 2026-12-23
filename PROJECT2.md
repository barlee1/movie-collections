# Project 2 Roadmap

This roadmap maps Movie Library to the **Project 2 rubric** (35 points). Most of the rubric is already met. The milestones below cover what's missing or only partly met, plus two course requirements outside the rubric table: a **hosted backend for persistent data** and a **README for graders** (P9 and P10). The rubric says "Recipe model" in item 2, but every other item says movies, so this plan reads it as the movie model.

## Where the app stands

**Status (Dec 9, 2026):** P1 to P7, P9, and P10 are built. All 230 tests pass (unit and UI). What's left is in the checklist at the bottom: a few things only Kylee can do.

| # | Rubric item | Points | Status | How it's met (where to look) |
| --- | --- | --- | --- | --- |
| — | Compiles, with no warnings | 2 | ✅ Done | Clean build has no code warnings. One project-setting warning is left (see checklist). |
| 1 | Displays stored movies | 2 | ✅ Done | Shelf tab: poster grid of every saved title. |
| 2 | Model has meta-info, genre, tags, actors, optional notes, watch status | 4 | ✅ Done | `OwnedTitle` (`Models/OwnedTitle.swift`): title, year, runtime, director, film rating, overview, `genres`, `cast`, `tags`, `notes` (new in V7), and watch history (`watches`, `isWatched`). |
| 3 | Browse by title | 2 | ✅ Done | Shelf › Browse button › **Title**: A to Z sections with a letter index (`Views/Browse/BrowseView.swift`). |
| 4 | Browse by genre | 2 | ✅ Done | Browse › **Genre**: each genre with a count; tap for its movies. |
| 5 | Browse by actor | 2 | ✅ Done | Browse › **Actor**: every actor A to Z; tap for their movies. |
| 6 | Search by keyword or tag | 2 | ✅ Done | Shelf search covers title, director, cast, genre, year, tags, notes, and overview keywords, with tag and cast tokens. |
| 7 | Create, delete, and update tags | 2 | ✅ Done | Settings › Tags (add) and each tag's screen › Edit (rename, recolor, merge, delete). Also from a movie's tag chips. |
| 8 | Change a movie's tags, and a tag's movies | 2 | ✅ Done | Movie › tag chips or Edit; **and** Browse › Tag (or Settings › Tags) › a tag › "Add or remove titles", or swipe to remove. |
| 9 | Add a movie to watched, and remove it | 2 | ✅ Done | The watched check on the detail screen (tap again to un-add; it then asks when, or "Don't know"), "Just mark watched" for movies you don't own, the Watched filter, and the automatic **Watched** list at the top of Lists (`SmartListView`), which fills and empties itself. |
| 10 | Create a new movie | 2 | ✅ Done | Add tab: type it in (with notes), scan barcodes, or import. |
| 11 | Edit all aspects of a movie | 2 | ✅ Done | Edit: title, type, year, runtime, director, cast, genres, overview, notes, film rating, format, service, location, loan, tags, custom fields, review. Poster from the poster's menu. |
| 12 | Uses SwiftData | 2 | ✅ Done | Versioned schemas V1 to V7 with a migration plan, synced through CloudKit. |
| 13 | iPad split view that adapts to sizes | 2 | ✅ Done | `NavigationSplitView` (`Navigation/RootTabView.swift`): sidebar, shelf, and the picked title side by side; two columns on other tabs. Narrow windows switch to the phone layout. |
| 14 | Adapts to the iPhone format and sizes | 1 | ✅ Done | Phone layout with bottom bar, Dynamic Type, landscape, and small to large iPhones. |
| 15 | Good-looking app icon | 1 | ✅ Done | Clapperboard on a film strip (`Assets.xcassets/AppIcon`). |
| 16 | External sources documented | 1 | ✅ Done | README › Credits and Settings › About › Acknowledgments (TMDB, JustWatch, UPCitemdb, fonts, Apple docs, AI help). Icon and design credits still need names. |
| — | Hosted backend for persistent data | — | ✅ Done | The shelf syncs to each person's private CloudKit database (`CollectionStore.makeAppContainer`), with Settings › Data › iCloud sync status. |
| — | README with deploy URL, how to run, and secrets | — | ✅ Done | `README.md`: Deploy URLs, Run it locally, and a placeholder-only secrets table. |
| — | Consistent coding style | 1 | ✅ Done | Same naming, `// MARK:` sections, and file headers in every new file. |
| — | Beautiful UI | 1 | ✅ Done | One theme, WCAG-checked colors, light and dark mode; new screens checked in previews. |

**Before Project 2 work:** about 24 of 35. **After this roadmap:** 35, plus extra credit, with the hosted backend and README requirements met.

## Milestones

Build in this order: **P1, P2 with P9, P3, P4, P5, P6, P7, P10, P8**. P2 and P9 share the only data change (data version 7), so they're done together and early; P8 is the final polish and hand-in.

### P1. No warnings (rubric: compiles without warnings)

- Fix `MovieCollectionApp.swift:61`: `AppleSignInRevoker.init(endpoint:)` is main-actor isolated but is passed as a function reference. Use a closure (`{ AppleSignInRevoker(endpoint: $0) }`) or mark the init `nonisolated`.
- Product › Clean Build Folder, then build for an iPhone simulator, an iPad simulator, and Any iOS Device. Fix every warning, including test targets.
- **Done when** the Issue Navigator shows 0 warnings after a clean build.

### P2. Movie notes (rubric 2, 6)

- **Data version 7:** add `OwnedTitle.notes: String = ""`. Freeze V6 in `Models/SchemaV6.swift`, add `SchemaV7`, and a lightweight V6→V7 stage. TestFlight testers on V6 upgrade automatically. **The iCloud-ready model changes from P9 go into this same version**, so the schema changes only once.
- **Detail screen:** a "Notes" card under Location ("Add a note" when empty, tap to edit), separate from the review.
- **Add form:** an optional Notes field.
- **Search:** include `notes` and `overview` in the Shelf's search.
- **Spreadsheet:** a `Notes` column on import and export.
- **Tests:** migration from V6, notes save and search, and the CSV round trip.

### P3. Browse by title, genre, and actor (rubric 3, 4, 5)

A **Browse** screen, opened from a "Browse" button at the top of the Shelf (and as a sidebar section on iPad in P6), with three tabs (a segmented picker):

- **Title:** every movie A–Z in sections (#, A, B, …) with a letter index down the side.
- **Genre:** each genre with a count and a small poster strip; tap one for its movies.
- **Actor:** every actor in your movies, A–Z with a count and search; tap one for their movies. A "Cast" row on the detail screen links each actor's name here too.

Implementation:

- **`BrowseViewModel`:** groups `appModel.titles` by first letter, genre, and actor, with counts, sorted, and cached until `shelfRevision` changes.
- **New routes:** `Route.browse`, `Route.genre(String)`, and `Route.actor(String)`, reusing the Shelf's poster grid for the movie lists.
- **Tests:** grouping (articles like "The" skipped for letters, empty cast and genres) and a UI test that opens Browse › Actor › a name › a movie.

### P4. A tag's movies (rubric 7, 8)

- **Tag detail screen:** tapping a tag (in Settings › Tags, on a movie, or in Browse) opens a screen with its movies.
  - "Add movies" opens a searchable multi-select of the shelf.
  - Swipe or Edit removes the tag from a movie.
  - Rename, recolor, and delete move here (the sheet's actions).
- **Easier to find:** add a "Tags" section to Browse (P3), so tags are one tap from the Shelf, not only in Settings.
- **AppViewModel:** add `setTitles(_:for tag:)` (adds or removes the tag on many titles in one save).
- **Tests:** adding and removing movies from a tag updates both sides, and a UI test creates a tag, adds two movies from the tag screen, then removes one.

### P5. Edit everything (rubric 11)

Add a "Movie info" section to the top of `EditTitleView`, all editable:

- Title, kind (movie or TV), year, runtime, film rating (already there), and director.
- Genres: chips with add and remove, suggesting genres already on the shelf.
- Cast: a reorderable list with add and remove.
- Overview: multi-line.
- Notes (from P2).
- Poster: change, take a photo, or remove (reuse the poster menu).
- Tags: the chip picker that's already on the detail screen.

Details:

- Validation is the same as the Add form: title required, year 1870 to next year, runtime > 0.
- Changing the title or year of a TMDB-linked movie keeps the link. Offer "Unlink from TMDB" for hand edits.
- **Tests:** every field saves, Cancel changes nothing, and validation blocks bad input. Update `EditTitleViewModelTests`.

### P6. iPad split view (rubric 13)

On iPad (regular width), replace the custom sidebar with a `NavigationSplitView`:

- **Sidebar:** Shelf, Browse (Title, Genre, Actor, Tags), Lists, Tonight, Friends, Profile.
- **Content:** the poster grid or list for what's picked.
- **Detail:** the selected movie's details, with "Pick a movie" when nothing is selected.

Implementation:

- **Size changes:** `columnVisibility` adapts by width. Narrow iPad windows (Split View, Slide Over, Stage Manager) collapse to the iPhone stack automatically, and iPhone keeps today's tab layout.
- **Navigation:** keep `AppRouter`, but on iPad drive the detail column from a `selectedTitleID` instead of pushing.
- **Checks:** iPad 13" and 11" previews in portrait and landscape, ½ and ⅓ Split View, and iPhone unchanged. Add a UI test on an iPad simulator that picking a movie shows it in the detail column while the grid stays visible.

### P7. Icon and credits (rubric 15, 16)

- **App icon:** keep the clapperboard. Optionally make it in Icon Composer with dark and tinted versions so it looks right with iOS's dark and tinted Home Screens.
- **Credits:** a **Credits** section in README and an "Acknowledgments" screen in Profile › About:
  - TMDB (data and posters, with the required notice) and JustWatch (where-to-buy, through TMDB).
  - UPCitemdb (barcode lookup).
  - The source of `moviedatasettest/movies_200.csv` (from TMDB; say how it was exported).
  - Caprasimo and Figtree fonts (SIL OFL), with license files bundled.
  - App icon artwork: who made it, or where it's from and its license. *(Kylee to fill in.)*
  - The design files (the "Organic" design zip): who made them. *(Kylee to fill in.)*
  - Apple documentation and sample code that were adapted, linked where used, with a short `// Adapted from:` comment in those files.
  - AI assistance: note that Claude Code was used, and for what, as the course allows.

### P9. Hosted backend: iCloud sync (course requirement)

**Decided:** the shelf syncs to each person's **private iCloud database** with SwiftData and CloudKit. Apple hosts it, so there's no server to run and no keys, and it uses the same container as Friends (`iCloud.brownk1.MovieCollection`). Everything persists across reinstalls and shows up on the same person's iPhone and iPad.

**What syncs:** titles, reviews, watches, tags, family members, locations, lists, custom fields, and your own poster photos (`customPoster` becomes a CloudKit asset).
**What stays as it is:** Friends keeps its own public database and shared zone. Settings stay in `UserDefaults`.

**1. Make the models iCloud-ready (part of data version 7, with P2).** CloudKit requires:

- Every attribute has a default value or is optional. About 39 properties need one, for example `var id: UUID = UUID()`, `var name: String = ""`, and `var dateAdded: Date = Date.now`. Enums get a default case.
- Every relationship is optional, including to-many: `var tags: [Tag]? = []`. Add non-optional helpers such as `var tagList: [Tag] { tags ?? [] }` so the rest of the code barely changes.
- No `@Attribute(.unique)` and no `.deny` delete rules (none are used today; keep it that way).

V6→V7 stays a lightweight migration, covered by the migration test.

**2. Turn it on.**

- In `CollectionStore.makeContainer`, use `cloudKitDatabase: .private("iCloud.brownk1.MovieCollection")` for the app's real store. Previews, unit tests, and UI tests (`-UITesting`) keep `.none`.
- **Fallback:** if iCloud isn't available (no iCloud account, or a grader's build signed with another team), open the same store with `.none`, so the app always launches with local data.
- Add the **Background Modes › Remote notifications** capability so changes arrive without reopening the app. iCloud and CloudKit are already on.

**3. Handle two devices.**

- Each device makes its own starter lists, so after sync there could be two "Want to watch" lists. On launch, merge duplicates: lists and tags by name, custom fields by name, and locations by name. Move entries and values to the oldest copy, then delete the newer one.
- Sample-shelf loading and "Delete all data" act on the synced data. Make the warning say it removes data from every device.

**4. Show it.**

- **Settings › Data › iCloud sync:** status ("On, synced just now", "Off: sign in to iCloud in Settings", or "Not available in this build") using `CKContainer.accountStatus()`.
- Update the privacy policy: your shelf is stored in your own iCloud account, which only you can see. The developer can't read it.

**5. Test it.**

- Unit tests: models have defaults (insert a bare model of each type), the duplicate-merge rules, and that the fallback opens a local store.
- By hand: run on iPhone and the iPad simulator with the same Apple Account, add a movie on one, and see it on the other. Delete the app, reinstall it, and check that the shelf comes back.
- CloudKit Console: open the private database's `com.apple.coredata.cloudkit.zone` and see the `CD_OwnedTitle` records. **Deploy the schema to Production** before the next TestFlight build, or testers' data won't sync.

### P10. README for graders (course requirement)

Rewrite `README.md` so a grader can run the app without asking anything. It should have these sections:

**1. What it is:** two or three sentences and a screenshot.

**2. Deploy URL:**

- **TestFlight public link:** turn on a public link for an external group in App Store Connect (needs one Beta App Review). Graders can install the app on any iPhone or iPad running iOS 27.
- **Support and privacy pages:** `https://barlee1.github.io/movie-collections/` and `https://barlee1.github.io/movie-collections/docs/privacy.html`.
- **Backend:** CloudKit container `iCloud.brownk1.MovieCollection` (Apple-hosted; private iCloud database for the shelf, public database and shared zones for Friends). Optionally the Supabase revoke function URL, once deployed.

**3. Run it locally:**

1. Requirements: a Mac with Xcode 27, and the iOS 27 simulator.
2. Clone the repo, then open `MovieCollection.xcodeproj`.
3. Pick an iPhone or iPad simulator and the **MovieCollection** scheme, then Run (⌘R).
4. Tests: ⌘U (the `MovieCollection` test plan).
5. On a real device, or for iCloud features: change the Team in Signing & Capabilities, change the bundle ID and iCloud container to your own, and update `AppInfo` to match. Without that, the app still runs with local data only (the P9 fallback).
6. To see data quickly, use Profile › Sign in, then Settings › Data › Load the sample movies.

**4. Secrets and environment variables (placeholders only).** None are required: without them the app uses the bundled 200-movie catalog, and Friends and iCloud sync turn off gracefully.

| Name | Where it goes | Needed for | Placeholder |
| --- | --- | --- | --- |
| `TMDBReadAccessToken` | `MovieCollection/Resources/Secrets.plist` (copy from `Secrets.example.plist`; git-ignored) | Live movie search and posters | `YOUR_TMDB_READ_ACCESS_TOKEN` |
| `TMDBAPIKey` (alternative) | Same file | Same, using the short key | `YOUR_TMDB_API_KEY` |
| `TMDB_READ_ACCESS_TOKEN` (optional) | Scheme › Run › Environment Variables, in a **personal, unshared** scheme | Same, without making the file | `YOUR_TMDB_READ_ACCESS_TOKEN` |
| `DEVELOPMENT_TEAM` | Signing & Capabilities | Running on a device, iCloud sync, and Friends | `YOUR_TEAM_ID` |
| `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID`, `APPLE_PRIVATE_KEY` | `supabase secrets set …` (server only, never in the app or git) | The Sign in with Apple revoke function | `YOUR_TEAM_ID`, `YOUR_KEY_ID`, `brownk1.MovieCollection`, the contents of `AuthKey_YOUR_KEY_ID.p8` |

**5. Project structure, credits (from P7), and privacy:** keep the existing sections.

**Code changes for this milestone:**

- `TMDBClient`: also read `TMDB_READ_ACCESS_TOKEN` from `ProcessInfo.processInfo.environment` when `Secrets.plist` has no token, so graders can use an environment variable.
- `Secrets.example.plist`: put the placeholders (`YOUR_TMDB_READ_ACCESS_TOKEN`) in the strings, and make the app treat a value starting with `YOUR_` as no key.
- `supabase/.env.example`: the four revoke-function secrets as placeholders. Check that `.gitignore` covers `.env`, `*.p8`, and `Secrets.plist`.

**Check before hand-in:** search the repo and its git history for real keys (`git log -p | grep -i "eyJ\|BEGIN PRIVATE KEY"`). Follow the README on a fresh clone in a new folder to make sure it works as written.

### P8. Polish and hand-in (style, UI, rubric 14)

- **Style:** run Xcode's Editor › Structure › Format File (or `swift-format`) on the files changed for Project 2. Check 4-space indentation, `// MARK:` sections, and file headers. Trim comments that only repeat the code.
- **UI:** check the new screens (Browse, Tag, Edit, iPad split view) in light and dark mode, at the largest Dynamic Type size, and with VoiceOver labels.
- **iPhone sizes:** previews on iPhone 17e, 17, and 18 Pro Max.
- **Full test run:** unit and UI tests green.
- **Fill in the rubric:** scores, extra credit, and the learning reflection (draft below).
- **Ship it:** commit, push, and upload a TestFlight build (raise the build number).

## Extra credit to claim (0–3)

These go well past the rubric. List them in the "Other excellent extras" row:

- **Friends on CloudKit:** private sharing with `CKShare`, friend requests, a feed, block and report, and Sign in with Apple, with account deletion and token revocation.
- **Many ways to add movies:** barcode scanning (VisionKit and UPCitemdb) with an Add or Cancel pop-up for scanning case after case, live TMDB search, spreadsheet import and export, and Letterboxd import.
- **Data that lasts:** six versioned SwiftData schemas with tested migrations.
- **Accessibility:** WCAG AA contrast in light and dark mode, Dynamic Type, and VoiceOver labels.
- **Tests:** over 200 unit and UI tests (Swift Testing and XCUITest).
- **Other features:** family members with their own watch history and ratings, Tonight's mood picker, lists, custom fields, loans with reminders, and TestFlight distribution.

## Hand-in checklist

- [x] P1 to P7, P9, and P10 built; P8 tests pass (230 of 230).
- [ ] **Xcode, one click:** target MovieCollectionTests › Build Phases › Target Dependencies › **+** › MovieCollection. This clears the last build warning ("missing a dependency on 'MovieCollection'"); it changes the project file, so it's done in Xcode.
- [ ] Fill in `ICON_CREDIT` and `DESIGN_CREDIT` in README › Credits.
- [ ] iCloud sync checked on two devices, and the CloudKit schema deployed to Production.
- [ ] README followed on a fresh clone; no real keys in the repo or its history.
- [ ] TestFlight public link works and is in the README.
- [ ] 0 warnings after a clean build (only the dependency warning above is left).
- [x] All tests pass.
- [x] Credits and Acknowledgments screen (Settings › About).
- [ ] Rubric spreadsheet filled in, with the total ≤ 35.
- [ ] Reflection paragraph written.
- [ ] Pushed to GitHub, and the pull request merged.

## Reflection starter (edit in your own words)

> What worked well: building in milestones with a written roadmap and spec kept a big app manageable, and SwiftData's versioned schemas let me keep adding features without losing anyone's data. Testing on my own phone surfaced real problems (dark mode contrast, barcode vs. text scanning) that previews never showed.
>
> What didn't: some features grew bigger than planned (Friends on CloudKit needed private zones and sharing to be truly friends-only), and testing two-person features with one iPhone was hard. Next time I'd set up the iPad split view and browse screens earlier, since they shape navigation for everything else.
