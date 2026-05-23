# MinimalFy

MinimalFy is a native macOS Spotify Connect controller built with Swift, SwiftUI, and AppKit. It sits around the top display notch/menu bar area as a small Dynamic Island-style music controller.

MinimalFy does not stream audio. It controls Spotify playback through the Spotify Web API on the user's active Spotify device, such as the Spotify desktop app, phone app, browser player, or another Spotify Connect device.

## Features

- Native macOS 14+ app
- Floating notch-style island using AppKit `NSPanel`
- Compact black and white music display
- Hover expansion with timeline and playback controls
- Menu bar app, no normal Dock window
- Spotify Authorization Code with PKCE
- Local OAuth callback listener at `127.0.0.1:8888/callback`
- Secure token storage in macOS Keychain
- Automatic access token refresh

## Requirements

- macOS 14 or newer
- Xcode 15 or newer
- A Spotify account
- Spotify Premium for playback control on most Spotify Web API player endpoints
- An active Spotify device for playback commands

## Quick Start

1. Clone this repository.
2. Open `MinimalFy.xcodeproj` in Xcode.
3. Copy the example Spotify config:

```sh
cp MinimalFy/Config/SpotifyConfig.example.plist MinimalFy/Config/SpotifyConfig.local.plist
```

4. Open `MinimalFy/Config/SpotifyConfig.local.plist`.
5. Replace `PASTE_YOUR_SPOTIFY_CLIENT_ID_HERE` with your Spotify app Client ID.
6. Build and run the `MinimalFy` scheme in Xcode.
7. Click `Connect Spotify` in the island.
8. Approve the Spotify permissions in your browser.
9. Start playback in Spotify on any device, then use MinimalFy to control it.

Do not add a Spotify Client Secret. MinimalFy uses PKCE, so a client secret is not needed and should not be stored in the app.

## Spotify Developer Setup

Create a Spotify app at <https://developer.spotify.com/dashboard>.

Use these settings:

- API/SDK: `Web API`
- Redirect URI: `http://127.0.0.1:8888/callback`
- Authorization flow: Authorization Code with PKCE

Required scopes:

- `user-read-playback-state`
- `user-modify-playback-state`
- `user-read-currently-playing`
- `playlist-read-private`
- `playlist-read-collaborative`
- `user-read-private`

New Spotify apps may start in Development Mode. In that mode, only allowlisted users can fully use the app, and Spotify may return `403` for users who are not allowlisted.

## Config Files

This repository includes:

```text
MinimalFy/Config/SpotifyConfig.example.plist
```

Create this local file for your own Client ID:

```text
MinimalFy/Config/SpotifyConfig.local.plist
```

`SpotifyConfig.local.plist` is ignored by Git so your personal Spotify Client ID does not get pushed to a public repository. During the Xcode build, MinimalFy copies the local config into the app bundle as `SpotifyConfig.plist`. If the local file is missing, the app bundles the example file and shows a setup error when you try to connect.

## Running the App

On first launch, MinimalFy shows a compact login state. Click `Connect Spotify`; the app starts a temporary local callback listener at `127.0.0.1:8888/callback`, opens Spotify authorization in the browser, exchanges the returned authorization code using PKCE, and saves tokens securely in macOS Keychain.

After login, MinimalFy polls Spotify every two seconds and displays the current track or episode, artist/show name, playback progress, play state, and active device when available.

Playback controls call Spotify's Web API:

- `PUT /v1/me/player/play`
- `PUT /v1/me/player/pause`
- `POST /v1/me/player/next`
- `POST /v1/me/player/previous`

Spotify playback control requires an active Spotify device. If nothing is active, open Spotify or start playback on a device first.

## Exporting a Local App

To make a local `.app` you can keep in Applications:

1. Select the `MinimalFy` scheme in Xcode.
2. Set the build target to `My Mac`.
3. Choose `Product > Archive`.
4. In Organizer, choose `Distribute App`.
5. Choose a local export option if available, or use the built app from Xcode's build products.
6. Move `MinimalFy.app` to `/Applications`.

If the app is unsigned or only signed to run locally, macOS may show a warning the first time you open it. This is expected without an Apple Developer account.

## Public Repository Safety

Before pushing to a public repository, make sure these files are not committed:

```text
DerivedData/
MinimalFy/Config/SpotifyConfig.local.plist
MinimalFy/Config/SpotifyConfig.plist
*.xcuserdata/
.DS_Store
```

The committed config should only be:

```text
MinimalFy/Config/SpotifyConfig.example.plist
```

The Spotify Client ID is not a client secret, but using a local ignored config is safer for public source code.

## Troubleshooting

### Connect button opens Spotify, but playback does not work

Make sure Spotify is open and playback has started on at least one device. MinimalFy controls Spotify Connect devices; it does not create a playback device by itself.

### No active Spotify device

Open the Spotify desktop app, phone app, browser player, or any Spotify Connect device. Start playback once, then refresh MinimalFy.

### Premium required

Spotify may return `403` for playback control if the account does not have Premium or if the Spotify Developer app is in Development Mode and the user is not allowlisted.

### Login callback does not complete

Check that the Spotify Dashboard redirect URI is exactly:

```text
http://127.0.0.1:8888/callback
```

Also make sure no other app is using port `8888` while logging in.

### Keychain permission prompt appears

MinimalFy stores Spotify tokens in macOS Keychain under `MinimalFy.Spotify`. macOS may ask for permission when the app reads those tokens, especially after rebuilding, moving, or resigning the app. Choose `Always Allow` if you trust your local build.

### The app shows a setup error

Create `MinimalFy/Config/SpotifyConfig.local.plist` from the example file, paste your Spotify Client ID, then rebuild the app.

## Window Behavior

MinimalFy runs as a menu bar/accessory app and does not show a normal Dock window. The island uses a borderless floating `NSPanel`, stays above normal windows, sits flush with the display notch/menu bar area, and expands horizontally on hover so it does not drop into the main workspace.

The menu bar item includes:

- Show / Hide Island
- Reset to Top Center
- Reconnect Spotify
- Quit MinimalFy

## Project Structure

- `SpotifyAuthManager`: OAuth Authorization Code with PKCE, local callback flow, token refresh
- `SpotifyAPIClient`: reusable Spotify Web API calls and HTTP error handling
- `SpotifyTokenStore`: Keychain persistence
- `PlaybackViewModel`: playback polling, UI states, playback commands
- `FloatingIslandWindowController`: borderless floating AppKit panel
- `DynamicIslandView`: compact and expanded SwiftUI island UI
- `Models`: Codable Spotify playback and token response models
