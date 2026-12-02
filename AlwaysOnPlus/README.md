# AlwaysOn+

AlwaysOn+ is an iOS and Windows diagnostics project. It checks documented Always-On Display support, inspects configuration files supplied by the user, and preserves their original bytes for verified export. Native AOD activation on the standard iPhone 15 is unverified and unavailable in this project. The display page reports the model's support case and whether a system write is available.

## iPhone 15 compatibility

The standard iPhone 15 has product identifier `iPhone15,4`. Apple released iOS 27.2.1 for this model. Public firmware metadata identifies build `24B156`; the iOS app reads the installed build directly. Apple documents native Always-On Display and ProMotion for iPhone 15 Pro. The standard iPhone 15 has an OLED display and Apple's specs omit both features. See [iPhone 15 specs](https://support.apple.com/en-us/111831), [iPhone 15 Pro specs](https://support.apple.com/en-us/111829), [iOS 27.2.1 security release](https://support.apple.com/en-us/149715) and [firmware metadata](https://api.ipsw.me/v4/device/iPhone15,4).

On supported hardware, use **Settings → Display & Brightness → Always On Display** for the native setting, wallpaper, and notifications. iOS controls when the display goes dark, including during Low Power Mode and Sleep Focus. The app cannot read live system AOD state or control AOD brightness, charging behavior, or schedules. The model evidence table covers the iPhone 15 family and defaults to unverified for other models. [Apple’s Always-On Display guide](https://support.apple.com/en-ie/guide/iphone/iph7117338a8/ios)

## Install on Windows with Sideloadly

1. Download `AlwaysOnPlus.ipa` from the [GitHub releases](https://github.com/ItzNotMe-Creator/sideloady-build/releases).
2. Follow [Sideloadly’s Windows setup](https://sideloadly.io/) for its Apple components. Connect and unlock your iPhone by USB, then accept the device trust prompt if shown.
3. Open the IPA in Sideloadly, select your phone, and start signing with your Apple account. Enter credentials only in the signing tool.
4. Follow any iOS prompts for developer trust and [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). Personal signing can expire and require refreshing. This project’s CI validates the unsigned package; Sideloadly installation on physical hardware is unverified.

## Windows companion

Download and launch `AlwaysOnPlus-Windows.exe` on x64 Windows. **Check USB** checks for a connected USB device with Apple's vendor ID. Use Apple Devices to verify that the phone is paired. In Apple Devices, choose **General → Manage Backups**, right-click your backup, and select **Show in Explorer**. In the companion, select that backup's directory, which should contain `Info.plist`, `Manifest.plist`, and `Status.plist`. The app shows allowlisted metadata, including the version and build at backup time, encryption status, and whether the manifest database is present. It performs no device or backup writes. [Apple’s backup location guide](https://support.apple.com/en-us/108809)

## Backup and recovery

- For whole-device backup, use **Apple Devices → General → Encrypt local backup → Back Up Now**. Save the encryption password and confirm the backup timestamp. Use **Manage Backups → Archive** if you need to preserve a specific backup. For recovery, use **Restore Backup** in Apple Devices and select the intended backup. A backup may omit data and can fail to restore. [Back up with Windows](https://support.apple.com/en-us/108967) · [Restore from a backup](https://support.apple.com/en-us/118105)
- In AlwaysOn+ for iOS, **Configuration → Inspect and save a plist** validates XML or binary plist dictionaries up to 4 MiB. The app lists their top-level keys and types and saves a local copy. Select a snapshot and choose **Verify and export original** to recover its exact original file bytes. A SHA-256 match checks local byte integrity. File provenance, device ownership, and suitability for system restore are unverified. Export a copy before removing the app. Imported files can contain private information.
- **Diagnostics → Export diagnostic report** exports device model, software version and build, battery, snapshot count and the current operation log. The export excludes raw plist content, serial number, and UDID.

## Build and tests

The [GitHub Actions workflow](../.github/workflows/alwayson-plus.yml) selects Xcode 26.3 on macOS, generates the project using XcodeGen, runs the Swift core tests, builds the unsigned arm64 iPhoneOS application, verifies the IPA, and builds and launches the app on an available iPhone simulator. The Windows job tests backup parsing, packages a standalone x64 executable with PyInstaller, and checks startup. Tags matching `alwaysonplus-v*` publish a prerelease after both jobs pass.

For local builds, run `xcodegen generate` in this directory on macOS and `swift test --package-path Core`. Run the Windows parser tests with `python -m unittest discover -s Windows -v`. The tests use fixtures. Physical lock-screen behavior, the USB connection to a real iPhone, Apple Devices restores, and Sideloadly signing require separate device testing.

See [Research and attribution](RESEARCH.md) and [MIT license](LICENSE).
