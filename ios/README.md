# VerdeNFC for iOS (native Swift)

A native Swift/SwiftUI rewrite of the iOS app VerdeNFC. It clones and creates the
MIFARE Ultralight EV1 tags the Bonaverde Berlin roaster/grinder/brewer needs, which
stopped being available after the manufacturer's insolvency.

The original Xamarin.Forms app (in `../VerdeNFC/`) can't be built for iOS any more:
Xamarin support ended in May 2024, and its last supported SDK is iOS 17. App Store
uploads now require the iOS 26 SDK (Xcode 26), so this version replaces the iOS
project with plain Swift. It doesn't depend on any third-party packages.

## What you need

- A Mac with **Xcode 26** or later.
- An **iPhone 7 or newer**. iPads have no NFC reader that apps can use.
- A **paid Apple Developer Program membership**. The *NFC Tag Reading* capability
  isn't available to free "Personal Team" accounts.

## Build and run

1. Open `ios/VerdeNFC.xcodeproj` in Xcode.
2. Select the **VerdeNFC** target, then **Signing & Capabilities**:
   - choose your **Team**
   - change **Bundle Identifier** from `com.example.VerdeNFC` to one of yours,
     e.g. `ch.yourdomain.VerdeNFC`. The original `de.edenweg.VerdeNFC` belongs to the
     original author's account.
   - check that **Near Field Communication Tag Reading** is listed. The entitlement
     file `Config/VerdeNFC.entitlements` already requests the `TAG` format.
3. Connect your iPhone, select it as the run destination and press **Run** (⌘R).
4. Optional: press **⌘U** to run the unit tests. They check the CRC16/CRC8 code against
   the real tag dump from the original README.

The GitHub workflow `.github/workflows/ios-build.yml` builds the app and runs the tests
on every push that touches `ios/`. No signing is needed for that.

## How it works

| Tab | What it does |
|---|---|
| **Tag** | 1. Choose the source: a built-in profile, a dump file, or a scanned tag. 2. Choose multi-use or single-use. 3. Set the pause after roasting (full roast-grind-brew recipes only). 4. Write to a blank tag. |
| **Raw** | All 20 pages as hex. The pages that get written are highlighted. You can copy the dump. |
| **Decoded** | Recipe steps, command type, pause and checksum status. |

Writing does the same thing as the original app. It reads pages 0–3 of the blank tag
(UID, lock bytes, OTP), combines them with the recipe, recomputes the UID-dependent
CRC16 (bytes 46–47) and the CRC8 (byte 60), and writes pages 4–15.

## Changes from the original

- **Safer writes.** Pages 0–3 and 16–19 are never written, and that's enforced in code.
  A tag whose OTP is `FFFFFFFF` (used up) or whose data pages are locked is refused
  before anything is written. Every page is read back after writing and compared.
- **Fixed a race condition.** The Xamarin version sent commands before the tag
  connection was confirmed. This version waits for the connection first.
- **Detects multi-use vs single-use.** When you read a tag or import a full dump, the
  app checks which CRC16 variant matches and sets the usage switch to match.
- **Shows the chip type.** It sends GET_VERSION and warns you if the blank is an NTAG
  or another chip that isn't an Ultralight EV1.
- **Import and export.** You can import the original one-page-per-line format or a
  Flipper Zero `.nfc` file, and export dumps to the Files app.
- **Duplicate profile ID fixed.** "Roast: universal (80gr/1L)" shared ID 44 with
  "Roast: Alfaro Family". It now has ID 52. All recipe bytes are unchanged.

## Project layout

```
ios/
  VerdeNFC.xcodeproj
  Config/            Info.plist additions (NFC usage text), NFC entitlement
  VerdeNFC/
    App/             app entry point, app state, export document
    Model/           tag image, checksums, profile library, decoder
    NFC/             Core NFC session and MIFARE Ultralight commands
    Views/           Tag, Raw and Decoded screens
  VerdeNFCTests/     unit tests
```

The project uses Xcode 16+ folder-synced groups, so any file you add under
`VerdeNFC/` is picked up automatically.

If the project ever won't open, you can rebuild it in about two minutes. Create a new
iOS App project called *VerdeNFC* (SwiftUI, Swift). Drag in the `VerdeNFC/` folder.
Set *Info.plist File* to `Config/Info.plist` and *Code Signing Entitlements* to
`Config/VerdeNFC.entitlements`. Set the deployment target to iOS 16.

## Credits and licence

This is based on [VerdeNFC](https://github.com/Klingon-Tiny/VerdeNFC) by Bernd Trappe,
Apache License 2.0 (see `../LICENSE`). The tag format was worked out by Hackaverde,
Craig Whyte, Michael Grundler and the Bonaverde owners' community. This Swift version
is a rewrite of the original C# code, changed as described above.
