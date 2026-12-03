# Movie Library on TV — Plan

**Status:** Plan only, December 2, 2026. Nothing here is built yet.
**Related:** [ROADMAP.md](ROADMAP.md) (Milestone 14), [SPEC.md](SPEC.md), [DATA_DESIGN.md](DATA_DESIGN.md)

Effort is a rough guess: **S** is a day or less, **M** is a few days, **L** is a week or more.

---

## 1. What the TV app is

The TV app is only **Tonight**, made for the couch. You sit down, pick who's watching and what you're in the mood for, and the TV helps you choose something from your own shelf. Then **Watch this** gets you watching:

- **Streaming or Digital:** it opens the app the movie is on (Netflix, Max, Apple TV, Plex, and so on).
- **DVD:** it shows where the disc is ("Living room cabinet"), or who borrowed it.
- **Either way,** it logs a watch for you and the people watching, the same as tapping Watched on the phone.

**What the TV app doesn't do:** add titles, edit details, write reviews, manage family, or Friends. All of that stays on the phone. The TV reads your shelf and writes only one thing: "we watched this".

---

## 2. Which TVs, in what order

| Order | Platform | How it's built | Why this order |
|---|---|---|---|
| **1** | **Apple TV** (tvOS) | SwiftUI, in this Xcode project, sharing code with the iPhone app | Same language and frameworks, same Apple Account and iCloud, and the most code reuse. |
| **2** | **Google TV / Android TV**, and **Amazon Fire TV** | One Android app (Kotlin, Jetpack Compose for TV). Fire TV runs Android apps with small changes. | One codebase covers most non-Apple smart TVs and streaming sticks. |
| **3** | **Samsung** (Tizen) and **LG** (webOS) | One web app (HTML/JS) packaged for each store | Both run web apps, so one build covers two big TV brands. |
| **Maybe** | **Roku** | BrightScript and SceneGraph, Roku's own language | A separate codebase with little shared. Worth it only if testers ask for it. |

**Recommendation:** build Apple TV first and ship it to TestFlight. Before starting phase 2, decide how much demand there is for other TVs.

---

## 3. The big question: how the TV gets your shelf

Today your shelf lives **only on your phone** (SwiftData, set to never sync to iCloud). The TV needs a copy, and the phone needs to hear about watches logged on the TV.

### The plan: a "Tonight snapshot"

Rather than syncing the whole database, the phone publishes a small, read-only **snapshot** of what Tonight needs. It updates a couple of seconds after any shelf change, the same way Friends publishing works today.

| In the snapshot | Not in it |
|---|---|
| Each title: name, year, runtime, genres, film rating, poster, format, service, where the disc is or who has it, your star rating, whether you've reviewed it, watch count and last watched, tags | Review text, notes on watches |
| Family members: name, age, color, and what each has seen and rated (so **Who's watching?** works) | Anything about Friends |
| Locations and tags (for filters and the DVD screen) | Purchase info, "Own it instead" |

It's a single JSON file of a few hundred KB, even for a big collection.

Watches go the other way as small **"pending watch"** records: title, date, and who watched. The phone turns each one into a real `WatchEvent` the next time it opens or wakes, then deletes it. Each record has a unique ID, so it's never counted twice.

### Where the snapshot lives

| Option | Good | Watch out for |
|---|---|---|
| **A. iCloud (CloudKit), in your private database** | Free, no server to run, Apple handles security. Fits Apple TV perfectly and uses the same CloudKit code as Friends. | Only works natively on Apple devices. Other TVs would need you to sign in to your Apple Account on the TV through CloudKit's web API, which is clunky. |
| **B. An encrypted relay on Supabase** | Works on every TV. With end-to-end encryption, Supabase only ever stores scrambled data it can't read. | A real backend holding user data, even if encrypted. More to build: key exchange, storage rules, and cleaning up old data. |
| **C. Phone-to-TV over the home network** (Bonjour) | No cloud at all. | Only works while your phone is home and the app is open. Easy to break. **Not recommended** except as a later offline extra. |

**Recommendation:**
- **Apple TV: Option A (CloudKit).** No new server, and it builds on the Friends sharing code already written.
- **Other TVs: Option B (encrypted relay),** decided when phase 2 starts. If it's built, Apple TV could move onto it too, so there's one system. That's a choice to make then, not now.

---

## 4. Signing in from the phone

You never type a password on the TV. The TV shows a code, and the phone approves it.

### Apple TV

1. **First launch on the TV:** "Open Movie Library on your iPhone, then go to Settings › TV › Add a TV." The screen shows a **QR code** and a short code like **K7P-4QX**.
2. **On the phone:** **Settings › TV › Add a TV** opens the camera to scan the QR code, or you type the code.
3. **What happens behind the scenes:**
   - **If the Apple TV uses the same Apple Account as your phone,** it can already read your private iCloud. The code just confirms it's yours, and you're done.
   - **If it uses a different Apple Account** (common with a family Apple TV), the phone shares a private **"TV" zone** with that TV's iCloud user. This is the same `CKShare` approach Friends uses, but with permission to add pending watches. The TV accepts the share and is linked.
   - Codes expire after 10 minutes and work once.
4. **The phone lists your TVs** under Settings › TV, each with **Remove** (which takes away its access right away).

### Other TVs (phase 2)

Same steps on screen, with the encrypted relay underneath. The QR code carries the TV's public key. The phone encrypts the snapshot so only that TV can read it, and the TV encrypts pending watches so only your phone can read them. Supabase only sees scrambled data and a pairing ID.

### Who is "you" on the TV

The TV acts for the phone's signed-in user. **Who's watching?** adds family members as viewers on the logged watch, exactly like the phone's "Who was there?".

---

## 5. Screens on the TV

Designed for a remote and a TV across the room: big type, big targets, one thing in focus at a time, and the app's colors and fonts.

1. **Who's watching?** Large avatar tiles for you and your family. Pick one or more, then **Next**. Remembered for next time.
2. **Filters.** One row each for mood, genre, runtime, format (DVD, Digital, Streaming), film rating, **Seen it?**, your rating, and tags. The same rules as the phone's Tonight, including the age-based rating suggestion for the youngest viewer. There's a live count of how many match, plus **Clear**.
3. **Matches.** A poster grid of every title that fits, plus **Pick one for me**, which spins and lands on one.
4. **Movie card (read-only).** Poster, title, year, runtime, film rating, genres, overview, your stars, and family "seen by", plus how you have it: "Netflix", "Digital on Apple TV", or "DVD · Living room cabinet". Buttons: **Watch this**, **Watch trailer**, and **Pick another**.
5. **Watch this.**
   - **Streaming or Digital:** "Opening Netflix…", then it opens the app (see section 6).
   - **DVD:** a full-screen card: **"Grab it from: Living room cabinet."** If it's loaned out: "Sam has it (due Nov 23)", with **Pick another**.
   - **Then, either way:** the watch is logged with **Undo** for 10 seconds, so a mistaken tap doesn't count.
6. **Apple TV extras (later):** a Top Shelf row of "Tonight's picks", and Siri ("Pick a comedy in Movie Library") through App Intents.

---

## 6. Opening the streaming app

This is the trickiest part on every TV platform.

- **What works now:** opening the provider's **app**, ideally on its search page with the title filled in. TMDB tells us which service a title is on but **not the exact link** to that title inside Netflix or Max.
  - **Apple TV:** open each service's universal link or app URL. The list of services is the app's `StreamingService` list (Plex, Prime, Netflix, Hulu, Max, Disney+, Apple TV, Paramount+, Peacock, Movies Anywhere, Fandango at Home, YouTube). If a service can't take a search, open its home screen and show "Search for *Inception*" on the TV so you know what to look for.
  - **Android/Google TV:** a launch intent for the provider's package, or Google TV's own "watch" deep links where they exist.
  - **Samsung, LG, Roku:** launch the provider app by its store ID. Roku can jump straight to a title only with that service's content ID.
- **Exact "play this movie" links (later):** a paid data service with per-title deep links for each platform, such as **Watchmode** or the **JustWatch partner API** (check which TV platforms each covers). Worth trying once there are TV users. It also improves the phone's "Own it instead".
- **Apple TV app and Movies Anywhere purchases** open the Apple TV app's page for the title, which usually works well on tvOS.

---

## 7. Shared code

- **A `RewindCore` Swift package** (new) holding what both the iPhone and Apple TV apps need: the Tonight filter rules (moved out of `TonightViewModel`), moods from genres, film ratings and age limits, the snapshot format (`Codable` structs, not SwiftData), and date and runtime formatting. The phone app imports it too, so Tonight behaves exactly the same on both.
- **For Android and web TVs:** a written **snapshot format** (JSON) and a set of shared test cases (a snapshot plus filters, and the expected matches) that every version must pass. That keeps the Kotlin and JavaScript versions matching the Swift rules.

---

## 8. Phone app changes

- **Settings › TV:** Add a TV (scan or code), the list of linked TVs with Remove, and an **Include family on TV** switch (on by default; turning it off hides "Who's watching?" on the TV).
- **Snapshot publishing:** after shelf changes, like Friends publishing. It respects the family switch.
- **Importing TV watches:** when the app opens or wakes, it turns pending watches into real ones. A CloudKit subscription can wake the phone in the background when the TV logs a watch.
- **Privacy policy:** a TV section saying what's in the snapshot, that it's stored in your own iCloud (or encrypted on the relay for other TVs), and how to remove a TV.

---

## 9. Milestones

| Milestone | What's in it | Effort |
|---|---|---|
| **T1. Shared core** | Move the Tonight rules into `RewindCore`, define the snapshot format, and add tests that the phone's Tonight results don't change | M |
| **T2. Phone side** | Settings › TV, snapshot publishing to CloudKit, pairing (same and different Apple Account), and importing pending watches | M–L |
| **T3. Apple TV app** | A tvOS target in this project: pairing screen, Who's watching, filters, matches, Pick one for me, and the movie card | L |
| **T4. Watch this** | Opening streaming apps, the DVD location screen, logging the watch with Undo | M |
| **T5. Apple TV beta** | tvOS TestFlight, the App Store listing in the same app record (universal purchase), and the Top Shelf extension | S–M |
| **T6. Google TV, Android TV, Fire TV** | Decide on and build the encrypted relay, then the Android TV app (Compose for TV) and Fire TV changes | L |
| **T7. Samsung and LG** | One web TV app packaged for Tizen and webOS | L |
| **Maybe** | Roku, exact deep links (Watchmode or JustWatch), Siri and Top Shelf picks | — |

**Before T1:** Milestones 8 to 13 on the phone should be done, especially **posters** (the TV is mostly posters) and **testing** (T1 moves code that Tonight depends on).

---

## 10. Risks

| Risk | What to do |
|---|---|
| Streaming apps don't take links to exact titles | Ship with "open the app, search for it", and consider a paid deep-link service later |
| A shared family Apple TV uses a different Apple Account | The pairing flow shares a TV zone with that account (section 4) |
| The phone hasn't opened since the TV logged a watch | A background CloudKit subscription wakes it. Until then, the TV shows the watch as pending |
| Snapshot gets out of date | It republishes on every shelf change. The TV shows "Updated 2 hours ago" if it's old |
| Family data on the TV | Only in your own iCloud, or encrypted on the relay, with an off switch |
| Another platform's app store review | Each store has its own rules and review. Budget time for each |

---

## 11. Open questions

1. Should **Watch this** always log a watch (with Undo), or ask "Did you watch it?" afterward?
2. For DVDs, log the watch right away when the location is shown, or only after **Start watching**?
3. Should more than one phone (two parents) be able to link the same TV? This plan assumes one shelf per TV; a "household" shared between phones would be a bigger change.
4. Which non-Apple TV matters most for your testers: Google TV, Fire TV, Samsung, LG, or Roku?
5. Is a paid deep-link service worth it for exact "play this movie" links? Check current pricing and which TV platforms each one covers before deciding.
