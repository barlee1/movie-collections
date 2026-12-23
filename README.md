# Movie Library

An iPhone and iPad app for keeping track of the movies and shows you own on disc, own digitally, or stream: what you've watched, what you thought of it, and where the DVD actually is. When you can't decide, **Tonight** picks something from your shelf that fits the mood.

Built with SwiftUI and SwiftData, following MVVM. Your shelf is saved on the device and synced to your own private iCloud database, so it shows up on your iPhone and iPad. The optional Friends feature uses Sign in with Apple and CloudKit.

## Deploy URLs

| What | Where |
| --- | --- |
| TestFlight (install the app) | `TESTFLIGHT_PUBLIC_LINK` (added once Apple's Beta App Review approves the external group) |
| Support page | https://barlee1.github.io/movie-collections/ |
| Privacy policy | https://barlee1.github.io/movie-collections/docs/privacy.html |
| Hosted backend | Apple CloudKit, container `iCloud.brownk1.MovieCollection`: each person's **private database** holds their synced shelf; the **public database** and shared zones hold Friends. Apple hosts it, so there's no server to run. |
| Revoke function (optional) | `https://YOUR_PROJECT_REF.supabase.co/functions/v1/revoke-apple-signin` (Supabase Edge Function, stores nothing) |

## Run it locally

**You need** a Mac with Xcode 27 or later and the iOS 27 simulator. No keys or accounts are required to run it.

1. Clone the repo: `git clone https://github.com/barlee1/movie-collections.git`
2. Open `MovieCollection.xcodeproj` in Xcode.
3. Pick the **MovieCollection** scheme and an iPhone or iPad simulator, then **Run** (⌘R).
4. The app starts with an empty shelf. To look around with data, open **Profile**, sign in with any name, then choose **Settings › Data › Load the sample movies**.
5. Run the tests with **Product › Test** (⌘U). The `MovieCollection` test plan has the unit tests (Swift Testing) and UI tests (XCUIAutomation). UI tests launch with `-UITesting`, which gives each run a throwaway in-memory shelf.

**Without any secrets**, search uses the bundled 200-movie catalog, barcode lookups still work, and everything is saved on the device.

**On a real device, or to try iCloud sync and Friends**, the app has to be signed with your own Apple team:

1. In the target's **Signing & Capabilities**, pick your **Team** and change the **Bundle Identifier** (for example `com.yourname.MovieCollection`).
2. Under **iCloud**, replace the container with your own (for example `iCloud.com.yourname.MovieCollection`).
3. In `MovieCollection/Models/AppInfo.swift`, set `iCloudContainer` to that container, or to `nil` to keep the shelf on the device only.

If iCloud can't be set up, the app falls back to an on-device store and keeps working; **Settings › Data › iCloud sync** shows which one it's using.

## Secrets and environment variables

All of these are optional, and the repo only ever contains placeholders. **Never commit real keys.** `Secrets.plist`, `.env` files, and `.p8` keys are git-ignored.

| Name | Where it goes | What it's for | Placeholder |
| --- | --- | --- | --- |
| `TMDBReadAccessToken` | `MovieCollection/Resources/Secrets.plist` (copy `Secrets.example.plist` there) | Live movie search and posters from TMDB | `YOUR_TMDB_READ_ACCESS_TOKEN` |
| `TMDBAPIKey` | Same file, instead of the token | Same, with TMDB's short API key | `YOUR_TMDB_API_KEY` |
| `TMDB_READ_ACCESS_TOKEN` or `TMDB_API_KEY` | Environment variable: **Product › Scheme › Edit Scheme › Run › Arguments**, in a personal (unshared) copy of the scheme | Same, without making `Secrets.plist` | `YOUR_TMDB_READ_ACCESS_TOKEN` |
| Team and bundle ID | Xcode › Signing & Capabilities | Running on a device, iCloud sync, Friends | `YOUR_TEAM_ID`, `com.yourname.MovieCollection` |
| `iCloudContainer` | `AppInfo.swift` | Which iCloud container the shelf syncs with (`nil` turns sync off) | `iCloud.com.yourname.MovieCollection` |
| `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID`, `APPLE_PRIVATE_KEY` | Supabase secrets (copy `supabase/.env.example` to `supabase/.env`, then `supabase secrets set --env-file supabase/.env`). **Server only**, never in the app | The Sign in with Apple revoke function | `YOUR_TEAM_ID`, `YOUR_KEY_ID`, `brownk1.MovieCollection`, `YOUR_SIGN_IN_WITH_APPLE_PRIVATE_KEY` |

Get a free TMDB token at [themoviedb.org › Settings › API](https://www.themoviedb.org/settings/api). Values that still start with `YOUR_` are ignored, so the example file is safe to bundle.

## Features

**Your shelf**
- A poster grid of everything you have (TMDB posters, or your own photo): physical (DVD, Blu-ray, VHS, or other), digital, or streaming, with the service it's on.
- One search box across title, director, cast, genre, year, tags, your notes, and the overview, with suggestion tokens and All / Not watched / Watched scopes.
- **Browse** by title (A to Z with a letter index), genre, actor, or tag.
- Filters for format, service, film rating, location, tags, family, and your own custom fields; sort A to Z, by last watched, recently added, your rating, or a custom field.

**Adding and editing titles**
- **Scan barcodes:** point the camera at the barcode on each case (looked up on UPCitemdb). A pop-up shows the movie with Add or Cancel, then the camera is ready for the next case.
- **Import** a spreadsheet (CSV) or a Letterboxd export, or **type it in** with catalog autofill.
- **Edit** everything: title, type, year, runtime, director, cast, genres, overview, notes, film rating, format, location, tags, custom fields, and your review.

**For each title**
- **Watched:** a one-tap check-off for you and each family member, plus a watch history with dates and notes.
- **Reviews:** half-star ratings and notes. **Notes:** your own, like "Signed copy".
- **Tags:** your own, in theme colors. Add them from a title, or open a tag to add and remove its titles.
- **Lists**, **loans** (with due-date reminders), **custom fields**, trailer and IMDb links.

**Tonight** filters by mood, genre, runtime, format, tags, film rating, and who's watching, then picks one.

**Friends** (optional): Sign in with Apple, a @handle, two-way friend requests, a feed of friends' reviews and watches, Friends-only or Public, and report, block, and delete account.

**iPhone and iPad:** on iPad the app is a split view (sidebar, shelf, and the picked title side by side). Narrow windows (Split View, Slide Over) switch to the phone layout. Light and dark mode, Dynamic Type, and VoiceOver are supported, and every text color meets WCAG AA contrast.

## Project structure

```
MovieCollection/
  Models/         SwiftData models (versioned schema) and value types
  Services/       Store, catalog and TMDB client, importers and exporter, CSV parsing
  ViewModels/     @Observable view models, one per screen, plus the app-wide AppViewModel
  Views/          SwiftUI screens by area (Shelf, Browse, Tonight, Add, Detail, Lists, Profile, SignIn)
    Components/   Shared building blocks: posters, tags, chips, star picker, family avatars
  Navigation/     Tab shell (iPad split view), per-tab navigation router
  Theme/          Colors (five brand colors plus derived tokens) and fonts
  Resources/      Fonts, sample CSVs, and (optionally) Secrets.plist
  moviedatasettest/  The bundled 200-movie catalog
MovieCollectionTests/    Unit tests (Swift Testing)
MovieCollectionUITests/  UI tests (XCUIAutomation)
docs/                    Support page and privacy policy (GitHub Pages)
supabase/                Sign in with Apple revoke function (server-side only)
```

### Architecture notes

- **MVVM.** Views stay thin, and each screen's state and logic lives in its view model. `AppViewModel` is the one place that changes saved data. It saves through `CollectionStore`, then refreshes, so every screen updates.
- **Versioned data.** SwiftData models are versioned (`SchemaV1` to `SchemaV8`) with a `SchemaMigrationPlan`, so updates upgrade an existing shelf instead of losing it. Version 7 added movie notes and made the models iCloud-ready. See `Models/SchemaVersions.swift`.
- **iCloud sync.** `CollectionStore.makeAppContainer` opens the store with the private CloudKit database, falling back to on-device only. `CollectionStore+Sync` merges duplicate starter lists, tags, and locations made on two devices.
- **Swift concurrency.** Default MainActor isolation, async/await for network and CloudKit, and `@concurrent` work for loading the catalog and reading barcodes in photos.

## Docs

- [PROJECT2.md](PROJECT2.md): the Project 2 rubric and how each item is met.
- [SPEC.md](SPEC.md), [DATA_DESIGN.md](DATA_DESIGN.md), and [ROADMAP.md](ROADMAP.md): the spec, data design, and milestones.
- [TESTFLIGHT.md](TESTFLIGHT.md): getting a build onto TestFlight, and setting up CloudKit.

## Privacy

Your shelf stays on your device and in your own private iCloud. Movie search text goes to TMDB, and scanned barcode numbers go to UPCitemdb. Read the [privacy policy](docs/privacy.md).

## Credits

- Movie data and posters from [The Movie Database (TMDB)](https://www.themoviedb.org). This product uses the TMDB API but is not endorsed or certified by TMDB. The bundled catalog (`MovieCollection/moviedatasettest/movies_200.csv`) was built from TMDB data.
- Where-to-buy data from [JustWatch](https://www.justwatch.com), through TMDB.
- Barcode lookups by [UPCitemdb](https://www.upcitemdb.com) (free trial API).
- Fonts: [Caprasimo](https://fonts.google.com/specimen/Caprasimo) and [Figtree](https://fonts.google.com/specimen/Figtree), under the SIL Open Font License (see `MovieCollection/Resources/Fonts`).
- App icon artwork: `ICON_CREDIT` (who made it, or its source and license).
- Visual design ("Organic" design files): `DESIGN_CREDIT`.
- Apple's documentation and sample code for SwiftUI, SwiftData, CloudKit, VisionKit, and Sign in with Apple.
- Built with help from Claude Code (Anthropic), an AI coding assistant, used for planning, code, tests, and docs.
