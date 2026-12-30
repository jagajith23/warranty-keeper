# Warranty Keeper

**Know what is still covered.** An Android app for warranties, bills and insurance.
Your things stand in rooms drawn on screen: something breaks, you tap it, and you
see whether it is covered.

<p>
  <img src="docs/screens/home.png" width="200" alt="Kitchen with the appliances standing in it">
  <img src="docs/screens/details.png" width="200" alt="Refrigerator with its compressor warranty">
  <img src="docs/screens/how-long.png" width="200" alt="Dial for setting how long a warranty lasts">
  <img src="docs/screens/insurance.png" width="200" alt="Insurance policies on the walls of the Papers room">
</p>
<p>
  <img src="docs/screens/living.png" width="200" alt="Living room">
  <img src="docs/screens/all.png" width="200" alt="Everything, soonest to end first">
  <img src="docs/screens/settings.png" width="200" alt="Settings with colours, app lock and backup">
</p>

The screens show made-up sample data.

**Install:** download the APK from this repository's Releases page. Android 7.0 or
later. Android will ask you to allow installing from your browser or file app.

## What it does

- **Warranties:** several on one item (product, compressor, motor), each with its
  own end date, set on a dial or a calendar.
- **Reminders:** 30 and 7 days before, or the days you choose, with the app closed.
- **Bills:** a photo of each, ready to share for a claim.
- **Insurance:** health, vehicle, device and other policies, with the document,
  the claim number to call and renewal.
- **Search:** everything in one list, soonest to end first.
- **App lock:** fingerprint, face or the phone's PIN.
- **Backup:** one password-protected file, to restore on a new phone.

## Private by design

The app has no internet permission, no account and no server. What you enter
stays on the phone, unless you share it or save a backup yourself.

## How it is built

| Part | How |
| --- | --- |
| App | Flutter and Dart, Android first |
| Storage | SQLite, with photos and documents in the app's private folder |
| 3D objects and rooms | Drawn in code with `CustomPainter`: no 3D engine, no model files |
| Reminders | Local notifications on inexact alarms, set again after a restart |
| Lock | `local_auth` over Android's biometric prompt |
| Backup | ChaCha20-Poly1305 with a PBKDF2-SHA256 key (200,000 rounds), checked piece by piece |
| Android side | A little Kotlin: dialler, PDF pages, saving and choosing files |

The code is in `lib`: `data` (models, date rules, storage, backup), `screens`,
`notify`, `lock`, `three_d` (the models and how they are painted) and `buddy`
(the furry companion). `test` covers the date rules, reminders, storage,
upgrades, insurance, lock and backup.

I chose the features and the design, and built it with Claude writing the code.

### Limits

- App lock guards the screen. The data in the app's private folder is not
  encrypted a second time.
- A forgotten backup password cannot be recovered.
- Some phone makers stop background apps. If a test reminder never arrives, allow
  the app to run in the background in the battery settings.
- Opening a password-protected policy PDF needs Android 15 or later.
- Bills are typed in; reading them from a photo is not built.

## Build it

1. Download **Satoshi** from https://www.fontshare.com/fonts/satoshi and copy
   `Satoshi-Regular.otf`, `Satoshi-Medium.otf` and `Satoshi-Bold.otf` into
   `assets/fonts/`. Its licence does not allow them to be kept here.
2. Run:

```sh
flutter pub get
flutter test
flutter build apk --release
```

The APK lands in `build/app/outputs/flutter-apk/`. It is signed with
`android/keys/debug.keystore` if that file exists (it is not kept in git), and
with your own debug key otherwise. A new APK installs over an old one only when
both have the same key.

## Credits

- Bricolage Grotesque (SIL Open Font License) and Satoshi (ITF Free Font
  License). Both licence texts are in `assets/fonts/` and listed in the app.
- The dial click is cut from a stove-igniter recording by freesound_community on
  Pixabay.
