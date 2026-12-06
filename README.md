# TeleMusic for iOS (alpha)

> **Alpha build.** This is an early version: expect bugs and missing features. YouTube,
> Spotify, widgets and backup from the Android app aren't here yet.

Music player that uses your Telegram chats and channels as the library.
Swift + SwiftUI, iOS 16 or newer.

## What's in the alpha

- Telegram sign-in with your own API ID and hash (from my.telegram.org), then phone number, code and 2FA password
- Pick the chats and channels to sync; their audio (and audio files sent as documents) goes into the library
- Songs list with search and sorting, Search tab, Recently Added
- Playlists on the phone, Liked Songs, Downloaded
- Plays while it downloads from Telegram (FLAC downloads first), or plays downloaded songs offline
- Mini player in the floating dock, full player, lock screen and Control Center controls, background audio
- Synced lyrics from LRCLIB, artwork from iTunes and Deezer
- Library, playlist and player pages take their colour from the artwork

## Build the IPA (no Mac needed)

The Xcode project is generated from `project.yml` with XcodeGen, and GitHub Actions builds it on a Mac runner.

1. Push this repo to GitHub (a private repo is fine).
2. On GitHub open **Actions → Build unsigned IPA (alpha) → Run workflow**.
   (Pushing a tag like `v0.1.0-alpha` also starts it.)
3. Wait for it to finish (the first run takes longer: TDLib is a ~300 MB download), open the run, and download **TeleMusic-alpha-ipa** from Artifacts. Unzip it to get `TeleMusic-alpha.ipa`.

If the build fails, the **build-log** artifact has the full Xcode log.

On a Mac you can build it yourself:

```
brew install xcodegen
xcodegen generate
open TeleMusic.xcodeproj
```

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
