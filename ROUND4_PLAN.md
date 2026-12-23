# Movie Library: Round 4 Plan (December 14, 2026)

Plans for a barcode-only scanner, quick fixes (no watched checkmark on shelf posters, readable Profile numbers in dark mode, a 4K format, no automatic age-based exclusion in Tonight), multiple copies of a title with duplicate catching, family member photos, TV shows with seasons, watch dates that can be unknown or partial, a Discover tab, a Friends tab for people using Friends, a fuller Letterboxd import, watching and reviewing titles that aren't on your shelf (with automatic Watched and Reviewed lists), your streaming services' full catalogs on the shelf, and an A/B test of a step-by-step Tonight.

Effort is a rough guess: **S** is a day or less, **M** is a few days, **L** is a week or more. Tests stay on: each milestone adds tests for what it builds and ends with a full test run.

---

## Summary and order

| # | Milestone | Effort | Data change? | Depends on |
|---|---|---|---|---|
| **R1** ✅ | Barcode-only scanner with an Add or Cancel pop-up (built Dec 14) | S–M | No | – |
| **R1.5** ✅ | (built Dec 14) Quick fixes: no watched checkmark on shelf posters; readable Profile numbers in dark mode; 4K format; remove age-based exclusion | S | No | – (ships with R1) |
| **R2** | TV shows from TMDB, with seasons | M–L | Yes (SchemaV9) | – |
| **R3** ✅ | (built Dec 14) Titles off the shelf, automatic Watched and Reviewed lists, and unknown or partial watch dates | M–L | Yes (SchemaV9) | R2 (shares V9) |
| **R3.5** | Multiple copies of a title (DVD + Digital, 2 × DVD), and catching duplicates | L | Yes (SchemaV9) | R2, R3 (shares V9) |
| **R3.6** ✅ | (built Dec 14) Photos for family members | S | Yes (SchemaV9) | – (shares V9) |
| **R4** | Discover tab (replaces the Add tab), and a Friends tab (replaces Lists) for people using Friends | M–L | No | R2, R3 |
| **R5** | Full Letterboxd import (watched, watchlist, lists, "owned" to shelf) | M | No | R3 |
| **R6** | Streaming catalogs on the shelf, from a Supabase nightly job | L | Separate local store (not synced) | R2, R3 |
| **R7** | A/B test: step-by-step Tonight vs. the current one (2 weeks) | M–L | No | R6 (test the final Tonight) |

**Why this order:** R1 is the top priority and needs no data change; R1.5 is small and ships in the same TestFlight build. R2, R3, R3.5, and R3.6 share the only synced-data change, **SchemaV9**, so they're built back to back and ship together. R4 and R5 need R3's off-shelf titles. R6 builds on both. R7 goes last so the A/B test compares the final Tonight, streaming titles included.

**One synced-data update.** R2, R3, R3.5, and R3.6 share a single `SchemaV9` migration from V8 (lightweight; no first-launch step, see R3.5). Don't send V9 to testers until all four are in. Follow the steps in `Models/SchemaVersions.swift`: freeze V8 into `SchemaV8.swift`, make the changes in V9, point the typealiases at V9, and add the stage to `RewindClubMigrationPlan`. Every new stored property needs a default value so iCloud sync keeps working. R6's streaming catalog lives in a **separate local store** that isn't part of the synced schema.

## Decisions (December 14, 2026)

| # | Question | Decision |
|---|---|---|
| 1 | Cover-text scanning | **Removed.** Barcode only (Project 1 is already graded). |
| 2 | Streaming catalogs | **On the shelf**, full catalogs, from a **Supabase** nightly job. Mixed in with a service badge and an All / Owned / Streaming filter. |
| 3 | Discover | **A tab that replaces Add.** Add becomes a "+" button on Shelf and Discover. Five tabs: Shelf, Discover, Tonight, Lists, Profile. |
| 4 | A/B data | **CloudKit public database.** |
| 5 | TV tracking | **Seasons, not episodes.** Track which seasons you own and which you've watched. |
| 6 | A/B length | **2 weeks**, then decide with the rules in R7. |
| 7 | Watched checkmark on shelf posters | **Removed.** It looks like a selection; the Watched filter covers it. |
| 8 | Watch dates | **Unknown by default.** After marking watched, you're asked for a date: Unknown, year, year and month, or full date. |
| 9 | Profile stat numbers in dark mode | **Fixed** to meet WCAG contrast, using a color from the palette that doesn't rely on hue. |
| 10 | Friends tab | People signed in to Friends get a **Friends** tab where **Lists** was. Everyone gets a **Your lists** button on Profile, under "Add to your Collection". |
| 11 | 4K | **Its own physical format**, next to DVD, Blu-ray, VHS, and Other. |
| 12 | Duplicates | **Caught and asked about.** A title can have **several copies**; each copy has its own format, service, location, loan, custom fields, edition name, and (for shows) seasons. One shelf card per title ("DVD + Digital", "2 × DVD"). Imports and scans ask, with smart defaults. |
| 13 | Family photos | **Yes**, a photo per family member. |
| 14 | Age-based exclusion in Tonight | **Removed.** Parents choose film ratings themselves. |

---

## R1. Barcode-only scanner with an Add or Cancel pop-up (top priority)

### What's wrong now
- The live camera (`LiveCoverScanner` in `Views/Add/ScanCoverView.swift`) reads **barcodes and text at the same time**, with `recognizesMultipleItems: true`. Text on the case competes with the barcode, and highlighting lights up everything.
- A found movie only shows as a small "Barcode: …" line and a match row lower down the scroll view, which is easy to miss.
- **Add** pushes the full add form (`router.push(.addTitle(prefillMovieID:))`), which leaves the scanner. Going back doesn't reset anything, so you can't move quickly from one case to the next.
- `lookedUpBarcodes` stops a barcode from being looked up twice, but nothing clears the old result, so the screen looks stuck.

### What it will do
1. **Barcodes only.** The live scanner uses `recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])]` and `recognizesMultipleItems: false`. "Choose a photo" stays, but only reads a barcode from the photo.
2. **Pause on a hit.** When a barcode is seen, the scanner stops (`stopScanning()`), the phone gives a success haptic (`.sensoryFeedback(.success, …)`), and a pop-up appears.
3. **The pop-up** (a `.sheet` with `.presentationDetents([.medium])`, so the camera still shows behind it):
   - While looking up: "Looking up 0123456789…" with a spinner.
   - Found: poster, title, year, director or creator, and the format guessed from the product name ("Blu-ray", "4K", "DVD"), which you can change with a small picker. For TV box sets, the seasons guessed from the product name ("Season 3", "Seasons 1–5", "Complete Series"), also changeable (see R2). If the barcode matched more than one title, a short "Not this one?" list lets you pick another.
   - Already on your shelf: **"You already have this on DVD. Add another copy?"** with **Add another copy** and **Cancel** (see R3.5). Until R3.5 lands, it says so and offers **Scan next** only. For a show, a season you don't have yet offers **Add Season 4** to the matching copy.
   - Not found: "We couldn't find that barcode", with **Type it in** and **Scan next**.
   - Buttons: **Add** (primary) and **Cancel**.
4. **Add saves straight away** without leaving the scanner. It makes an `OwnedTitle` from the TMDB details, with the guessed format, through the same code path the add form uses (`AppViewModel.add(_:)`). A small "Added Inception · 3 this session" banner confirms it, with **Undo**.
5. **Reset after either button.** The pop-up closes, the result is cleared, that barcode is forgotten after a 2-second cool-down (so the case still in frame doesn't fire again straight away), and the scanner restarts.
6. A **"Fill in more details"** link in the pop-up still opens the full form for anyone who wants it.

### Code changes
- `ViewModels/CoverScanViewModel.swift`: rename it to `BarcodeScanViewModel`. Replace `matches` and `barcodeStatus` with one `ScanState` enum: `.scanning`, `.lookingUp(code)`, `.found(code, candidates: [Movie], selected: Movie, format: PhysicalMedia, seasons: Set<Int>)`, `.alreadyOnShelf(Movie)`, `.notFound(code)`. Add `confirmAdd()`, `cancel()`, and `resume()`.
- **Delete the cover-text path:** `updateLiveText`, `onlineMatches`, `CoverTextReader.lines`, `CoverMatcher` (if nothing else uses it), `SampleCoverArt`, the "Text we read" section, and their tests. Keep `CoverTextReader.barcode(in:)` for photos (rename it `BarcodeImageReader`).
- `Services/BarcodeLookup.swift`: add `BarcodeTitle.format(fromProductName:)` and `BarcodeTitle.seasons(fromProductName:)`.
- `Views/Add/ScanCoverView.swift`: rename it `ScanBarcodeView`. The scanner gets an `isPaused` binding and calls `stopScanning()` or `startScanning()` in `updateUIViewController`. New `ScanResultSheet` view. Remove the results list.
- The screen is titled "Scan barcodes". For UI tests, the "Try a sample" button feeds a fake barcode instead of a rendered cover.
- Update `README.md`, `PROJECT2.md`, and Settings › Acknowledgments where they mention cover scanning or Vision text recognition.

### Tests
- `ScanState` changes: found, then Add, then back to scanning; found, then Cancel, then back to scanning; the same code inside the cool-down is ignored; a different code is accepted at once.
- Guessing format and seasons from product names.
- UI test with a fake barcode lookup: pop-up appears, Add saves, scanner resumes.

### Thing to check
UPCitemdb's free plan allows about 100 lookups a day. Scanning a whole collection could hit that. The pop-up should say so clearly when it happens.

---

## R1.5. Quick fixes (ship with R1)

### No watched checkmark on shelf posters
The checkmark on watched posters reads like a selection state, and on a full shelf it's visual noise. Anyone who wants to see what they've watched can use the shelf's Watched / Not watched filter.

- `Views/Components/PosterArt.swift`: remove the checkmark badge from `ShelfPosterCard` (the `if isWatched` block around line 172).
- Keep "Watched" in the card's **VoiceOver label** (line 203), since it's not visible clutter there and VoiceOver users can't scan the grid the same way. Rename the parameter so its purpose is clear (`isWatchedForAccessibility`), or drop it if you'd rather VoiceOver match the screen.
- Update the preview and any UI test that looks for the checkmark.

### Readable Profile numbers in dark mode
On the Profile, the Movies and TV Shows counts use `Theme.Colors.secondary` (dark green `#134B40`) on `tintSecondary`, which in dark mode is the same green darkened. Measured contrast:

| Combination (dark mode) | Contrast | WCAG |
|---|---|---|
| Now: `secondary` on `tintSecondary` | **1.29:1** | Fails (large text needs 3:1) |
| `accent` yellow `#F8CB00` on `tintSecondary` | **8.29:1** | Passes AAA |
| `text` (light pink) on `tintSecondary` | 11.77:1 | Passes AAA |
| `secondary` on `tintSecondary`, light mode (unchanged) | 7.84:1 | Passes AAA |

**Fix:** a new token `Theme.Colors.statNumber = adaptive(secondary, accent)`, so light mode stays the same and dark mode uses the palette's yellow. Yellow on dark green differs strongly in **lightness**, not just hue, so it stays readable with red-green or blue-yellow color blindness and in grayscale.

- `Theme/Theme.swift`: add `statNumber`.
- `Views/Profile/ProfileView.swift`: `statCard` uses it.
- **Check the other five places** that put content on `tintSecondary` (`Surfaces.swift`, `Tags.swift`, `ReviewNoteSheet.swift`, `OwnItInsteadCard.swift`, `TonightView.swift`) for the same green-on-green problem, and fix any that use `secondary` or `action` text on it in dark mode.
- Run the `accessibility-sufficient-contrast-specialist` audit on Profile in both modes, and add the ratios to the contrast test if one exists (or add one that computes them from the theme).

### 4K as its own format
Today `PhysicalMedia` has DVD, Blu-ray, VHS, and Other, and anything typed as "4K" is quietly saved as Blu-ray.

- `Models/MediaFormat.swift`: add `case uhd4K = "4K"` (after Blu-ray), with the `opticaldisc` symbol plus a "4K" text badge on the shelf card. `PhysicalMedia.parse` maps "4k", "4k uhd", "uhd", "ultra hd", and "blu ray 4k" to 4K instead of Blu-ray.
- The physical type is saved as its name (`physicalMediaName`), so **no data change** is needed. Existing titles stay Blu-ray; people can switch them in Edit.
- Everywhere the physical type shows or is picked (add form, Edit, shelf filter sheet, Tonight's format filter, the scanner pop-up's format guess, imports, export) picks up the new case automatically through `allCases`; check each one.
- Tests: parsing, the picker list, and an import of "4K UHD" rows.

### Remove the age-based exclusion in Tonight
The automatic rule ("G and PG for Sam (8)") decides for parents, and when a kid can watch PG-13 is a family call. Parents already have Tonight's film rating chips to choose ratings themselves.

- `ViewModels/TonightViewModel.swift`: remove `usesAgeSuggestion`, `youngestViewer`, `ageSuggestion`, `ageSuggestionLabel`, the age check in `fitsViewers`, and the `didSet`s on `viewerIDs` and `includesYou` that reset it.
- `Views/Tonight/TonightView.swift`: remove the suggestion chip (around line 203).
- `ViewModels/AppViewModel.swift`: remove `suggestsRatingsFromAges` and its `UserDefaults` key (also delete the stored key once on launch).
- `Views/Profile/ManageFamilyView.swift`: remove the "Suggest film ratings from ages" toggle (line 89).
- Remove `FamilyAgeGuide` if nothing else uses it.
- **Ages stay** as an optional detail on each family member ("Sam, 8"); they just no longer filter anything. Update the help text on the family screen so it doesn't promise filtering.
- Tests: update `CollectionDepthTests` (lines 218–222) to check Tonight no longer filters by age.

---

## R2. TV shows, with seasons ✅

**As built (Dec 15):** Search everywhere (Add, lists, the scanner) uses `/search/multi`, so movies and shows come back together, with "TV" on shows. Show details come from `/tv/{id}` with credits, US ratings, and the IMDb ID. `RemoteMovieCatalog` kept `searchMovies` and `movieDetails` and gained `searchAll`, `tvDetails`, and `details(for: CatalogKey)` (with default versions, so test fakes didn't change). Titles, list entries, the session cache, routes, and the poster backfill all match on `CatalogKey` (kind plus ID).
Seasons: the detail screen's season grid logs a season with a tap (date unknown); press and hold to add a date, log a rewatch, or remove it. A watch with no season (the Watched check, older watches) counts as the whole show. `isWatched` still means "any watch", so a show you've started is in the automatic Watched list; a new `isFullyWatched` drives the Shelf's Watched filter and Tonight's Not-watched filter, so part-watched shows count as still to watch. Shelf cards add "Seasons 1–5" and "Up to S4". Owned seasons are picked in the add form, Edit, and the scanner pop-up (streaming leaves them empty). Box set names like "Season 3", "Seasons 1-5", "Seasons 1 & 2", "The Complete Second Season", and "The Complete Series" fill the seasons and put shows first. The CSV gained "Owned Seasons" and "Seasons Watched" ("1-3, 5").
Not done yet: Tonight's "Pick up where you left off" wording (cards already say "Up to S4"), the "New: Season 16" tag, and TV where-to-buy (`purchaseOptions` stays movies only). Owned seasons sit on the title's first copy; extra copies get theirs with R3.5.

### TMDB already has TV
The app only calls TMDB's movie endpoints. The TV endpoints are on the same key:

| Need | Movie endpoint (used now) | TV endpoint (to add) |
|---|---|---|
| Search | `/search/movie` | `/search/tv`, or `/search/multi` for both at once |
| Details | `/movie/{id}?append_to_response=credits,release_dates` | `/tv/{id}?append_to_response=aggregate_credits,content_ratings` (includes the `seasons` array) |
| Where to watch | `/movie/{id}/watch/providers` | `/tv/{id}/watch/providers` |
| Browse | `/discover/movie`, `/trending/movie/week` | `/discover/tv`, `/trending/tv/week` |

The app already has `TitleKind.tvShow` on `OwnedTitle`, and the profile already counts TV shows.

### The important catch: IDs
TMDB movie IDs and TV IDs are **separate number ranges**. Movie 1399 and TV show 1399 are different titles. Everywhere the app matches on `catalogID` alone (`isOnShelf(catalogID:)`, `CollectionStore.contains(catalogID:)`, list entries, poster backfill) must match on **kind plus ID**, through a new `CatalogKey` type.

### Seasons (no episodes)
Watching one season and watching all fifteen seasons of Supernatural are very different, and physical TV is usually owned by the season. So a show tracks seasons:

- **Owned seasons.** A show on the shelf records which seasons you own: "Seasons 1–5 · DVD". **Complete series** is a single tap that selects every season. Owning nothing physical (streaming only) leaves this empty.
- **Watched seasons.** Each watch of a show can name a season. The detail screen shows a **season grid**: one chip per season, filled once you've watched it, with a count for rewatches. Tapping a chip logs that season as watched today; long-press picks a date or removes it.
- **Progress.** "Watched 3 of 15 seasons" with the existing `WatchProgressBar`, on the detail screen and on the shelf card for shows.
- **"Watched" for a show** means every season has been watched. Shows in progress get a **Watching** state, used by the shelf's Watched filter and by Tonight ("Pick up where you left off: Season 4").
- **Specials** (TMDB season 0) are hidden unless the show has nothing else.
- **New seasons.** The season count is refreshed from TMDB when the detail screen opens. A new season turns a "Watched" show back into "Watching", with a "New: Season 16" tag.
- **Reviews** stay one per show. Rating a single season is out of scope.

### Code changes
- `Models/Movie.swift`: add `kind: TitleKind` (default `.movie`) and `seasons: [SeasonInfo]` (number, name, air year, episode count, poster path). For a show, `director` holds the creators and `year` the first air year. Add `CatalogKey`.
- `Services/TMDBClient.swift`: add `searchTV`, `tvDetails`, and `searchAll` (using `/search/multi` and dropping "person" results). Parse `name`, `first_air_date`, `episode_run_time`, `created_by`, `seasons`, and US `content_ratings` (TV-Y, TV-PG, TV-14, TV-MA). Add those ratings to `FilmRating` if they're missing.
- `CatalogProviding`: `searchMovies` becomes `search(_:year:kinds:)`; `movieDetails(id:)` becomes `details(for: CatalogKey)`. `purchaseOptions` and the poster backfill (`AppViewModel+Lists.swift:122`, which skips TV today) take a `CatalogKey`.
- **SchemaV9:**
  - `OwnedTitle.seasonCount: Int?` (from TMDB, refreshed). Owned seasons live on each **copy** (`ownedSeasons` on the title for its first copy and on each `TitleCopy`, see R3.5).
  - `WatchEvent.season: Int?` (nil for movies, and for old show watches, which count as "the show, no season given").
  - `ListEntry.kind: TitleKind = .movie`, so off-shelf list entries know which ID they hold.
- New `Views/Detail/SeasonGrid.swift`. The add form, Edit, and the scanner pop-up get an "Owned seasons" picker for shows.
- Search results everywhere (Add, lists, Discover) show a small "TV" tag on shows.
- Barcodes: product names like "Breaking Bad: Season 1" are cleaned to "Breaking Bad" and searched as TV first.
- The CSV export gets "Owned Seasons" and "Seasons Watched" columns; the spreadsheet import reads them.

### Tests
- Parse TV search and details fixtures, including seasons and specials.
- A movie and a show with the same ID are not treated as the same title.
- Season progress: watched, watching, not watched; a new season changes Watched to Watching; rewatch counts.
- Product names to seasons: "Season 3", "Seasons 1-5", "The Complete Series".
- V8 to V9 migration keeps every list entry (kind `.movie`) and every watch (season nil).

---

## R3. Titles off the shelf, and automatic Watched and Reviewed lists

### What it will do
- You can mark **any** movie or show as watched, rate it, and review it, even if you don't own it or stream it.
- The Lists tab gets two **automatic lists** at the top, **Watched** and **Reviewed**. They fill themselves from your watches and reviews, on the shelf or not, and can't be edited by hand. Removing something means unchecking Watched or deleting the review.
- "Want to watch" stays a normal list.

**As built (Dec 14):** `AppViewModel.titles` stays "on the shelf" (so the Shelf, Tonight, Browse, export, and stats needed no changes) and `everyTitle` adds the history-only titles. Until Discover (R4) exists, the way to mark an unowned movie watched is **Just mark watched** on the add form. Adding a movie that's already in your history merges into one title (`CollectionStore.absorbOffShelfHistory`). Friends sees reviews and watches of history-only titles, but no "added to shelf" post. A "yes" in a spreadsheet's Watched column now means an unknown date (it used to mean today).

### How it will work
Reuse `OwnedTitle` for off-shelf titles instead of adding a new model. Add one flag:

- **SchemaV9:** `OwnedTitle.isOnShelf: Bool = true`. Existing titles migrate as on the shelf.
- An off-shelf title is an `OwnedTitle` with `isOnShelf == false` and no format, service, or location. It keeps all the existing watch, review, season, tag, list, and family-rating code.
- **Add to shelf** on an off-shelf title flips the flag and asks for a format. Its watches and review stay.
- **Remove from shelf** on a title with watches or a review asks "Keep it in your history?" and flips the flag back instead of deleting.

A separate model would duplicate watches, reviews, tags, and list links, and every screen would need to handle two types.

### Code changes
- Shelf, Tonight, Browse, the shelf count, the export, and the profile stats filter to `isOnShelf == true`. This matters most in `ShelfViewModel`, `TonightViewModel.matches`, `BrowseViewModel`, `CollectionExporter`, and the `titles` array in `AppViewModel`. Add an `AppViewModel.shelfTitles` and use it in those places so nothing is missed.
- `AppViewModel`: `logWatch(_ movie: Movie, season:)`, `review(_ movie: Movie, …)`, and `addToShelf(_ title: OwnedTitle, format:)`. These find or create the off-shelf title by `CatalogKey`.
- Automatic lists: computed in the view model (`smartWatched`, `smartReviewed`). They're shown at the top of `ListsView` with a "sparkles" mark and opened in a read-only version of `ListDetailView`. Not stored, so nothing to sync or migrate.
- **Moving the old "Watched" list:** on first launch after V9, each entry in the stored "Watched" starter list becomes a watch with an **unknown date** (see below), as an off-shelf title for entries not on the shelf. Then the stored list is deleted. Remove "Watched" from `MovieList.starters`.
- The detail screen works for off-shelf titles: it hides format, location, loan, and custom fields, and shows **Add to shelf** instead.

### Watch dates: unknown, year, month, or full date
Marking something watched no longer stamps today's date. People often mark films they saw years ago, and a made-up date pollutes "last watched", sorting, and the social feed.

**How it works**
1. Tapping **Watched** (detail screen, Discover, a season chip, or Tonight's "We watched it") saves the watch **right away with an unknown date**, so one tap is still enough.
2. A small sheet then asks **"When did you watch it?"** with four choices:
   - **Don't know** (the default; closing the sheet keeps this)
   - **Year** (a year wheel)
   - **Month and year** (month and year wheels)
   - **Exact date** (the date picker), with a **Today** shortcut button
3. The date can be changed later from the watch history on the detail screen, with the same sheet.

**How dates show:** "Date unknown", "2019", "Mar 2019", or "Mar 4, 2019" (the app's date style). Watches with no date show as "Watched" with no date.

**Sorting and "last watched":** a year counts as Jan 1 and a month as its 1st, for ordering only. Unknown-date watches sort as the oldest. "Last watched" ignores unknown dates when any dated watch exists; if all are unknown, it reads "Watched, date unknown". The shelf's "Recently watched" sort puts unknown-date titles after dated ones. Tonight's "Rewatch" and the watched/not-watched filters only care whether a watch exists, so they're unaffected.

**Code changes**
- **SchemaV9:** `WatchEvent.datePrecision: WatchDatePrecision = .day`, an enum `unknown`, `year`, `month`, `day` stored as a string. `date` stays non-optional (holds the first day of the year or month, or the moment it was logged for unknown) so the migration is lightweight and existing sorting code keeps working. Existing watches migrate as `.day`.
- `Models/WatchEvent.swift`: `displayDate`, `sortDate`, and `isDateKnown`.
- `OwnedTitle.lastWatched` and the shelf sort use `sortDate` and skip unknown dates as described.
- New `Views/Components/WatchDateSheet.swift` with the four choices; used by every place that logs a watch, and by editing a watch.
- `CollectionStore+Organizing.swift` (`WatchEvent(date:note:)` at line 98): logging takes a precision, defaulting to `.unknown`.
- CSV export writes the partial form ("2019", "2019-03"); the spreadsheet import reads those and blank as unknown.
- Social feed: a watch with an unknown date shows when it was **logged** ("Marked watched 2 days ago"), not a fake watch date.
- Loan reminders, family ratings, and the review date are unchanged.

### Tests
- Logging a watch of an off-shelf movie creates one title, with `isOnShelf == false`, and it shows in Watched but not on the Shelf or in Tonight.
- Add to shelf keeps the watches and review.
- Removing a reviewed title from the shelf keeps it in Reviewed.
- Moving the old Watched list, including entries that were already on the shelf; moved watches have unknown dates.
- Watch dates: a tap saves an unknown-date watch; each precision displays correctly; "last watched" skips unknown dates; sorting puts unknown last; V8 watches migrate as `.day`; export and import round-trip partial dates.

Update `PROJECT2.md` rubric item 9 ("add a movie to watched, and remove it") to point at the watched check and the automatic list.

---

## R3.5. Multiple copies, and catching duplicates ✅

**As built (Dec 15):** The detail screen's old "Location" line is now a **Copies** box ("Your copy", or "Copies (3)"). Each copy's row shows its format, edition, seasons, service, and place, and has its own menu: Edit, Loan out or Mark returned, Move, and Remove this copy. **Add a copy** and tapping a row open `CopyEditorSheet` (format, disc type or service, edition, seasons, place). Removing a title's first copy promotes the best extra copy into the title's fields (`CollectionStore.deleteCopy`). Removing the only copy asks Keep in My History / Delete Everything. Edit still edits the first copy; with several copies, that section is labeled "First copy".
Duplicates: `DuplicateFinder` (kind + ID, or the same title and year for hand-typed titles of the same kind). The add form's "Add to shelf" shows the shared `duplicatePrompt` (Add another copy / Open the one I have / Cancel). The scanner pop-up says "You already have this on DVD" with Add another copy. The spreadsheet import checks different-format rows (they become copies) and unchecks same-format ones, and rows for the same title in one file become one title with several copies. The export writes one row per copy, with a new "Edition" column.
Across the app: shelf, Tonight, and Browse cards show the best copy's badge with "DVD + Digital". Format, service, and location filters match any copy. Location counts include extra copies. Loan reminders and Settings' loaned-out line are per copy. Friends get a shelf post for each new copy.
Not done yet: custom field values can be edited on the first copy only (extra copies keep theirs, and the export writes them); Discover's "Add to shelf" prompt comes with R4.

### What it will do
People often own a title more than once: two of the same DVD, or a DVD **and** a digital copy (common now, since many discs include a digital code). Instead of a second, separate shelf record, the title gets **another copy**.

**Catching duplicates.** Whenever you add a title you already have (the add form, the scanner, Discover's Add to shelf, an import), the app asks:

> **You already have Inception** · DVD · Living room
> Did you mean to add it again?
> **Add another copy** · **Open the one I have** · **Cancel**

"Add another copy" adds the new format, location, and so on as a copy of the existing title, never as a new record. A duplicate is the same TMDB title (kind + ID). For hand-typed titles with no TMDB match, it's the same normalized title and year (`TitleMatcher`), and the prompt says "Looks like you already have…".

### What belongs where (decided)
| On the **title** (shared by all copies) | On each **copy** |
|---|---|
| Title, year, cast, genres, overview, poster, film rating | Format (Physical / Digital / Streaming) and physical type (DVD, Blu-ray, 4K, VHS, Other) |
| Watches, your review and stars, family ratings | Service (for Digital and Streaming) |
| Tags, lists, notes | Location, and loan (who, when, due) |
| Season count (shows) | Custom field values (Steelbook, Region, Signed…) |
| | Optional **edition** name ("Director's Cut", "Criterion", "Steelbook") |
| | Owned **seasons**, for shows ("Seasons 1–3") |
| | Date added |

So you can loan out the DVD and still have the digital copy, or own Seasons 1–3 on DVD and 4–5 on Digital.

### How it looks
- **Shelf:** one card per title with a combined label: "DVD + Digital", "2 × DVD", "Blu-ray + 4K + Digital". The badge icon is the "best" copy (4K, then Blu-ray, DVD, VHS, Other, Digital, Streaming). Format filters, Tonight's format filter, and Browse match if **any** copy matches.
- **Detail screen:** a **Copies** box listing each copy (format, edition, location, loan status, seasons for shows), with **Add a copy**, tap to edit a copy, and swipe to delete. Deleting the last copy asks whether to keep the title in your history (R3) or delete it entirely.
- **Shows:** "Owns all 5 seasons (1–3 DVD, 4–5 Digital)", or "Owns Seasons 1–3 of 15".
- **Loan out** picks which copy when there's more than one. Loan reminders are per copy.
- **Locations** (Settings › Locations and Browse) list copies, so "Living room" shows the DVD of Inception but not its digital copy.
- **Edit** splits into the title's details and a section per copy.

### Imports and scans (decided)
- **Scanner pop-up:** "You already have this on DVD. Add another copy?" (R1).
- **Spreadsheet and Letterboxd imports:** an **Already on your shelf** section in the preview. A **different** format defaults to **Add as another copy**; the **same** format defaults to **Skip**. Either can be flipped per row.
- A spreadsheet with two rows for the same title (DVD and Digital) imports as one title with two copies.
- The export writes **one row per copy** (title details repeated, plus an "Edition" column), so export then import round-trips.

### Data (SchemaV9) — as built
- **A title's own fields are its first copy.** `OwnedTitle` keeps `format`, `physicalMediaName`, `service`, `storageLocation`, the loan fields, `edition` (new), and `ownedSeasons` (new), and its custom values. Nothing moves, so there's no first-launch step and no chance of two devices each creating a copy.
- New model **`TitleCopy`** for the **second and later** copies only: `id`, `format`, `physicalMediaName`, `service`, `edition`, `ownedSeasons`, `dateAdded`, `storageLocation`, loan fields, and its own custom values (`CustomFieldValue.copy`). `OwnedTitle.storedCopies` (cascade) with an `extraCopies` wrapper; `StorageLocation.storedCopies` (nullify).
- A shared **`CopyDetails`** protocol (adopted by both `OwnedTitle` and `TitleCopy`) gives every copy the same helpers: `formatName`, `locationLabel`, `isLoanedOut`, `qualityRank`. `OwnedTitle.allCopies` is `[self] + extraCopies`; `copySummary` gives "2 × DVD + Digital".
- Removing the first copy while extra copies remain moves the best extra copy's details into the title's fields and deletes that extra copy.
- **`isOnShelf`** (R3) is a stored flag, so the Shelf can filter with a fast fetch predicate (R6 needs that).

### Rules learned building V9 (also in `SchemaVersions.swift`)
- **No renames, ever, and no `originalName:`.** iCloud refuses to upgrade a synced store into models with rename markers. The old renames stay in SchemaV2–V7 and `LegacyMigrationPlan` (version 6 and older, which were never synced). The main plan starts at **`SchemaV7Synced`** (version 7 without markers). A store saved by the marked SchemaV7 still loses its renamed fields in the upgrade (the old pre-watch-log date, tag memberships, and watch viewers), so **`Version7Rescue`** reads those before the upgrade and puts them back afterward. Tested with iCloud on.
- **New enum fields are stored as raw text** with a typed wrapper (`datePrecisionName`, `ListEntry.kindName`); reading a missing enum on an upgraded row crashes.

### Code changes
- New `Models/TitleCopy.swift`; `Models/OwnedTitle.swift` gets `copies`, `copySummary` ("DVD + Digital"), `bestCopy`, and `ownedSeasonsSummary`. Existing computed properties (`formatName`, `locationLabel`, `isLoanedOut`, `isLoanOverdue`) become summaries over copies.
- `Services/CollectionStore.swift` (and `+Organizing`, `+Family` where loans and locations live): `addCopy`, `updateCopy`, and `deleteCopy` (which promotes an extra copy when the first is removed).
- New `Services/DuplicateFinder.swift`: finds an existing title by `CatalogKey`, or by normalized title and year.
- `AddTitleViewModel` (today it only shows "On your shelf" at line 134), the scanner, Discover, and imports call `DuplicateFinder` and show the prompt (a shared `DuplicatePrompt` view).
- `TitleDetailView`/`TitleDetailViewModel`: the Copies box. `EditTitleView`/`EditTitleViewModel`: per-copy sections. `WatchAndPlaceSheets`: loan and location pick a copy.
- `ShelfPosterCard`, `ShelfViewModel.meta`, filters, `TonightViewModel`, `BrowseViewModel`, `LoanReminders`, `ManageLocationsView`, `ManageCustomFieldsView`, `CollectionExporter`, and both importers.
- Social activity ("Kylee added Inception on DVD") posts for a new copy too.

### Tests
- Migration: a V8 title with a format, location, loan, and custom values opens as a V9 title with one copy (its own fields) and no extra copies. ✅ (`SchemaTests/migratesFromVersion8`)
- Duplicate finder: by TMDB ID and kind, by title and year for hand-typed titles, and no false match between a movie and a show with the same ID.
- Adding another copy keeps one title; loaning one copy leaves the other available; deleting the last copy offers to keep the title in history.
- Shelf label ("DVD + Digital", "2 × DVD"), any-copy filter matching, and the Tonight format filter.
- Import preview defaults (different format → add copy, same format → skip); two rows for one title → one title with two copies; export → import round trip.
- Seasons per copy: "Owns all 5 seasons (1–3 DVD, 4–5 Digital)".

### Thing to check
This is the biggest change to saved data so far. Test the migration on a copy of a real tester's data (export, then import into a fresh install on V8, then upgrade), and on two devices signed in to the same iCloud account, before sending V9 out.

---

## R3.6. Photos for family members

### What it will do
Each family member can have a photo instead of the colored initial. Add or change it from Settings › Family › a member: **Choose a photo**, **Take a photo**, or **Remove photo**. The photo shows everywhere their avatar does: the Tonight "who's watching" chips, family ratings on the detail screen, watch history, and the family list.

### Code changes
- **SchemaV9:** `FamilyMember.photo: Data?` with `@Attribute(.externalStorage)`, so it syncs through iCloud as a file rather than inside the record.
- Reuse the user's own profile photo flow (`UserProfile.photoData`, `EditProfileSheet`, `CameraPicker`, `PhotosPicker`): crop to a square and save a JPEG about 512 × 512 (roughly 50–100 KB).
- `Views/Components/FamilyAvatar.swift`: show the photo, clipped to a circle, falling back to the colored initial. Keep the member's color as a ring around the photo so people stay easy to tell apart at small sizes.
- `Views/Profile/ManageFamilyView.swift` and its edit sheet: the photo picker.
- VoiceOver: the avatar's label stays the member's name.

### Tests
- Saving, replacing, and removing a photo; the image is resized under the size limit.
- `FamilyAvatar` falls back to the initial when there's no photo (preview check in both color modes).

---

## R4. Discover tab (replaces Add), and a Friends tab

### Tabs
Five tabs either way. Add is an action, not a place, so the Add tab goes away and a **"+" button** appears at the top right of **Shelf** and **Discover**. It opens a menu: **Scan barcodes**, **Type it in**, **Import a spreadsheet**, **Import from Letterboxd**. Those screens are unchanged; only the way in moves. `AddFilmsView` becomes the sheet behind "+", or is removed if the menu covers everything.

The fourth tab depends on whether you use Friends:

| You are… | Tabs |
|---|---|
| Not signed in to Friends | Shelf, Discover, Tonight, **Lists**, Profile |
| Signed in to Friends | Shelf, Discover, Tonight, **Friends**, Profile |

- "Signed in to Friends" means `SocialViewModel.account != nil` (you've created a Friends account), whether or not you've added anyone yet.
- **Profile, for everyone:** under **Add to your Collection**, a new **Your lists** button opens the Lists screen (pushed, with a back button). Friends users reach Lists this way; everyone else has it in both places. The existing "See what your friends are watching" button stays for people **without** the Friends tab, and is hidden for people who have it.
- **"Add to your Collection"** on Profile opens the "+" menu instead of switching to the removed Add tab.
- **Switching:** signing in to Friends swaps the tab in place; signing out (or deleting the account) swaps it back, and if you were on the Friends tab you land on Profile.
- **iPad sidebar:** has room for both, so it always shows Lists, and adds Friends when signed in.
- **Links:** anything that used to select the Lists tab (for example "Add to list" confirmations, invite links that open lists) pushes the Lists screen when the Lists tab isn't there. Invite links (`movielibrary://`) for friends open the Friends tab when it exists.

### What Discover does
An endless, vertical feed of movies and shows from TMDB (no left/right carousel). Every card has quick actions, no need to open the details:

- **Add to list** (menu of your lists)
- **Watched** (one tap, with Undo; for shows, opens the season grid)
- **Review** (opens the existing `ReviewNoteSheet`)
- **Add to shelf** (asks for a format, and seasons for shows)

Tapping the poster opens the detail screen. Cards show checkmarks for what's already on your shelf, watched, reviewed, or on a list.

**Feed sections** (chips at the top): Trending, Popular, Top rated, New releases, On your services (from R6), and Movies / Shows / Both. There's also a search field and genre chips.

### Code changes
- `TMDBClient`: `trending(kind:page:)`, `popular`, `topRated`, `discover(kind:genres:page:)`, all returning `[Movie]` summaries with `posterPath`.
- New `DiscoverViewModel`: pages loaded as you scroll (`.onAppear` on the last few rows), duplicates dropped, one request at a time, and errors shown inline with Retry. It reads your state from `AppViewModel` by `CatalogKey`.
- New `Views/Discover/DiscoverView.swift` and `DiscoverCard.swift`: a `LazyVGrid` of poster cards on wide screens, a `LazyVStack` of rows on iPhone. Quick actions go in a row of icon buttons under each poster, plus `.contextMenu`.
- `AppTab`: replace `.add` with `.discover` (icon `sparkle.magnifyingglass`). Update `navBar`, `RootTabView`, the iPad sidebar, and `AppRouter`. Routes that used to switch to the Add tab now present the "+" menu.
- New `AddMenuButton` component used by Shelf and Discover.
- Without a TMDB key (UI tests, graders without a key), Discover pages through the bundled 200-movie catalog, so it never shows up empty.
- UI tests that tap the Add tab move to the "+" button.
- **Friends tab:** `AppTab` gains `.friends` (icon `person.2`). `AppRouter` gets `visibleTabs(isFriendsUser:)`, which `navBar` and `RootTabView` use instead of `AppTab.allCases`. `FriendsView` (today pushed from Profile as `.friends`) becomes the root of the Friends tab, with its own `NavigationStack`. The router moves off a hidden tab when the set changes.
- `ProfileView.actions`: **Add to your Collection** (opens the "+" menu), **Your lists** (pushes a new `.lists` route showing `ListsView`), and **See what your friends are watching** only when the Friends tab isn't shown.

### Tests
- Paging: the next page loads once, duplicates are dropped, and an error stops paging until Retry.
- Quick actions create off-shelf titles (R3) and update the card state.
- UI test: scroll, tap Watched, the movie shows in the automatic Watched list; "+" › Scan barcodes opens the scanner.
- Tabs: without a Friends account the tabs are Shelf, Discover, Tonight, Lists, Profile; with one, Friends replaces Lists; signing out while on Friends lands on Profile.
- Profile › Your lists opens Lists for both kinds of user.

---

## R5. Full Letterboxd import

### What it does now
`LetterboxdImporter` reads ratings, diary, and reviews, but **only updates titles already on your shelf**. Everything else is listed as unmatched and dropped.

### What it will do
Import everything from a Letterboxd export:

| Letterboxd file | Becomes |
|---|---|
| `diary.csv` | Watches with the diary date (full date), including rewatches |
| `watched.csv` | A watch with an **unknown date** for films that have no diary entry |
| `ratings.csv` | Your star rating |
| `reviews.csv` | Your review, dated by the watch date |
| `watchlist.csv` | The "Want to watch" list |
| `lists/*.csv` | A list with the same name (or added to an existing one with that name) |
| A list that means **owned** | Those films are **added to your shelf** |

Films not on your shelf become off-shelf titles (R3), so they show in the automatic Watched and Reviewed lists.

**"Owned" lists:** any list whose name contains "owned", "own", "my collection", "collection", "physical", "dvd", "blu-ray", or "4k" is marked "Add to my shelf" in the preview. You can switch any list on or off and pick the format for each one (DVD, Blu-ray, 4K, Digital). A list called "Blu-rays I own" defaults to Blu-ray.

**Matching:** each film is matched by name and year, first to the shelf and bundled catalog, then to TMDB (`search(_:year:)`), using the same online matching the spreadsheet import already has (`matchRowsOnline`). Films that still can't be matched show in a "Couldn't find" section with a search button for each.

### Picking the files
Letterboxd exports a `.zip`. iOS has no built-in unzip for apps, but the Files app unzips with one tap. The import screen will say "Unzip your export in Files, then choose the folder." It uses `.fileImporter(allowedContentTypes: [.folder, .commaSeparatedText])`, so you can pick the **whole folder** (reads every file, including `lists/`) or single CSVs as today.

**Letterboxd list files** have a short header block (the list's name and description) before the film table. The parser reads the name from the header and the films from the table that starts with `Position,Name,Year`.

### Code changes
- `Services/CollectionImporters.swift`: `LetterboxdImporter.parse(folder:)` returns a `LetterboxdExport` with `films` (merged entries with every watch date, not only the latest), `watchlist`, and `lists: [(name, films)]`. Add `isOwnedListName(_:)`.
- `ViewModels/ImportViewModels.swift`: `LetterboxdImportViewModel` gets a review step with sections (Watched and rated, Watchlist, each list with an "Add to my shelf" toggle and format), and a progress bar while matching online. Import runs in batches of 50 with one save each, so a 2,000-film export doesn't freeze the app.
- Imports are safe to run twice: films are matched by `CatalogKey`, watches with the same date aren't doubled, and list entries aren't repeated.
- `Views/Add/LetterboxdImportView.swift`: the new preview and help text.
- Add a small sample export folder to `Resources/Samples/` for tests and "Try a sample".

### Tests
- Parse a sample export folder with every file type, including a list file with its header.
- Owned-list name detection and format guessing.
- Importing twice doesn't double anything.
- An owned-list film already watched off the shelf moves onto the shelf and keeps its watches.

---

## R6. Streaming catalogs on the shelf

### What it will do
- When you pick your streaming services, **every movie and show on those services** (in your region) appears on your shelf.
- One shelf. Streaming titles carry a **service badge** ("Netflix"). A filter at the top of the Shelf switches between **All / Owned / Streaming**, and the count reads "212 owned · 3,400 streaming".
- If you own a title that's also streaming, it shows once, as your owned copy, with "Also on Netflix".
- Streaming titles work like any other: open details, mark watched (seasons for shows), review, add to a list, or **Add to shelf as owned**.
- **Tonight** picks from the same shelf, with the same All / Owned / Streaming choice.
- Catalogs update every night. When a title leaves a service:
  - If you never touched it, it quietly disappears.
  - If you watched, reviewed, or listed it, it stays as an off-shelf title (R3) with "Left Netflix on Jan 3".

### Architecture
```
TMDB  ──nightly──▶  Supabase (Postgres + scheduled Edge Function)  ──changes since last sync──▶  phone (local SwiftData store)
                                                                                                     │
                                         your synced shelf (iCloud, SchemaV9)  ◀── merged on the Shelf ┘
```

**Why this shape:**
- Full catalogs are thousands of titles per service. Fetching them on every phone would take hundreds of TMDB requests each. One nightly job does it once for everyone.
- The TMDB key stays on the server for this feature.
- The catalog is **not** copied into your iCloud-synced shelf. It's shared, public data that changes daily; syncing thousands of records per person would be slow and would hit CloudKit limits. Only titles you act on become real `OwnedTitle` records (R3), and those sync as usual.

### Server (Supabase)
**Tables**
| Table | Columns |
|---|---|
| `catalog_titles` | `kind`, `tmdb_id` (primary key together), `title`, `year`, `poster_path`, `genres`, `overview`, `runtime`, `certification`, `season_count`, `popularity`, `updated_at` |
| `availability` | `provider_id`, `region`, `kind`, `tmdb_id`, `first_seen`, `last_seen`, `removed_at` |
| `sync_runs` | `started_at`, `finished_at`, `provider_id`, `titles_seen`, `added`, `removed`, `error` |

**Nightly job** (`supabase/functions/sync-streaming-catalogs`, scheduled with `pg_cron` at about 3 a.m. US Eastern):
1. For each supported service and each kind (movie, TV), page through TMDB `/discover/{kind}` with `with_watch_providers`, `watch_region=US`, and `with_watch_monetization_types=flatrate`.
2. TMDB's discover stops at 500 pages (10,000 results). When a service has more than that, split the query by release-year ranges until each slice fits.
3. Upsert every title into `catalog_titles`; fetch full details (runtime, certification, seasons) only for titles that are new or haven't been refreshed in 30 days.
4. Set `last_seen` on everything seen; set `removed_at` on availability rows not seen in two runs in a row (so one bad night doesn't empty a catalog).
5. Stay under TMDB's rate limit (about 40 requests a second) with a small request queue. Log the run in `sync_runs`.

**Read API:** an Edge Function `catalog-changes?providers=8,337&region=US&since=<timestamp>` returning added or updated titles plus removals since that time, paged. First sync sends everything for your services (compressed, roughly a few MB for several services). Row Level Security: public read on these tables, writes only by the service role.

**Secrets:** the TMDB key is a Supabase secret. The app gets `SUPABASE_URL` and `SUPABASE_ANON_KEY` in `Secrets.plist` (placeholders in `Secrets.example.plist` and the README).

### Phone
- A **second, local-only SwiftData store** (`ModelConfiguration("StreamingCatalog", cloudKitDatabase: .none)`) with `StreamingTitle` and `StreamingAvailability` models. It's a cache; it can be deleted and rebuilt at any time, so it needs no migration plan.
- `StreamingCatalogService`: syncs on launch (if more than 12 hours old), when services change, and from Settings › Data › "Refresh now". Adding a service downloads its catalog; removing one deletes its rows.
- **Shelf performance:** with thousands of items, the Shelf can't keep everything in arrays. `ShelfViewModel` moves to fetches with predicates, sort descriptors, and `fetchLimit` paging for search, filters, and sort, over a merged `ShelfItem` (owned title or streaming title). The shelf grid is already lazy; check scrolling with Instruments on an older iPhone.
- **Acting on a streaming title** (watch, review, list, season) creates an off-shelf `OwnedTitle` (R3) with `format: .streaming` and the service, linked by `CatalogKey`. That is the only point it enters your synced data.
- **Watch on Netflix:** the detail screen links to the provider's page through TMDB's watch link (JustWatch), as `PurchaseOptions` does now.
- **Fallback:** if Supabase can't be reached and there's no cache yet (for example a grader without the keys), the phone fetches the **top 500** per service straight from TMDB, so the feature still works in a smaller form.
- `StreamingService.tmdbProviderID`: look the IDs up once from `/watch/providers/movie?watch_region=US` and hard-code them with a test. Current known ones are Netflix 8, Prime Video 9, Hulu 15, Disney+ 337, Apple TV+ 350, Paramount+ 531, Peacock 386, and Max 1899.

### Tonight
- `TonightViewModel.matches` works over `ShelfItem`. A "From" choice (All / Owned / Streaming) defaults to the Shelf's current filter.
- Filters that don't apply to streaming titles (format, location, tags, your stars) skip them rather than exclude them.
- Results show where each title is ("Blu-ray · Living room" or "Netflix"). Shows in progress suggest the next season.

### Code changes
- `supabase/functions/sync-streaming-catalogs/index.ts`, `supabase/functions/catalog-changes/index.ts`, and `supabase/migrations/…_streaming_catalog.sql` (tables, indexes, RLS, `pg_cron` schedule).
- New `Models/StreamingTitle.swift`, `Services/StreamingCatalogService.swift`, `Services/SupabaseClient.swift` (plain `URLSession`; no SDK needed).
- `CollectionStore`: open the second store next to the synced one.
- `ShelfViewModel`, `ShelfView`, `ShelfFilterSheet`: the merged items, the All / Owned / Streaming filter, the badge, and the counts.
- `TonightViewModel` and `TonightView`: the "From" choice and labels.
- `TitleDetailViewModel` and `TitleDetailView`: show a streaming title, with "Watch on Netflix" and "Add to shelf as owned".
- `EditSubscriptionsSheet`: text changes to "Titles on these services appear on your shelf", and saving starts a sync with progress.
- Settings › Data: "Streaming catalogs: 3,400 titles · updated Dec 14 · Refresh now".

### Tests
- Edge Function: discover paging and year splitting, removal after two missed runs (Deno tests with recorded TMDB responses).
- Phone: applying a change set (add, update, remove), removing a service, the 12-hour freshness rule, the TMDB fallback.
- Shelf: All / Owned / Streaming counts; an owned title that's also streaming shows once; acting on a streaming title creates exactly one off-shelf title; a touched title that leaves a service stays with "Left Netflix".
- Tonight with All: owned and streaming titles mixed, no duplicates.

### Things to check before building
- **TMDB terms:** TMDB allows caching its data, but read the current API terms on storing data server-side and how long it may be kept. JustWatch's where-to-watch data must be credited ("Where to watch data by JustWatch"), which the app already does; check that also covers a stored copy. If the app ever charges money, TMDB needs a commercial license.
- **Supabase free tier:** 500 MB database and Edge Function limits. Full US catalogs for eight services are on the order of 30,000 to 40,000 titles, well under that, but check the nightly job finishes within the Edge Function time limit; split it into one run per service if not.
- **Region:** US only to start. Other regions are a column already, so they can be added later.

---

## R7. A/B test: step-by-step Tonight vs. the current Tonight

### The two versions
- **A (current):** every filter on one screen, then Pick.
- **B (step by step):** one question per screen, moving forward with a progress bar and Back:
  1. Who's watching?
  2. What mood? (skip allowed)
  3. How long have you got?
  4. Seen it before? (Not watched yet / Anything / Rewatch / Keep watching a show)
  5. From: All, Owned, or Streaming
  6. Result: the pick, with "Another one" and "See all matches".

  Each step shows "37 matches so far", and a step with only one sensible answer is skipped. Less common filters (format, film rating, tags, lists, your stars) sit behind "More filters" on the last step.

Both versions use the **same `TonightViewModel`**, so the picks are identical; only the screens differ.

### Assigning people
- On first launch, each install is put in A or B at random (50/50) and saved in `UserDefaults` (`tonightVariant`). It never changes by itself, so people get a consistent experience.
- Settings › About (TestFlight and Debug builds only) has a "Tonight layout" override, so you can demo both. Overridden sessions are logged as such and left out of the results.
- UI tests set the variant with a launch argument.

### What to measure
| Metric | Meaning |
|---|---|
| Completion rate | Opened Tonight and reached a pick |
| Time to first pick | Seconds from opening Tonight to the first pick |
| Rerolls | "Another one" taps before settling |
| Acted on the pick | Tapped Watch, marked Watched, or opened details within 10 minutes |
| Abandonment step | (B only) which step people leave on |
| Ease score | After a pick, an optional one-question prompt: "How easy was that? 1 to 5" (at most once a week) |

### Where the numbers go (decided: CloudKit)
The **CloudKit public database** the app already uses for Social (`CloudKitSocialService`), with a `TonightSession` record type: variant, anonymous install ID (a random UUID, not linked to the Apple ID), app version, duration, steps reached, rerolls, outcome, and ease score. Results are read in the CloudKit Console and exported to CSV.

- Update `PrivacyInfo.xcprivacy` and `docs/privacy.md` ("anonymous usage data about the Tonight screen").
- Add a Settings toggle, "Share anonymous usage data", on by default.
- Update the App Store privacy label (Usage Data, not linked to you).
- Deploy the `TonightSession` record type to Production before the TestFlight upload.

### Running the test (decided: 2 weeks)
- Run for **2 weeks** from the TestFlight build that includes it, then decide.
- **B wins if** its completion rate is at least as good as A's **and** its median time to first pick is no more than 20% slower, **or** its average ease score is at least 0.5 higher. Otherwise A stays.
- Testers are a small group, so the numbers will be rough. Write the result and the decision into this file when the test ends, then remove the losing version and the override.

### Code changes
- New `Models/Experiment.swift` (`TonightVariant`, assignment, override).
- New `Services/ExperimentLogger.swift` (queues events, sends in batches, does nothing when sharing is off or when testing).
- New `Views/Tonight/TonightStepsView.swift` and a step view per question; `RootTabView` shows `TonightView` or `TonightStepsView` by variant.
- `TonightViewModel`: `matchCount(afterStep:)` and logging hooks (opened, step reached, picked, rerolled, acted).

### Tests
- Assignment is stable across launches and split about 50/50 over many installs.
- The step flow reaches the same pick as the one-screen version for the same choices.
- The logger sends nothing when sharing is off.
- UI test for each variant: open Tonight and reach a pick.

---

## Before each TestFlight upload
- **R1 and R1.5** can ship together right away.
- **R2, R3, R3.5, and R3.6** ship together (SchemaV9). Deploy the new CloudKit schema fields (`isOnShelf`, `seasonCount`, `WatchEvent.season`, `WatchEvent.datePrecision`, `ListEntry.kind`, the `TitleCopy` record type, `CustomFieldValue.copy`, and `FamilyMember.photo`) to **Production** in the CloudKit Console before the upload.
- **R4** changes the tab bar (Add removed; Friends replaces Lists for Friends users); update screenshots and any TestFlight "What to test" notes that mention the Add tab.
- **R6**: deploy the Supabase tables, functions, and schedule; let the nightly job run at least once; add the Supabase URL and anon key to the build's `Secrets.plist`.
- **R7**: deploy the `TonightSession` record type to Production, and update the privacy label first.
- Update `PROJECT2.md`, `README.md` (credits for TMDB TV data and JustWatch; Supabase setup and secrets), and Settings › Acknowledgments as features land.

## Things only you can do
- Supabase: confirm the project to use, set the TMDB key as a secret, and enable `pg_cron`.
- CloudKit Console: deploy schema changes to Production (R2/R3 and R7).
- App Store Connect: update the privacy label (R7).
