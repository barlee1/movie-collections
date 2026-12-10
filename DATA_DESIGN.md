# Movie Library — Data Design

Movie Library stores its data on the device with **SwiftData** (current schema: `SchemaV8`). Version 8 adds `OwnedTitle.physicalMediaName` ("DVD", "Blu-ray", "VHS", or "Other", read through the `physicalMedia` enum), saved as text because SwiftData can't fill a new enum column during migration; older physical copies become DVDs. Version 7 adds `OwnedTitle.notes` and makes the models iCloud-ready: every attribute has a default, and every to-many relationship is stored optional (for example `storedTags: [Tag]?`, renamed with `originalName` from `tags`) behind a non-optional computed property with the old name. The shelf syncs to each person's private CloudKit database. Version 6 adds `WatchEvent.includesYou` (default `true`): a watch logged for a family member alone has it set to `false`, so it counts toward their history but not yours.
The user's profile and settings are saved in **UserDefaults**. The optional Friends feature
keeps accounts, friendships, and shared items in **CloudKit's public database** (see
[Friends data in CloudKit](#friends-data-in-cloudkit)). Catalog movies come from the
bundled `movies_200.csv` or the TMDB API and are read-only. They only get saved once the
user adds one to their shelf as an `OwnedTitle`.

## Entity-Relationship Diagram

```mermaid
erDiagram
    USER_PROFILE ||--o{ STREAMING_SERVICE : "subscribes to"
    MOVIE |o--o{ OWNED_TITLE : "autofills (catalogID)"

    OWNED_TITLE ||--o| REVIEW : "has"
    OWNED_TITLE ||--o{ WATCH_EVENT : "logged as"
    OWNED_TITLE }o--o| STORAGE_LOCATION : "kept in"
    OWNED_TITLE }o--o{ TAG : "labeled with"
    OWNED_TITLE ||--o{ FAMILY_RATING : "rated by family"

    FAMILY_MEMBER ||--o{ FAMILY_RATING : "gives"
    FAMILY_MEMBER }o--o{ WATCH_EVENT : "watched in"

    MOVIE_LIST ||--o{ LIST_ENTRY : "holds"
    OWNED_TITLE |o--o{ LIST_ENTRY : "listed as (or a snapshot)"
    CUSTOM_FIELD ||--o{ CUSTOM_FIELD_VALUE : "has"
    OWNED_TITLE ||--o{ CUSTOM_FIELD_VALUE : "has"

    USER_PROFILE {
        string name
        data photoData "optional"
        string photoAssetName "optional"
        enum[] subscriptions "StreamingService"
        bool isGuest
    }

    MOVIE {
        int id PK "TMDB ID"
        string imdbID "optional"
        string title
        string[] genres
        string overview
        int year "optional"
        int runtime "minutes, optional"
        string director
        string[] cast
        enum filmRating "optional"
    }

    OWNED_TITLE {
        int catalogID FK "TMDB ID, optional"
        string title
        enum kind "Movie / TV Show"
        string[] genres
        string overview
        int year "optional"
        int runtime "optional"
        string director
        string[] cast
        enum filmRating "G...TV-MA, optional"
        string imdbID "optional"
        enum format "DVD / Digital / Streaming"
        enum service "StreamingService, optional"
        date dateAdded
        date legacyLastWatched "optional"
        string loanedTo "optional"
        date loanedOn "optional"
        date loanDueOn "optional"
        uuid locationBeforeLoanID "optional"
        string posterPath "TMDB, optional; empty = none"
        data customPoster "your own, stored outside the database"
    }

    MOVIE_LIST {
        uuid id PK
        string name
        string emoji "optional"
        int colorIndex
        int sortOrder
        date dateCreated
    }

    LIST_ENTRY {
        uuid id PK
        int sortOrder
        string note
        date dateAdded
        int catalogID "snapshot, optional"
        string title "snapshot"
        int year "snapshot, optional"
        string posterPath "snapshot, optional"
    }

    CUSTOM_FIELD {
        uuid id PK
        string name
        enum kind "Text / Number / Yes-No / Date / Choice"
        string[] options "Choice only"
        int sortOrder
    }

    CUSTOM_FIELD_VALUE {
        string text "Text and Choice"
        double number "optional"
        bool flag "optional"
        date date "optional"
    }

    REVIEW {
        double rating "0.5-5, half stars"
        string text
        date date
    }

    WATCH_EVENT {
        date date
        string note
    }

    STORAGE_LOCATION {
        uuid id PK
        string name
        int sortOrder
        enum role "shelf / loanedOut, optional"
    }

    TAG {
        uuid id PK
        string name
        int colorIndex
    }

    FAMILY_MEMBER {
        uuid id PK
        string name
        int age "optional"
        int colorIndex
        int sortOrder
    }

    FAMILY_RATING {
        double rating "optional"
        bool markedSeen
    }
```

## Entities

| Entity | Stored in | Purpose |
| --- | --- | --- |
| `OwnedTitle` | SwiftData | A movie or show in the user's collection. This is the central entity. |
| `Review` | SwiftData | The user's own star rating and written review of a title. |
| `WatchEvent` | SwiftData | One viewing of a title, with an optional note and who watched it. |
| `StorageLocation` | SwiftData | Where a physical copy lives, like a shelf, a bin, or "Loaned out". |
| `Tag` | SwiftData | A label the user creates, such as "Halloween" or "Kids' night". |
| `FamilyMember` | SwiftData | A person in the household. Their age sets which content ratings are suggested for them. |
| `FamilyRating` | SwiftData | Join entity holding one family member's rating or "seen" mark for one title. |
| `MovieList` | SwiftData | One of the user's lists. Everyone starts with "Want to watch" and "Watched". |
| `ListEntry` | SwiftData | A movie on a list, with a note. Links to a shelf title, or keeps a snapshot (TMDB ID, title, year, poster) for a movie that isn't on the shelf. |
| `CustomField` | SwiftData | Something the user tracks across every title, like "Region" (Choice) or "Steelbook" (Yes/No). |
| `CustomFieldValue` | SwiftData | One title's value for one custom field. |
| `UserProfile` | UserDefaults | The signed-in user (or guest) and their streaming subscriptions. |
| `Movie` | CSV / TMDB (read-only) | A catalog entry used to fill in the "Add title" form. |

## Relationships

| Relationship | Cardinality | Delete rule |
| --- | --- | --- |
| OwnedTitle → Review | 1 to 0..1 | Cascade (deleting a title deletes its review) |
| OwnedTitle → WatchEvent | 1 to many | Cascade |
| OwnedTitle → FamilyRating | 1 to many | Cascade |
| StorageLocation → OwnedTitle | 1 to many | Nullify (deleting a location leaves the titles in place) |
| Tag ↔ OwnedTitle | many to many | Nullify |
| FamilyMember → FamilyRating | 1 to many | Cascade |
| FamilyMember ↔ WatchEvent | many to many | Nullify |
| MovieList → ListEntry | 1 to many | Cascade |
| OwnedTitle → ListEntry | 0..1 to many | Nullify (the entry keeps its snapshot) |
| CustomField → CustomFieldValue | 1 to many | Cascade |
| OwnedTitle → CustomFieldValue | 1 to many | Cascade |
| Movie → OwnedTitle | 0..1 to many, by `catalogID` | None (only a reference, not a stored relationship) |

## Enumerations (stored as values)

- **MediaFormat**: DVD, Digital, Streaming
- **TitleKind**: Movie, TV Show
- **FilmRating**: G, PG, PG-13, R, NC-17, TV-Y, TV-G, TV-PG, TV-14, TV-MA, NR
- **StreamingService**: Plex, Amazon Prime, Netflix, Hulu, Max, Disney+, Apple TV, Paramount+, Peacock, Movies Anywhere, Fandango at Home, YouTube
- **BuiltInLocation**: shelf, loanedOut
- **Mood** (worked out from genres, not stored): Feel-good, Laugh out loud, Edge of seat, Cozy

## Design Notes

- `OwnedTitle` copies the catalog details instead of linking to `Movie`. That way a title
  still works when it's offline, when it was typed in by hand, or when it's no longer in the catalog.
- `FamilyRating` is a join entity rather than a plain many-to-many, because each pairing
  stores its own data (`rating`, `markedSeen`).
- Loans are tracked on `OwnedTitle` (`loanedTo`, `loanedOn`, `loanDueOn`). The title also
  moves to the built-in "Loaned out" location. `locationBeforeLoanID` remembers where to put it back.
- `legacyLastWatched` keeps watch dates from SchemaV1 after the move to `WatchEvent`.
- The sample `FriendReview` data is gone. Friends now uses the CloudKit records below.

## Friends data in CloudKit

Friends data lives in two places in CloudKit:

- **The public database** holds `ACCOUNT`, `HANDLE`, and `FRIEND_LINK`, which people need in order to
  find each other and send requests. Anyone using the app can read these records, but only the person
  who created a record can change it. So each person writes only their own records. A friendship is
  made of two `FRIEND_LINK` records, one in each direction.
- **Each person's private database** has a `Shared` zone holding their `ACTIVITY` records. A zone-wide
  `SHARE` (a `CKShare` with no public access) lists exactly their current friends as read-only
  participants. iCloud blocks everyone else. Friends read the zone from their shared database.

```mermaid
erDiagram
    ACCOUNT ||--|| HANDLE : "claims"
    ACCOUNT ||--o{ FRIEND_LINK : "owns (owner)"
    ACCOUNT ||--o{ FRIEND_LINK : "is linked to (other)"
    ACCOUNT ||--|| SHARE : "owns (private zone)"
    SHARE ||--o{ ACTIVITY : "shares with friends"
    ACCOUNT ||--o{ SHARE : "participant in friends' shares"
    OWNED_TITLE ||--o{ ACTIVITY : "published as"

    ACCOUNT {
        string recordName PK "Account_<iCloud user>"
        string handle
        string displayName
        int isPublic "0 = Friends only (default)"
        int sharesReviews
        int sharesShelf
        int sharesWatchActivity
        string shareURL "link to their SHARE; only participants can open it"
    }

    SHARE {
        string recordName PK "cloudkit.zoneshare, in the private Shared zone"
        enum publicPermission "none"
        list participants "current friends, read-only"
    }

    HANDLE {
        string recordName PK "Handle_<handle>, unique"
        string account FK
    }

    FRIEND_LINK {
        string recordName PK "Link_<owner>_<other>"
        string owner FK "queryable"
        string other FK "queryable"
        enum state "friend / declined / removed / blocked"
        date date
    }

    ACTIVITY {
        string recordName PK "Act_<hash>"
        string itemID "stable per item"
        string owner FK
        enum kind "review / watch / shelf"
        string title
        int year "optional"
        date date
        double rating "reviews only"
        string text "review text or watch note"
        enum format "shelf only"
    }
```

| Rule | How it works |
| --- | --- |
| Unique handles | Each handle is its own `Handle` record, named after the handle. Saving one that already exists fails. |
| Friends | Two people are friends when both have a `FRIEND_LINK` to each other in the `friend` state. |
| Requests | A request is my `friend` link to you when you have no link back to me. Accepting means you add your own `friend` link. Declining, removing, and blocking each set the person's own link to that state. |
| Sharing | `ACTIVITY` is rebuilt from the shelf after every change, following the sharing switches. Only changed records are sent, and items that are no longer shared are deleted. |
| Who can read it | On every refresh, the `SHARE` participants are set to exactly the current friends. Removing or blocking someone takes their access away. Each phone accepts its friends' shares. |
| Deleting | Deleting the private `Shared` zone removes the share and every `ACTIVITY` record. The public records are deleted too, and Sign in with Apple is revoked through the Supabase function. |
| Never shared | `FAMILY_MEMBER`, `FAMILY_RATING`, `WatchEvent.viewers`, `STORAGE_LOCATION`, loans, `TAG`, streaming services, and the profile photo. |
| On the phone only | The Sign in with Apple user ID is kept in UserDefaults. |
