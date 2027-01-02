# BizCore Employee

An app for what staff do for themselves in BizCore. Built with Flutter for Android phones and tablets, iPhone and iPad.
Phones stay upright; tablets and iPads also turn sideways.

- **Today:** clock in and out, requests still in progress, and the next holidays.
- **Requests:** ask for leave, overtime, purchases and money back for expenses (with photos of the receipts), and see
  the answers. Change, send again or cancel what BizCore still lets you.
  Changing leave or overtime that was sent back needs BizCore v26.1.0.1 or later.
- **Time:** your hours per month, late days and overtime, and the leave you have left.
- **Pay:** your payslips, once a pay run is approved.

Approving other people's requests is in [BizCore Approvals](https://github.com/supakit03/flutter-approval).

The app keeps no rules or data of its own. It signs in to your company's BizCore and asks BizCore, so rights, limits
and the audit log work as on the computer. It needs BizCore v3.9.2 or later.

## Try it

Without a BizCore: open the app and tap **Try it with sample data**.

With your own BizCore: type the address you open it at, then sign in with the same email, password and code.
Google and Microsoft sign-in aren't in the app yet.

On Android, take the newest file from **Actions › CI › (a run) › Artifacts › bizcore-employee-android**, unzip it and
open it on the phone. These files are for testing: remove the old app before installing a newer one.

## Quick unlock

BizCore signs people out after a break (30 minutes unless the company chose otherwise). With quick unlock they go on with
Face ID, a fingerprint or a 6-digit PIN instead of the full password. It needs a BizCore that has it (v27.1.0.6 or later), and an Admin has to
turn it on in **Admin Console › Security Policies**; then the app asks each person once after they sign in, and
**Account** turns it on or off later.

- The phone keeps a random key for that person, never the password or the PIN. BizCore checks the PIN, and the fifth wrong
  one in a row removes the key.
- The full password is needed again every 1, 7 or 30 days, as the company chose.
- It ends on sign-out, a new password, when someone else signs in, or when an Admin removes the phone in Login Sessions.

## Settings

**Account** has the same settings as the other BizCore apps, such as a light or dark look (or as the device is set). The
look is kept on the phone, also after signing out.

## What has to be set up in BizCore

- Hours, leave and pay need the person's sign-in to be linked to their employee record in Human Resources. Without it
  the app shows only expense claims and purchases, and says so.
- Clocking in is off until someone turns on **Staff clock in on their phone** in Human Resources › Settings › Work days
  and absence. The times count for lateness and pay. BizCore's own clock sets them, so changing the phone's clock does
  nothing, but neither the app nor BizCore checks where the phone is.
- Parts whose App is turned off in BizCore don't show.

## Work on it

Needs Flutter 3.50.4.

```
flutter pub get
flutter run        # on a connected phone or emulator
flutter test
flutter analyze
```

To use a BizCore running on your computer, start it so the phone can reach it and type the computer's address in the
app, such as `192.168.1.20:3000`. From the Android emulator the address is `10.0.2.2:3000`. BizCore's own address
setting (`BETTER_AUTH_URL`) must be the same address. Plain `http` only works for addresses like these; everything
else has to be `https`.

`flutter test tool/screenshots_test.dart --dart-define=OUT=<folder>` draws every screen on a phone, and on a tablet
upright and sideways.

An iPhone build needs a Mac with Xcode and an Apple developer account.

## How it is put together

| Folder | What is in it |
| --- | --- |
| `lib/data` | BizCore's API, the sign-in cookies, the sample data, the camera, and the phone's secure storage |
| `lib/state` | Who is signed in, and what BizCore answered |
| `lib/screens`, `lib/widgets` | What you see |
| `lib/theme.dart` | BizCore's colors and shapes, light and dark |

The layout follows the width of the window, not the kind of device, so it also fits a split screen. The widths are in
`Sizes` in `lib/theme.dart`, and the pieces in `lib/widgets/layout.dart`. Under 600 the tabs are at the bottom and
everything is one column. From 600 the tabs are at the side and content goes in two columns where it fits. From 700
beside the tabs, Requests and Pay show what you pick next to the list. Turning a tablet keeps what you typed.

Phones are held upright in `MainActivity.kt` (Android) and `Info.plist` (iPhone).

BizCore describes each request and what the person may do with it, so a new kind of request shows up without a new
version of the app; only its form needs one. The BizCore side is `src/lib/server/employee.ts` in `erp-system`.

Kept on the phone: BizCore's address, your email and the sign-in, in the Keychain (iPhone) or Keystore (Android), and
left out of backups. The password is never kept. Opened files are deleted at sign-out and at the next start.
