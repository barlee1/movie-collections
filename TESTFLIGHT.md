# Getting Movie Library onto TestFlight

Everything in the code is ready. These steps need your Apple account, so they're yours to do, roughly in this order.

**Already done (Dec 2026):** developer account and team, TMDB key, feedback email, and the privacy policy at `https://barlee1.github.io/movie-collections/docs/privacy.html`. Merge the latest pull request to `main` so the live policy includes the barcode lookup line. Next up: section 4 (create the app), section 5 (upload), and section 6 (invite testers). Friends can wait for a later build; see "Testing Friends with one iPhone" below.

## 1. One-time setup

1. **Join the Apple Developer Program** at developer.apple.com/programs ($99 a year). Approval can take a day or two.
2. **Sign in to Xcode** under Xcode › Settings › Accounts, using the same Apple Account.
3. **Pick your team.** Select the MovieCollection target, open Signing & Capabilities, and choose your team. Leave "Automatically manage signing" on. The bundle ID stays `brownk1.MovieCollection`.

### Set up Friends (iCloud and Sign in with Apple)

The code and capabilities are in place (`MovieCollection.entitlements` has Sign in with Apple and iCloud with CloudKit, container `iCloud.brownk1.MovieCollection`). After you pick your team:

1. **Check the capabilities.** In Signing & Capabilities you should see **Sign in with Apple** and **iCloud**, with CloudKit checked and `iCloud.brownk1.MovieCollection` ticked. If the container shows in red, press the refresh button under Containers so Xcode creates it.
2. **Make the records once.** Run the app on a simulator or iPhone that's signed in to iCloud. Open Profile › Friends, sign in with Apple, and pick a handle. Then send a request to a second test account, or invite yourself from another device, and accept it. This creates the record types in CloudKit's Development environment: Account, Handle, and FriendLink in the public database, and Activity in each person's private "Shared" zone.
3. **Add the indexes** in the [CloudKit Console](https://icloud.developer.apple.com) › your container › Development › Schema › Indexes. The Friends screen can't load friends or the feed until these exist:

   | Record type | Field | Index |
   | --- | --- | --- |
   | FriendLink | owner | Queryable |
   | FriendLink | other | Queryable |
   | Account, Handle, FriendLink | recordName | Queryable |

   Activity needs no indexes, since it's read zone by zone rather than searched.

4. **Deploy the schema to Production** (Schema › Deploy Schema Changes). **TestFlight and App Store builds use Production**, so Friends won't work for testers until this is done. Do it again whenever the record types change.
5. **Set the feedback email** (`AppInfo.feedbackEmail`). The **Report** buttons only appear once it's set, and App Review expects a working way to report content.
6. **Deploy the Sign in with Apple revoke function** (next section) and set `AppInfo.appleRevocationURL`.

### Deploy the Sign in with Apple revoke function

When someone deletes their friends account, Apple asks the app to revoke its Sign in with Apple access. That needs your Sign in with Apple private key, which can't be in the app, so a tiny function does it: `supabase/functions/revoke-apple-signin/index.ts`. It stores nothing; no database is needed.

1. **Make a Sign in with Apple key.** At developer.apple.com › Certificates, Identifiers & Profiles › Keys, add a key, tick **Sign in with Apple**, configure it with the `brownk1.MovieCollection` App ID, and download the `.p8` file (you can only download it once). Note the **Key ID** and your **Team ID** (top right of the page).
2. **Create a free Supabase project** at supabase.com and install the CLI (`brew install supabase/tap/supabase`). From the repo folder run `supabase login`, then `supabase link --project-ref <your project ref>`.
3. **Add the secrets** (keep the `.p8` file out of git):
   ```
   supabase secrets set APPLE_TEAM_ID=XXXXXXXXXX APPLE_KEY_ID=XXXXXXXXXX APPLE_CLIENT_ID=brownk1.MovieCollection
   supabase secrets set APPLE_PRIVATE_KEY="$(cat ~/Downloads/AuthKey_XXXXXXXXXX.p8)"
   ```
4. **Deploy:** `supabase functions deploy revoke-apple-signin --no-verify-jwt`. The `--no-verify-jwt` is needed because the app has no Supabase login; the one-time Apple code is what authorizes each call.
5. **Point the app at it:** set `AppInfo.appleRevocationURL` to `https://<project ref>.supabase.co/functions/v1/revoke-apple-signin`.
6. **Try it:** on a device, delete a test friends account. After you confirm with Apple, Movie Library should disappear from Settings › your name › Sign in with Apple.

Until the URL is set, deleting still removes everything from iCloud and tells the person how to turn off Sign in with Apple by hand.

## 2. Add the TMDB key

1. Create a free account at themoviedb.org. Under Settings › API, request an API key; "Developer" use is fine for a beta.
2. Copy `Secrets.example.plist` (in the project folder) to `MovieCollection/Resources/Secrets.plist`.
3. Paste the **API Read Access Token** into `TMDBReadAccessToken`.
4. Run the app and search for a movie that isn't in the built-in 200 to confirm it works.

`Secrets.plist` is git-ignored, so the key won't be committed. It is bundled inside the app, which is normal for TMDB keys. If the app will ever make money, ask TMDB for commercial approval first.

## 3. Publish the privacy policy and support page

App Store Connect needs a privacy policy URL before external testers can install the app.

1. Create a GitHub repository and push this project to it.
2. In the repository, open Settings › Pages and set the source to **Deploy from a branch**, branch `main`, folder `/docs`.
3. After a minute, the pages are live:
   - Support: `https://<your-username>.github.io/<repo-name>/`
   - Privacy: `https://<your-username>.github.io/<repo-name>/privacy`
4. In `MovieCollection/Models/AppInfo.swift`, set:
   - `privacyPolicyURL` to the privacy URL.
   - `feedbackEmail` to the address you want feedback sent to.

   Both links appear in Profile › About once they're set.

Any static host works if you'd rather not use GitHub; the pages are in `docs/`.

## 4. Create the app in App Store Connect

1. Go to appstoreconnect.apple.com › Apps › **+** › New App.
2. Fill in:
   - **Platform:** iOS
   - **Name:** Movie Library (it must be unique on the App Store; try a variation if it's taken)
   - **Primary language:** English (U.S.)
   - **Bundle ID:** `brownk1.MovieCollection`
   - **SKU:** anything, for example `movielibrary-001`
3. Under App Information, set the category to **Entertainment** and add the privacy policy URL.

## 5. Upload a build

1. In Xcode, set the run destination to **Any iOS Device (arm64)**.
2. Choose Product › Archive.
3. In the Organizer that opens, choose Distribute App › App Store Connect › Distribute.
4. After about 10–30 minutes of processing, the build appears under the app's TestFlight tab.

**Before every later upload**, raise the build number: target › General › Identity › Build, from 1 to 2, 3, and so on. App Store Connect rejects a repeated build number. Raise the version (1.0 → 1.1) only for bigger releases.

Export compliance is already answered in the app (`ITSAppUsesNonExemptEncryption = NO`), so it won't ask.

## 6. Invite testers

- **Internal testers** (up to 100 people on your App Store Connect team): Users and Access › add them, then TestFlight › Internal Testing › add them to a group. No review needed.
- **External testers** (up to 10,000 people): TestFlight › External Testing › create a group, add the build, and submit it for Beta App Review (usually about a day). You can then share a public link.

TestFlight builds expire after 90 days.

### Text for the TestFlight pages

**Beta App Description**

> Movie Library keeps track of the movies and shows you own on disc, own digitally, or stream. Add titles by scanning a case, importing a spreadsheet or Letterboxd export, or typing them in. Check off what you've watched, rate and review it, and let Tonight pick something that fits the mood. Everything is saved on your phone.

**What to Test**

> Thanks for trying Movie Library! The app starts with an empty shelf, so please use it with your own movies.
>
> - Add a few titles each way: scan the barcode on a DVD or Blu-ray case, type one in, or import a spreadsheet.
> - Open a title, check it off as watched, and rate it. Try it for a family member too.
> - Make a list and add a few movies to it.
> - Try the app in dark mode.
> - Flip through your shelf, and try search and filters.
> - Use Tonight to pick a movie.
> - Sign in from the Profile tab and set your streaming services.
>
> Anything confusing, broken, or missing? Take a screenshot and tap Share Beta Feedback.

**Feedback email:** the same address as `AppInfo.feedbackEmail`.

**Sign-in for review:** no account is needed. Tell the reviewer: "No login required; Profile › Sign in only asks for a name."

## iCloud sync (data version 7)

The shelf now syncs to each person's private iCloud database (same container as Friends). Before the next TestFlight build:

1. Run the app from Xcode on a device or simulator signed in to iCloud, and add a title. That creates the `CD_OwnedTitle` and other `CD_` record types in the **Development** environment (private database, zone `com.apple.coredata.cloudkit.zone`).
2. In the CloudKit Console, **Deploy Schema Changes** to Production. Testers' shelves won't sync until this is done (they still save on the device).
3. Raise the build number and upload.

If a simulator ever stops at launch with "unknown model version", it has data from an unreleased draft of the schema. Delete the app from that simulator; real testers upgrade from version 6 normally.

## Testing Friends with one iPhone

Friends needs two Apple Accounts, but not two iPhones:

1. **Second account on the Mac's Simulator.** Run the app from Xcode on an iPhone simulator. In the simulator's Settings app, sign in to iCloud with a second Apple Account (a family member's, or a new free one). Your iPhone, run from Xcode, is account one. Both talk to CloudKit's **Development** environment.
2. **Make the records and indexes.** On both, open Profile › Friends, sign in with Apple, and pick a handle. Send a request from one and accept it on the other. Then add the indexes and deploy the schema to Production (steps 2–4 under "Set up Friends").
3. **Then TestFlight.** TestFlight builds use **Production**, so after deploying the schema, invite a friend as a tester and add each other in the TestFlight build. (TestFlight itself can't create the record types; that has to happen from Xcode first.)

## 7. Check on a real iPhone first

The simulator can't test everything. On a real iPhone, check:

- Barcode scanning with the camera (a few real DVD and Blu-ray cases).
- Dark mode (Settings › Display & Brightness).
- The tab bar hiding while the keyboard is up.
- Picking a profile photo.
- TMDB search on cellular data and offline.
- Friends with two Apple Accounts (two devices, or a device and a simulator): sign in, send a request, accept it, and check each other's feed. Try Block, Remove, an invite link sent by Messages, and Delete friends account.

## Requirements to know

- The app requires **iOS 27** (the deployment target). Testers on older iOS versions can't install it. Lower `IPHONEOS_DEPLOYMENT_TARGET` if that's a problem; some newer APIs may then need availability checks.
- iPhone and iPad. It won't appear on Mac or Vision Pro. App Store Connect will ask for iPad screenshots (13-inch) as well as iPhone ones.
