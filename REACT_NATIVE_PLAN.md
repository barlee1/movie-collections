# React Native plan: Movie Library on iOS, Android, and the web

Goal: one TypeScript codebase that ships Movie Library to the App Store, Google Play, and a website, with the same features as the Swift app (about 24,000 lines, 147 files, data version 8).

The Swift app stays on `main` / `milestone-5-social` and keeps shipping to TestFlight until the React Native app matches it. This work happens on the `react-native` branch. No merges between the two without sign-off.

---

## Confirmed choices (2026-12-22)

- **Supabase** for accounts and sync (Postgres, Auth, Storage, Edge Functions).
- **Sign-in options:** Sign in with Apple, **Google**, and email magic link.
- **PowerSync free tier** for offline-first sync, moving to Pro ($49/month) only if the app outgrows it.

### Free tier limits to plan around

| Service | Limit on the free plan | What it means here |
| --- | --- | --- |
| PowerSync | 2 GB synced a month, 500 MB hosted data, **50 peak clients at once**, 2 instances | Fine for development and TestFlight-sized use. Shelves are small (text rows). Posters stay in Supabase Storage, outside sync. When the 50-client cap is hit, new devices get refused (HTTP 429), but devices already connected keep syncing. |
| PowerSync | **Projects turn off after 1 week of no activity** | During slow weeks of development, reactivate it from the dashboard. Before launch, go to Pro, or keep it active with real users. |
| Supabase | Free projects pause after 1 week of no activity, and have small database and storage quotas | Same as above. Go to Pro before a public launch. |

Check [PowerSync pricing](https://powersync.com/pricing) and Supabase's pricing page again before launch, since these numbers change.

### Google sign-in setup

- In Google Cloud Console, make OAuth client ids for **iOS**, **Android** (package name + SHA-1 from EAS credentials), and **Web**.
- On iOS and Android, use the native Google sign-in library (`@react-native-google-signin/google-signin`), then `supabase.auth.signInWithIdToken`. On web, use Supabase's OAuth redirect.
- Native Google sign-in needs an Expo **development build**, not Expo Go.
- Add Google to the privacy policy and the Play Store Data safety form.

## 1. Decisions

| Area | Swift today | React Native choice | Why |
| --- | --- | --- | --- |
| Framework | SwiftUI | **Expo** (SDK latest) with **Expo Router**, TypeScript strict | One project builds iOS, Android, and web. File-based routes map onto the current tabs and stacks. Builds and store uploads through EAS. |
| Web | none | **react-native-web** through Expo, static export | Same screens, served as a static site (GitHub Pages already hosts `docs/`, or Vercel/Netlify). |
| Local data | SwiftData, `SchemaV1`–`V8` with a migration plan | **SQLite** (`expo-sqlite`, which also runs on web) + **Drizzle ORM** with Drizzle migrations | Typed schema and versioned migrations, so the idea behind `SchemaVersions.swift` carries over. |
| Sync between devices | Private CloudKit database | **Supabase Postgres** + **PowerSync** free tier (offline-first sync into the local SQLite) | CloudKit only works on Apple devices. Supabase is already in the repo (`supabase/functions`). PowerSync keeps the app working offline, like it does now. |
| Accounts | Sign in with Apple (Friends only) | **Supabase Auth**: Sign in with Apple, Google, email magic link | Android and web users need a way in. Apple requires Sign in with Apple when other social logins are offered. |
| Friends / social | CloudKit public database + shared zones | Postgres tables with **row-level security**, plus Supabase Realtime for the feed | Same features: @handles, requests, feed, Friends-only/Public, report, block, delete account. |
| State | `@Observable` view models, `AppViewModel` | **Zustand** for app state, **TanStack Query** for network data (TMDB, UPCitemdb) | Keeps MVVM's split: screens stay thin, and logic lives in hooks and stores that can be tested. |
| TMDB | Token in `Secrets.plist` | **Supabase Edge Function proxy** (`tmdb-proxy`) | A token in a web bundle is public. The proxy keeps it on the server for all three platforms. |
| Barcode scanning | VisionKit live scanner | **expo-camera** barcode scanning (iOS/Android). Web: the browser `BarcodeDetector` where it exists, typed entry otherwise | Lookups go through an edge function (`barcode-lookup`), since UPCitemdb blocks browser calls (CORS). |
| Poster photos | PhotosUI, `customPoster` stored as data | **expo-image-picker** + **Supabase Storage** | Images don't belong in synced rows. |
| Loan reminders | UserNotifications | **expo-notifications** (local) on iOS/Android. Web: an in-app "due soon" banner | Web push isn't worth it for this. |
| CSV / Letterboxd import, export | `CSVParser`, importers, `CollectionExporter` | **papaparse**, **expo-document-picker**, **expo-sharing** (a file download on web) | Straight port. |
| Theme, fonts | `Theme.swift`, Caprasimo + Figtree | Design tokens in `theme.ts`, **expo-font**, light/dark from `useColorScheme` | Keep the five brand colors and the WCAG AA contrast checks. |
| iPad split view | `NavigationSplitView` | Responsive layout: sidebar + list + detail at ≥ 900 px wide, tabs below that | The same layout covers iPad, Android tablets, and desktop browsers. |
| Tests | Swift Testing, XCUITest | **Jest** + React Native Testing Library; **Maestro** for end-to-end on devices; **Playwright** for web | Port the existing test cases. They describe how the app should behave. |

## 2. Repo layout on the `react-native` branch

The Swift project stays where it is. The new app goes in its own folder, so the branch keeps both:

```
MovieCollection/            Swift app (unchanged)
app/                        Expo app (new)
  src/app/                  Expo Router routes: (tabs)/shelf, browse, tonight, lists, profile; title/[id]; add/...
  src/features/             One folder per area: shelf, browse, tonight, add, detail, lists, friends, settings
  src/db/                   Drizzle schema, migrations, queries (replaces Models/ + CollectionStore)
  src/sync/                 PowerSync setup and sync rules
  src/services/             tmdb, barcode, catalog, csv, importers, exporter, titleMatching, duplicateFinder
  src/components/           PosterArt, StarRating, Tags, ChipButton, FamilyAvatar, FlowLayout, ...
  src/theme/                Colors, fonts, spacing
  assets/                   Fonts, the bundled 200-movie catalog, sample CSVs
supabase/
  migrations/               Postgres schema + row-level security policies
  functions/                revoke-apple-signin (existing), tmdb-proxy, barcode-lookup, delete-account
```

## 3. Data model

Map each SwiftData model in `SchemaV8.swift` to a table. Every row gets a `uuid` id, an `owner_id`, `created_at`, `updated_at`, and a soft-delete `deleted_at`, which sync needs.

- `owned_titles` (catalog id, title, kind, year, runtime, director, overview, film rating, IMDb id, poster path, custom poster URL, notes, loan fields, date added)
- `title_copies` (format, physical media name, service, location, owned seasons): from `TitleCopy.swift`
- `title_genres`, `title_cast`: or JSON arrays, since they're read-only lists
- `reviews`, `watch_events`, `watch_event_viewers`, `family_members`, `family_ratings`
- `storage_locations`, `tags`, `title_tags`
- `lists`, `list_entries` (plus smart-list rules from `SmartListView`)
- `custom_fields`, `custom_field_values`
- Social: `profiles` (handle, visibility), `friendships`, `feed_items`, `reports`, `blocks`

Postgres and local SQLite use the same schema. Row-level security limits each user to their own rows, and to friends' public feed items.

`CollectionStore+Sync`'s job (merging duplicate starter lists, tags, and locations made on two devices) becomes simpler: seed starter rows with fixed ids per user, so two devices make the same row instead of two copies.

## 4. Moving current users over

TestFlight users have shelves in SwiftData and iCloud. The React Native app can't read those directly. `CollectionExporter` writes CSV, which loses lists, family members, watch history, and custom field definitions.

1. **Add a full JSON backup to the Swift app** (one more TestFlight build): every model, with ids and relationships, in a versioned format.
2. **Write a JSON importer in the React Native app** that reads that file into SQLite. It's also useful as a general backup and restore feature.
3. **Ship on the same App Store record and bundle id** (`brownk1.MovieCollection`), so the update replaces the Swift app. The first launch shows "Bring your shelf over" with steps.
4. Keep the Swift build on TestFlight until users have moved.

## 5. Phases

Each phase ends with something that runs on all three platforms.

**Phase 0: Setup (≈1 week)**
- Make the Expo app in `app/` with TypeScript, Expo Router, ESLint/Prettier, Jest, and EAS config.
- Theme tokens, fonts, light/dark mode, the tab shell, and the responsive split layout.
- CI on GitHub Actions: type check, lint, tests, a web build.

**Phase 1: Shelf on the device, no account (≈3 weeks)**
- Drizzle schema + first migration; port `ShelfSeeder` and the sample movies.
- Port pure logic first, with its tests: `CSVParser`, `TitleMatching`, `DuplicateFinder`, `MovieCatalogService` (bundled catalog), filters and sorting from `ShelfViewModel`.
- Screens: Shelf (grid, search with scopes, filter sheet, sort), Browse (A to Z with letter index, genre, actor, tag), Title detail, Edit title, Add title (catalog autofill).

**Phase 2: Collection depth (≈3 weeks)**
- Copies and formats, TV seasons (`SeasonGrid`, `OwnedSeasonsPicker`), watch history with family check-off, reviews with half stars, tags, locations, loans + reminders, custom fields, lists + smart lists.
- Tonight picker.
- Import (CSV, Letterboxd) and export (CSV + the new JSON backup).

**Phase 3: Online catalog and scanning (≈2 weeks)**
- Edge functions `tmdb-proxy` and `barcode-lookup`; TMDB search, posters, where-to-buy (JustWatch through TMDB), trailers.
- Barcode scanner on iOS/Android, with the web fallback. Poster photos to Supabase Storage.

**Phase 4: Accounts and sync (≈3 weeks)**
- Supabase Auth (Apple, Google, email). Postgres migrations + row-level security. PowerSync sync rules.
- Signed-out use stays local-only. On sign-in, upload the local shelf.
- Tests: two devices editing offline, then syncing; conflict rule is last write wins per field.

**Phase 5: Friends (≈2 weeks)**
- Handles, requests, feed, visibility, report/block, delete account (App Store and Play both require it). Move `revoke-apple-signin` into the delete-account flow.

**Phase 6: Polish and release (≈2 weeks)**
- Accessibility pass (screen readers, font scaling, contrast), tablet and desktop layouts, offline states, error handling.
- Port the UI tests to Maestro (mobile) and Playwright (web).
- The Swift JSON backup build + the React Native importer (section 4).
- Store listings: App Store (replacing the Swift build), Google Play (new listing, Data safety form), web deploy. Update `docs/privacy.md` for Supabase, Google sign-in, and Android.

**Total: about 16 weeks** for one developer working steadily. Phases 2 and 3 can overlap.

## 6. Risks

| Risk | Plan |
| --- | --- |
| SQLite on web is newer and slower than on phones | Test early in Phase 1 with 2,000+ titles. Fallback: PowerSync's web SQLite build, or IndexedDB through the same query layer. |
| Barcode scanning on web is patchy (Safari has no `BarcodeDetector`) | Typed barcode entry and title search always work. Scanning is a bonus on web. |
| Losing current users' data in the switch | Section 4: JSON backup first, same bundle id, keep the Swift build available. |
| Sync conflicts | Per-field timestamps, soft deletes, and tests with two simulated devices before release. |
| Server costs (Supabase, PowerSync) | Start on both free tiers (see "Free tier limits"). Move to paid plans before a public launch, because free projects turn off when inactive. |
| Doing the work twice while both apps exist | Freeze new features in Swift once Phase 2 starts. Only bug fixes go there. |

## 7. Branches

- `milestone-5-social` (and `main`): the Swift app. Keeps shipping to TestFlight.
- `react-native`: this plan and the Expo app in `app/`.
- Merging `react-native` into `main` happens only after sign-off, once the React Native app is ready to replace the Swift build.
