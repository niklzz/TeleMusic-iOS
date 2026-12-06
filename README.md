# TeleMusic for iOS (alpha)

> **Alpha build.** This is an early version: expect bugs and missing features. YouTube,
> Spotify, widgets and backup from the Android app aren't here yet.

Music player that uses your Telegram chats and channels as the library.
Swift + SwiftUI, iOS 16 or newer.

## What's in the alpha

**Telegram**
- Sign in with your own API ID and hash (free at my.telegram.org), then phone number, code, 2FA password and login email
- Pick the chats, channels and Saved Messages to sync; audio messages and audio files sent as documents go into the library
- Sync runs at launch and from Settings; later syncs only read what's new
- Unticking a chat removes its songs from the library and playlists

**Library**
- One list like the Android app: Songs, Liked Songs, Telegram, Downloads and your playlists
- Filters along the top, sort by Default, Recently added, Alphabetical or Creator, list or 3-column grid
- Hold an item to Play, Shuffle, Add to Queue, Pin to Top, Rename or Delete; pinned items come first
- Songs page with search, sorting and swipe actions; a Search tab for songs and playlists
- Playlists on the phone: create, rename, delete, add songs, remove songs
- Library and playlist pages take their colour from the artwork

**Playing**
- Plays while it downloads from Telegram; FLAC and unusual formats download fully first
- Download songs to play offline; remove one or all downloads from Settings
- Telegram's cache of played songs is kept under 1 GB
- Mini player in the floating dock, full player with scrubber, volume, AirPlay, shuffle, repeat and the queue
- Lock screen and Control Center controls, background audio, resumes after calls
- Songs deleted from their chat are skipped

**Lyrics and artwork**
- **Settings → Privacy** controls online artwork and lyrics separately. Both start off.
- Online lyrics come from LRCLIB when you open the lyrics screen. Tap a synced line to jump to it.
- Online artwork sends song titles and artists to iTunes and then Deezer. Failed lookups are retried later.

**Session storage**
- The Telegram database key stays in this device's Keychain. TeleMusic checks backup exclusion before opening the session folder and requires working Keychain access.
- An existing signed-in session is rekeyed on first launch after the update. If a previously unfinished sign-in used the old storage, sign in again when prompted.

## Not in the alpha yet

From the Android app:
- YouTube Music: Home, Discover, sign-in, playlists, likes and sync
- Artists and Albums in the Library (they come with YouTube)
- Spotify import
- Backup and restore to Telegram
- Edit Info (song names and artwork)
- Animated covers
- Lyrics word-by-word motion, lyrics translation and sharing
- Sleep timer, song info sheet
- FLAC quality upgrade, DAC and audio output settings
- Importing music files from the phone
- Telegram proxy and DNS settings
- Widgets, CarPlay, app icons, light theme and font choice

Known limits:
- Not built or tested on an iPhone yet; the first builds may need fixes
- OGG, Opus and WMA files are skipped (iOS can't play them)
- The 1 GB cache limit is fixed for now
- With a free Apple ID the app must be re-signed every 7 days

## Build the IPA (no Mac needed)

The Xcode project is generated from `project.yml` with XcodeGen, and GitHub Actions builds it on a Mac runner. TDLib and OpenSSL are built from pinned source archives. CI checks the framework hashes and verifies the linked versions in the app before packaging the IPA.

1. Push this repo to GitHub.
2. On GitHub open **Actions → Build unsigned IPA (alpha) → Run workflow**.
   (Pushing a tag like `v0.1.0-alpha` also starts it.)
3. Wait for it to finish (the first run compiles TDLib and OpenSSL), open the run, and download **TeleMusic-alpha-ipa** from Artifacts. The archive contains `TeleMusic-alpha.ipa` and its SHA-256 checksum.

If the build fails, the **build-log** artifact has the full Xcode log.

On a Mac you can build it yourself:

```sh
brew install cmake ninja gperf xcodegen
scripts/build-tdlib.sh
xcodegen generate
open TeleMusic.xcodeproj
```

`scripts/build-tdlib.sh --device-only` skips the simulator slice. To verify a built executable, pass it to `scripts/build-tdlib.sh --verify`.

## Install on the iPhone

The IPA is unsigned, so a sideloading tool signs it with your Apple ID:

- **Sideloadly** (Windows): connect the iPhone by cable, drag `TeleMusic-alpha.ipa` in, enter your Apple ID, Start.
- **AltStore** (AltServer on Windows): open AltStore on the iPhone → My Apps → + → pick `TeleMusic-alpha.ipa`.

Then on the iPhone: Settings → General → VPN & Device Management → trust your Apple ID.
On iOS 16 and newer also turn on Settings → Privacy & Security → Developer Mode.

With a free Apple ID the app has to be re-signed every 7 days (AltStore does this by itself while AltServer runs).

## Project layout

- `TeleMusic/Telegram` – TDLib JSON client, sign-in state, chat and audio requests
- `TeleMusic/Library` – SQLite library: songs, playlists, liked, synced chats, downloads
- `TeleMusic/Player` – AVPlayer queue, Now Playing and remote controls, streaming from Telegram
- `TeleMusic/Metadata` – artwork and lyrics lookups, image cache and artwork colours
- `TeleMusic/UI` – SwiftUI screens

## License

GPL-3.0, the same as the Android app. See [LICENSE](LICENSE).
