# Push-Up Alarm

**Alarm that only stops after you finish your push-ups.**

Set a time. Alarm rings. Do your push-ups. Alarm stops. No snooze until you finish. Keep your daily streak.

Works **India + abroad**, English, simple, no language barrier. Works **offline** — no server, no internet, **no API, no account, no network call anywhere in the app**. Alarms, streaks and stats are all stored on the phone (SharedPreferences).

## Does it need any API?

**No.** Nothing in this app calls an API:

| What | How it works |
|---|---|
| Alarm ringing | Android exact alarm + local notification, on-device |
| Push-up counting | Tap on screen / phone accelerometer, on-device |
| Streaks, stats, weekly bars | SharedPreferences, on-device |
| Sounds / vibration | System notification sound + vibration |
| Build | Codemagic / GitHub Actions cloud build (see below) |

There is no backend, no Firebase, no login, no ads SDK, no analytics. The only "cloud" involved is the *build* service that compiles the APK — the app itself never talks to the internet.

## What it does

- **Home** — "Next alarm" hero with the huge time, day, and "Rings in 7h 12m"; alarm list with big tabular times, label, repeat days, push-up count; swipe left to delete (with confirm + Undo), tap to edit, play button to test now; bottom navigation (Alarms / Stats); one "Add alarm" button.
- **Set / edit alarm** — huge tappable time with a live "Rings Tomorrow · in 7h 12m" preview (midnight-safe), push-ups as segmented buttons (5 / 10 / 15 / 20), repeat as single-letter weekday pills (M T W T F S S, none = every day), optional label, Save, and Delete in edit mode.
- **Ringing screen** — dark, one dominant number (push-ups left, 96sp), progress ring + count + elapsed time, one huge amber tap area ("TAP HERE for every push-up"), back button blocked, no snooze, no skip. Finishing shows the streak and the time taken.
- **Stats** — streak ring (progress toward a 7-day week), "This week" bars from *real* stored data (days with no workout show 0 — never invented), totals, best streak, daily goal, sensor toggle, and a permission status card.
- **Permissions** — the app asks once for notifications; if notifications or exact alarms are off, a banner on Home says so plainly with a Fix action that opens Settings. Denial never crashes the app.
- **Test now** — play button on any alarm opens the ringing screen immediately, so you can try it without waiting for morning.
- **Boot** — alarms are re-scheduled on every cold start and after reboot (boot receiver in AndroidManifest).

## How push-up counting works (read this)

**Primary — TAP counting (reliable, default).**
Put the phone on the floor, face up, under your chest. For every push-up, tap the big amber area with your nose, chin or hand. One tap = one push-up. Taps closer than 300 ms together count once, so one rep never double-counts. No false counts, no missed reps, works in a dark bedroom at 6 AM.

**Secondary — accelerometer counting (optional, experimental).**
Turn it on from Stats. The phone's accelerometer watches the up-down motion while the phone rests on the floor. It can miscount if the phone slides or the floor vibrates, so it is OFF by default and tap counting always works alongside it.

**No camera / ML pose detection is included — on purpose.**
That needs a heavy on-device ML model, camera permission while the phone is face-down on the floor, and is unreliable in the dark. Tap counting is the reliable method for a morning alarm.

## Design — why it does not look AI-generated

See [UI_NOTES.md](UI_NOTES.md). Short version: dark-first, near-black background, **one** amber accent used only for the primary action / progress / streak, no purple-blue gradient anywhere, no emoji in the UI chrome (Material icons only), Material 3 type scale with tabular figures for times, 8pt spacing, one dominant element per screen (the next-alarm time, the ringing count), dense alarm list like Google Clock / Alarmy, and a real app icon (amber square, dark 6:30 alarm clock) drawn for this app.

## Honest limits

- **Exact alarm when the phone is fully locked / app killed may vary by Android version.** On Android 12+ the user must grant "Alarms & reminders" permission (the app asks for it and shows a banner if it is off). If the phone is in Doze mode or the app is force-killed, Android can delay an exact alarm. The code tries exact first and falls back to inexact rather than losing the alarm. This is an Android platform limit, not a bug in this app.
- The alarm uses a full-screen notification + sound + vibration. It is not a replacement for a native alarm-clock app like Alarmy in every edge case, but for daily use the tap challenge works reliably.
- Camera ML counting is NOT included (see above).
- **Flutter is not installed in this workspace**, so the project could not be compiled here. `flutter analyze` / `flutter build apk` run on Codemagic / GitHub Actions instead — see [TEST_REPORT.md](TEST_REPORT.md) for what was checked statically and what still needs the cloud build to verify.

## Tech

- Flutter (stable), Dart, Material 3
- `flutter_local_notifications` — scheduled alarm notifications (exact, full-screen intent)
- `sensors_plus` — optional accelerometer counting
- `shared_preferences` — alarms, streak, stats, per-day totals
- `permission_handler` — notification / exact-alarm permission status
- `timezone`, `intl` — zoned scheduling, time formatting
- Package: `com.wakeforgelabs.pushupalarm`, version 1.0.0+1, minSdk 21, targetSdk 35

## Project structure

```
push-up-alarm-flutter/
├── pubspec.yaml
├── codemagic.yaml                  # Codemagic cloud build
├── .github/workflows/android-build.yml  # GitHub Actions cloud build
├── UI_NOTES.md                     # Design decisions + sources
├── TEST_REPORT.md                  # What was checked, fixed, still to verify
├── lib/
│   ├── main.dart                   # Entry, notification-tap routing, re-schedule
│   ├── theme/app_theme.dart        # One design system: dark/light, type, radii
│   ├── models/alarm.dart           # AlarmItem (validated, clamped on load)
│   ├── services/
│   │   ├── alarm_service.dart      # Scheduling, exact→inexact fallback, tap routing
│   │   ├── permission_service.dart # Notification / exact-alarm status + Settings
│   │   ├── pushup_counter.dart     # Tap (300 ms debounce) + accelerometer
│   │   └── storage_service.dart    # Streaks, totals, per-day map (real weekly data)
│   ├── widgets/
│   │   ├── alarm_card.dart         # Alarm row (big time, toggle, test)
│   │   ├── streak_ring.dart        # Streak progress ring
│   │   └── weekday_pills.dart      # M T W T F S S repeat pills
│   └── screens/
│       ├── home_screen.dart        # Next-alarm hero, list, bottom nav, banner
│       ├── set_alarm_screen.dart   # Time / push-ups / repeat / label, edit + delete
│       ├── alarm_ringing_screen.dart # Huge count, ring, tap area, no-snooze
│       └── stats_screen.dart       # Streak ring, real weekly bars, goal, sensor
└── android/
    ├── build.gradle / settings.gradle / gradle.properties
    ├── gradlew / gradlew.bat       # Jar-free Gradle bootstrap (cloud-safe)
    └── app/
        ├── build.gradle            # applicationId com.wakeforgelabs.pushupalarm
        └── src/main/
            ├── AndroidManifest.xml # Exact alarm, notifications, boot, sensors
            ├── kotlin/.../MainActivity.kt
            └── res/                # Launcher icon (amber + dark 6:30 clock),
                                    # styles, launch background, adaptive icon
```

## Cloud build — no local build, weak PC is fine

Jeetu's PC cannot take a local Flutter build (Android Studio + SDK + Gradle is too heavy). So **do not run `flutter build apk` locally**. Build in the cloud instead — two ways, both free to start:

### Option A — Codemagic (easiest, recommended)

1. Push this folder to GitHub — account **wakeforgelabs**, email nitesh.98master@gmail.com. Create a repo, e.g. `push-up-alarm`, and push the code.
2. Go to **codemagic.io** → Sign in with GitHub → connect the `wakeforgelabs` account.
3. Add the `push-up-alarm` repo. Codemagic will find `codemagic.yaml` automatically.
4. Click **Start build** → workflow `android-apk` → it runs `flutter pub get`, `flutter analyze`, `flutter build apk --release` on Codemagic servers.
5. Download `app-release.apk` from the build artifacts. Install on your phone. Done — your PC did no heavy work.

### Option B — GitHub Actions (free)

1. Push the same code to GitHub (account **wakeforgelabs**).
2. Go to the repo → **Actions** tab → the `Android Build` workflow runs automatically on every push to `main`/`master`, or run it manually (Run workflow).
3. When it finishes, download the artifact **push-up-alarm-release-apk** (kept for 7 days) and install it.

For a Play Store release later you will need a signed AAB + a keystore. For testing, the debug-signed release APK from either cloud build installs directly.

## First run on the phone

1. Install the APK.
2. Grant **Notifications** and **Alarms & reminders** permission when asked (Settings → Apps → Push-Up Alarm → Alarms & reminders → Allow, if it does not prompt).
3. Tap **+ Add alarm**, pick a time 2 minutes from now, pick 5 push-ups, save.
4. Tap the **play button** on the alarm to test the ringing screen, or wait for the time.
5. Put the phone on the floor and tap for each push-up. Alarm stops only when you finish.

## Files delivered

Complete Flutter project as above, plus UI_NOTES.md and TEST_REPORT.md. No GitHub push, Codemagic login or APK build was done from here — those need the wakeforgelabs GitHub / Codemagic account, and the cloud build is the next step.
