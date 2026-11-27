# rezka-tv

An unofficial native HDRezka client for Apple TV, built with SwiftUI and AVKit. Forked from [mrgsdev/HDRezka_Apple_TV](https://github.com/mrgsdev/HDRezka_Apple_TV) and distributed under the [MIT License](LICENSE).

## What's different in this fork

- **Updates** groups new episodes by date and shows their season, episode and audio track. **Only Important** filters the feed to titles in Continue Watching or Bookmarks.
- **Settings** lets you choose System, English or Russian for the interface and set your preferred playback quality with the Siri Remote.
- **Playback** handles quick audio track changes, preserves CDN URL parameters and saves progress for short episodes.

## Build and run

Use Xcode with the tvOS SDK installed. The deployment target is tvOS 18 or later.

1. Open `HDrezkaTV.xcodeproj` in Xcode. Xcode resolves SwiftSoup through Swift Package Manager.
2. In the **HDrezkaTV** target under **Signing & Capabilities**, select your development team. Set a unique bundle identifier if Xcode requires one.
3. Pair your Apple TV in **Window → Devices and Simulators**, select it as the run destination for **HDrezkaTV**, then choose **Product → Run** (`⌘R`).

To keep your development team out of Git, create `Config/Signing.local.xcconfig` with `DEVELOPMENT_TEAM = YOUR_TEAM_ID` instead of selecting a team in the project editor. Xcode reads this optional local file for both Debug and Release.
