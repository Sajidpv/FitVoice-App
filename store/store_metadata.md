# FitVoice — Store Metadata & Permission Disclosures

This is the source of truth for store listings and the platform permission
strings. Keep the Info.plist / AndroidManifest usage strings in this file in
sync with what actually ships.

---

## 1. App identity

- **Name:** FitVoice
- **Subtitle (App Store, 30 chars):** Hands-free workout coach
- **Promotional text (App Store, 170 chars):** Train without touching your
  phone. FitVoice calls out your sets, reps, and rest while you move — and
  responds to your voice. Works offline.

---

## 2. Descriptions

### Short description (Google Play, 80 chars)
Voice-guided workouts that count your sets and rest so you never touch your phone.

### Full description (App Store / Play)
FitVoice is a hands-free workout coach. Press start, put your phone down, and
train — FitVoice speaks every cue out loud and listens for simple voice
commands, so you keep your hands on the bar instead of the screen.

What you get for free:
- Voice-guided workouts with spoken set, rep, and rest cues
- A quick timer for intervals and circuits
- Your full workout history, on device, available offline

Go premium to unlock:
- Every guided training plan
- A custom plan builder — drag to reorder, build supersets, set your own work
  and rest
- Progress analytics: volume trends, personal records, and muscle balance
- Offline video downloads for every exercise
- Apple Health / Health Connect sync

FitVoice is offline-first: your workouts are saved on your device and sync in
the background when you're connected. Start your first workout to begin a free
7-day trial of premium.

### Keywords (App Store, 100 chars)
workout,gym,voice,hands-free,timer,reps,sets,strength,fitness,trainer,routine,log,interval,coach

### Category
Primary: Health & Fitness. Secondary: Sports.

### Content rating
4+ / Everyone. No objectionable content.

### What's New (1.0.0)
First release: voice-guided workouts, quick timer, plans, custom plan builder,
progress analytics, offline video, and Health sync.

---

## 3. iOS — Info.plist usage strings

> Apple rejects builds whose usage strings are vague. Each string states what
> the app does with the data and why.

- **NSMicrophoneUsageDescription**
  "FitVoice uses the microphone so you can control your workout by voice —
  starting, pausing, and skipping sets without touching your phone."

- **NSSpeechRecognitionUsageDescription**
  "FitVoice converts your spoken commands to text to recognise workout controls
  like ‘pause’, ‘next’, and ‘done’. Audio is processed only while a workout is
  active."

- **NSHealthShareUsageDescription**
  "FitVoice reads your body weight from Apple Health to show it alongside your
  progress. This is optional and used only if you turn Health sync on."

- **NSHealthUpdateUsageDescription**
  "FitVoice saves your completed workouts to Apple Health so they appear with
  the rest of your activity. This is optional and used only if you turn Health
  sync on."

Background mode: if voice continues with the screen locked, declare the `audio`
UIBackgroundMode and explain it in the review notes (below). Do not add it
unless the feature ships.

---

## 4. Android — permission rationales (Manifest + runtime)

- **RECORD_AUDIO** — runtime rationale shown before the system prompt:
  "FitVoice needs the microphone to hear voice commands during a workout, so you
  can control it hands-free. We only listen while a workout is running."

- **Health Connect** (`androidx.health.connect`) — read `Weight`, write
  `ExerciseSession`:
  "Allow FitVoice to read your weight and save completed workouts to Health
  Connect. Optional — only used if you enable Health sync in Settings."
  Include the required Health Connect privacy-policy intent-filter and link.

- **POST_NOTIFICATIONS** (Android 13+) — rationale:
  "FitVoice sends workout-day reminders and streak alerts. You can turn these
  off any time in Settings."

---

## 5. Microphone & speech — honest processing disclosure

Use this wherever a plain-language explanation is required (App Store review
notes, Play Data Safety, in-app permission primer):

> FitVoice listens for voice commands only while a workout is active, to let you
> control the session hands-free. Speech is converted to text using your
> device's built-in speech recognition. Depending on your device and OS
> settings, that recognition may be performed on-device or by the platform's
> speech service (Apple or Google); FitVoice itself does not store your audio
> and does not send recordings to our servers. You can use the app without the
> microphone — voice control simply won't be available.

---

## 6. App Store — App Privacy ("data types")

- **Health & Fitness (workouts, weight):** used for App Functionality; **not**
  used for tracking; **not** linked to identity beyond the user's own account;
  never included in analytics events.
- **Identifiers (anonymous user id):** App Functionality (sync).
- **Usage Data / Diagnostics (analytics, crash logs):** App Functionality &
  Analytics. Crash and analytics events carry only non-sensitive metadata
  (screen names, feature flags, counts). **No health metrics, weights, reps, or
  workout contents are ever sent as analytics/crash parameters** — enforced in
  the analytics layer.

## 7. Google Play — Data Safety summary

- Data collected: app activity (analytics events), app info & performance (crash
  logs), and an anonymous identifier for sync. Optional health data (workouts,
  weight) stays on device / in the user's own cloud record and is **not** sent
  to analytics.
- Encryption in transit: yes. User can request deletion: yes (Settings ▸ Delete
  account).

---

## 8. Review notes (paste into App Store Connect / Play Console)

> FitVoice is a hands-free workout coach. To test voice control, start any
> workout from the Plans tab and say "pause", "next", or "done"; the microphone
> is requested at that point and used only during an active workout. Health sync
> is optional and off by default (Settings ▸ Health). A 7-day premium trial
> begins after the first completed workout; premium can also be restored via
> "Restore purchases" on the paywall.
