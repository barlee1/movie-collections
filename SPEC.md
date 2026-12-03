# Movie Library — Product Spec (Draft)

**Status:** Draft, updated December 2, 2026
**Platform:** iPhone and iPad, iOS 27 or later
**Stack:** SwiftUI, SwiftData, MVVM
**Related docs:** [ROADMAP.md](ROADMAP.md) (plans and build log), [DATA_DESIGN.md](DATA_DESIGN.md) (ERD), [TESTFLIGHT.md](TESTFLIGHT.md) (release steps)

---

## 1. Overview

Movie Library is an iPhone app for keeping track of the movies and shows you have, whether they're on disc, owned digitally, or on a streaming service. It records what you've watched, what you thought of it, and where each DVD actually is. When the household can't decide what to watch, **Tonight** picks something from your shelf that fits the mood and the people watching.

Everything is stored on the phone and the app works offline. The one exception is Friends (Milestone 5), which is optional and keeps accounts and shared items in iCloud through CloudKit.

### Problem

Families with a mix of DVDs, digital purchases, and several streaming services lose track of what they have, what they've seen, and who borrowed which disc. Picking a movie for a group with kids of different ages takes longer than watching one.

### Goals

1. One place to see everything you have, no matter the format.
2. Logging a watch, rating something, or noting where a disc is takes one tap or close to it.
3. Help a group pick something nobody has seen, at a rating that suits the youngest viewer.
4. Make it easy to bring in an existing collection (cover scan, spreadsheet, Letterboxd).
5. Get the app to testers on TestFlight quickly, then improve it through updates.

### Non-goals (for now)

- Recommendations based on ratings.
- Mac, Android, or web.
- Barcode or UPC lookup, since it needs an online UPC database.
- Sharing family data with anyone.

---

## 2. Users

| Persona | Needs |
| --- | --- |
| **Collector** (main user) | Catalogs DVDs and digital copies, logs watches, writes reviews, tracks loans. |
| **Family organizer** | Picks movies for the household, keeps track of who has seen what, keeps picks age-appropriate. |
| **Guest / new tester** | Tries the app with their own movies before signing in. Starts with an empty shelf. |
| **Friend** | Sees a friend's reviews, shelf, and watch activity, if that friend allows it. |

---

## 3. Navigation

Five tabs: **Shelf**, **Tonight**, **Add**, **Lists**, **Profile**. Reviews open from Profile. Other screens: Title detail, Settings, Friends, Sign in, and the import flows.

Tapping a movie anywhere opens its detail screen. There's no left/right carousel between movies.

---

## 4. Functional Requirements

Status key: **Built** = in the app now. **Planned** = designed but not built yet.

### 4.1 Onboarding and profile

| ID | Requirement | Status |
| --- | --- | --- |
| P-1 | First launch starts as a guest with an empty shelf. Sample data is never loaded on its own. | Built |
| P-2 | Guests can use Shelf, Add, Tonight, and Reviews. Profile and Friends show a sign-in page. | Built |
| P-3 | Signing in saves a name, an optional photo, and streaming subscriptions on the phone. Everything the guest added is kept. | Built |
| P-4 | Signed-in users can load or remove the sample movies. | Built |
| P-5 | Sign in with Apple adds a friends account to the on-phone profile, using its name. The photo stays on the phone. | Built |

### 4.2 Shelf

| ID | Requirement | Status |
| --- | --- | --- |
| S-1 | Poster grid of every title, with format and service badges (DVD disc, Digital `icloud`, Streaming `tv`). | Built |
| S-2 | Native iOS search across title, director, cast, genre, year, and tags, with suggestion tokens. | Built |
| S-3 | All / Not reviewed / Reviewed search scopes. | Built |
| S-4 | Filter sheet: format, service, film rating, location, tags, and "Not seen by" family members. | Built |
| S-5 | Sort by A to Z (ignoring The/A/An), Last watched, Recently added, or Your rating. The choice is remembered. | Built |
| S-6 | Tapping a poster zooms into the detail screen. Back returns to the shelf as it was. | Built |

### 4.3 Adding titles

| ID | Requirement | Status |
| --- | --- | --- |
| A-1 | **Type it in:** a full form. Typing a title suggests catalog matches, and tapping one fills in the fields. Every field can still be edited. | Built |
| A-2 | **Scan a cover:** camera or photo, text read on the device with Vision, then matched to the catalog. | Built |
| A-3 | **Spreadsheet import** from CSV, including the Where and Tags columns. | Built |
| A-4 | **Letterboxd import:** ratings, reviews, and every diary watch for films you own. | Built |
| A-5 | Catalog search uses the TMDB API when a key is present, and falls back to the bundled 200 movies. | Built (key pending) |

### 4.4 Title detail

| ID | Requirement | Status |
| --- | --- | --- |
| D-1 | Shows the title's details, genres, runtime, film rating, director, cast, and format/service. | Built |
| D-2 | One-tap Watched and Reviewed check-offs. | Built |
| D-3 | Watch history: many watches, each with a date and note. Log, edit, or delete them. Future dates aren't allowed. | Built |
| D-4 | Review: a half-star rating (0.5 to 5) and a note, in a sheet just for the review. | Built |
| D-5 | Where it is (DVDs): Shelf, Loaned out, or a custom place, with **Move** and **Mark returned**. | Built |
| D-6 | Loans record who has it, since when, and an optional due date. Overdue loans are marked. | Built |
| D-7 | Tags shown as colored chips, picked from a tag picker that can also create tags. | Built |
| D-8 | **Watch trailer** (YouTube search) and IMDb links. | Built |
| D-9 | Family section: who has seen it, each member's rating, and "Not seen by" summary. | Built |
| D-10 | "Own it instead" card on Streaming titles: eBay disc search and stores that sell a digital copy. | Built |
| D-11 | Edit sheet for every field. | Built |

### 4.5 Tonight

| ID | Requirement | Status |
| --- | --- | --- |
| T-1 | Filters: mood, genre, runtime, format, tags, film rating, and your star rating. | Built |
| T-2 | **Seen it?**: Not reviewed yet, Anything, or Rewatch (at least one logged watch). | Built |
| T-3 | **Who's watching?**: with two or more people, "None of them have seen it" or "Most haven't seen it". | Built |
| T-4 | If the youngest viewer is under 17, suggest only film ratings that fit them. Can be turned off. | Built |
| T-5 | **Pick one for me** chooses a random match. | Built |

### 4.6 Reviews

| ID | Requirement | Status |
| --- | --- | --- |
| R-1 | A tab listing every review, which opens the title's detail screen. | Built |

### 4.7 Family

| ID | Requirement | Status |
| --- | --- | --- |
| F-1 | Up to 15 members, each with a name, optional age, and avatar color. Add, edit, reorder, and remove them. | Built |
| F-2 | Per member: seen check and half-star rating for each title. | Built |
| F-3 | "Who was there?" on each logged watch. | Built |
| F-4 | The signed-in user can appear in family pickers. Can be turned off. | Built |
| F-5 | Family data stays on the phone. It's never shared and isn't in the CSV export. | Built |

### 4.8 Settings

| ID | Requirement | Status |
| --- | --- | --- |
| ST-1 | Account and streaming services. | Built |
| ST-2 | Organizing: manage locations (Shelf and Loaned out can't be deleted) and tags (rename, recolor, merge, delete). List of discs currently loaned out. | Built |
| ST-3 | Data: import, export the shelf as CSV, load or remove sample movies, delete all data. | Built |
| ST-4 | Suggestions: an "Own it instead" switch. | Built |
| ST-5 | About: TMDB and JustWatch credits, privacy policy link, Send feedback. | Built (needs the URL and email) |

### 4.9 Notifications

| ID | Requirement | Status |
| --- | --- | --- |
| N-1 | Loan reminder at 9 AM on the due day ("Ask Sam for Inception back"). | Built |
| N-2 | Permission is asked the first time a due date is set, not at launch. | Built |
| N-3 | Reminders are rebuilt after every shelf change, so they stay correct. | Built |

### 4.10 Social (Milestone 5)

| ID | Requirement | Status |
| --- | --- | --- |
| SO-1 | Accounts through CloudKit, with Sign in with Apple only. | Built |
| SO-2 | A unique @handle for each account. | Built |
| SO-3 | Mutual friends: send a request, and accepting it makes you friends both ways. | Built |
| SO-4 | Find people by @handle search (Public accounts only) or by invite link. No contacts matching. | Built |
| SO-5 | Friends feed showing reviews, ratings, watch activity, and shelf titles, newest first. Replaces the sample friends. | Built |
| SO-6 | Separate switches for sharing reviews/ratings, shelf, and watch activity. All are on by default. | Built |
| SO-7 | Public or Friends only account (default Friends only). Friends only hides you from search. Either way, only friends can read what's shared, enforced by iCloud sharing. | Built |
| SO-8 | Report content (goes to the feedback email) and block people in the app. | Built (Report needs the email) |
| SO-9 | Delete your account from inside the app, revoking Sign in with Apple. | Built (revocation needs the function deployed) |
| SO-10 | Invite links (`movielibrary://friend/<handle>`) shared from the share sheet. | Built |
| SO-11 | Family data, locations, loans, tags, services, and the profile photo are never shared. | Built |

---

## 5. Data

See [DATA_DESIGN.md](DATA_DESIGN.md) for the full ERD.

- **SwiftData (on device):** `OwnedTitle`, `Review`, `WatchEvent`, `StorageLocation`, `Tag`, `FamilyMember`, `FamilyRating`.
- **UserDefaults:** `UserProfile` and app settings.
- **Read-only catalog:** `Movie`, from the bundled `movies_200.csv` or TMDB.
- **CloudKit public database (Friends):** `Account`, `Handle`, `FriendLink`, `Activity`. See DATA_DESIGN.md.
- **Versioning:** `SchemaV1` to `SchemaV5` with `RewindClubMigrationPlan`, so app updates upgrade an existing shelf instead of losing it.

| Version | Added |
| --- | --- |
| V1 | `OwnedTitle`, `Review` |
| V2 | `WatchEvent`, `StorageLocation`, `Tag` |
| V3 | `FamilyMember`, `FamilyRating`, `WatchEvent.viewers` |
| V4 | `OwnedTitle.loanDueOn` |
| V5 | `OwnedTitle.posterPath`, `customPoster`, `MovieList`, `ListEntry`, `CustomField`, `CustomFieldValue` |

---

## 6. Architecture

- **MVVM.** Views stay thin. Each screen has an `@Observable` view model. `AppViewModel` is the only place that changes saved data. It saves through `CollectionStore` and then refreshes, so every screen updates.
- **Services:** `CollectionStore` (SwiftData), `MovieCatalogService` and `TMDBClient`, importers and exporter, `CSVParser`, `TitleMatching`, `LoanReminders`.
- **Navigation:** a tab shell with a router for each tab.
- **Theme:** five brand colors with derived role names (views only use the role names), Caprasimo and Figtree fonts.
- **Concurrency:** Swift async/await, not Combine.

### External services

| Service | Used for | Required? |
| --- | --- | --- |
| TMDB API | Catalog search, details, where-to-buy (JustWatch data) | No. The bundled catalog is the fallback. |
| YouTube / IMDb / eBay / stores | Links that open outside the app | No |
| CloudKit + Sign in with Apple | Friends accounts, friendships, and shared items (in private zones shared with friends) | Only for Friends |
| Supabase Edge Function | Revokes Sign in with Apple when a friends account is deleted. Stores nothing. | Only for deleting a friends account |

---

## 7. Non-Functional Requirements

| Area | Requirement |
| --- | --- |
| Offline | Everything except TMDB lookups and Social works without a network. |
| Privacy | No tracking. The camera is used only to read case text on the phone. Family data is never shared. The privacy manifest declares the UserDefaults reason. |
| Data safety | Every schema change has a migration. App updates must never wipe a shelf. |
| Accessibility | VoiceOver labels and correct frames on posters and controls. Dynamic Type supported. |
| Performance | The shelf grid and filters stay smooth with a few hundred titles. |
| Device | iPhone and iPad, all orientations, Split View and Stage Manager. Wide iPad layouts use a sidebar and two columns. |
| Compliance | `ITSAppUsesNonExemptEncryption = NO`. Attribution for TMDB and JustWatch. |

---

## 8. Milestones

| Milestone | Scope | Status |
| --- | --- | --- |
| 0. Beta foundation | Guest start, sign-in, data versioning, TMDB, privacy policy, TestFlight prep | Code done. The account steps are left for you. |
| 1. Quick wins | Format icons, trailer link, shelf sorting, Tonight star filter, native search, Settings | Built |
| 2. Collection depth | Multiple watch dates, locations, tags (V2) | Built |
| 3. Family | Members, who has seen what, family ratings, Tonight group picks (V3) | Built |
| 4. Own it instead | Where-to-buy suggestions for streaming titles | Built |
| 6. Straight to details | Carousel removed; tapping opens details | Built |
| 7. Small fixes | Rewatch meaning, loan due dates and reminders (V4) | Built |
| iPad | Resizable layouts, sidebar, two-column screens | Built |
| 5. Social | Accounts, mutual friends, sharing, privacy | Built. Needs the CloudKit setup in TESTFLIGHT.md. |
| 8. Testing catch-up | Update and add tests, run them all | Built (204 tests passing) |
| 9. Quick fixes | Date style, Locations hint, Watched / Not watched on Shelf, Reviews on Profile, Edit profile in Settings | Built |
| 10. Cleaner detail screen | Grouped progress and family boxes, Loan out button, full-screen edit form | Built |
| 11. Movie posters | TMDB posters and your own uploads | Built |
| 12. Your lists | Lists tab replacing Reviews; starts with Want to watch and Watched | Built |
| 13. Custom fields | Your own fields on every title | Built (`SchemaV5`) |
| 14. TV app | Tonight on Apple TV and other TVs (see TV_APP_PLAN.md) | Plan written |

---

## 9. Risks and Dependencies

| Item | Impact |
| --- | --- |
| Signing team not picked yet | Enrolled, but the team still has to be set in Signing & Capabilities before TestFlight, CloudKit, and Sign in with Apple. |
| CloudKit indexes and Production schema | Friends can't load until the indexes are added, and TestFlight uses Production, so the schema must be deployed. |
| Revoke function not deployed | Until `AppInfo.appleRevocationURL` is set, deleting a friends account can't turn off Sign in with Apple; the person is told how to do it by hand. |
| TMDB key not issued | The app uses only the 200 bundled movies, and where-to-buy data is limited. |
| Privacy policy not hosted | Required for TestFlight external testing and the App Store. |
| Feedback email not set | "Send feedback" stays hidden, and Social reports have nowhere to go. |
| Tests paused | Some unit and UI tests are out of date since Milestones 1 to 7 and need catching up before release. |
| App Store social rules (1.2, 5.1.1(v), 4.8) | Report, block, in-app account deletion, and Sign in with Apple revocation are built. Report needs the feedback email; revocation needs the Supabase function deployed. |

---

## 10. Open Questions

1. Should friend requests send a push notification, so they don't wait until Friends is opened?
2. Which dedicated email address goes in `AppInfo.feedbackEmail`?
3. Should family members' ages go up on their own over time? Today they stay as typed.
4. Is a "Subscription check-up" screen or affiliate links wanted after Milestone 4?
5. Is there a target date for the first TestFlight build and for the App Store release?
