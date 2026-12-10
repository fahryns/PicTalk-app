# PicTalk — Setup & Development

This is the full developer guide. For download/install instructions, see the
[README](../README.md).

PicTalk is a private photo-sharing app for friends and small groups, built with
Flutter and Supabase. It pairs a dark, compact mobile UI with a real Android
home-screen widget that shows the newest PAP (photo) from everyone, one friend,
or one private group — including offline caching and in-widget reactions.

```
Dashboard ─ feed · reactions · comments · friends · groups · requests
Friends   ─ search · requests · favorites · online presence
Groups    ─ private groups · invites · admins · leave
Upload    ─ camera / gallery · compression · caption · private sharing
            multi-photo and multi-recipient send with partial-failure report
Memories  ─ date + conversation filters
Widget    ─ native small/large · live feed · offline thumbs · deep links
Push      ─ FCM notifications for photos, reactions, comments, requests
```

## Stack

| Layer | Choice |
| --- | --- |
| App | Flutter 3.50 / Dart 3.14, Material |
| State | Riverpod 3 (`AsyncNotifier`) |
| Routing | GoRouter (`StatefulShellRoute.indexedStack`) |
| Backend | Supabase Auth, Postgres, Storage, Realtime, RLS |
| Push | Firebase Cloud Messaging + Edge Function |
| Widget | Native Kotlin `AppWidgetProvider` + `RemoteViews` + WorkManager |

## Project layout

```
lib/
  app.dart                 router, auth redirects, widget/push deep links
  main.dart                bootstrap (Supabase, native session, Firebase)
  core/                    config, formatting, theme
  data/
    models/                profiles, photos, conversations, comments…
    repositories/          Supabase queries + RPC calls
    services/              media signing, image compression, push, widget bridge
  providers/               Riverpod controllers and realtime sync
  features/                auth, dashboard, friends, groups, photos, memories,
                           notifications, profile, widget settings
  widgets/                 shared cards, tiles, empty/error states
supabase/
  migrations/              schema, RLS, storage, RPCs, views, realtime
  functions/
    widget-feed/           newest visible PAP + friends/groups for the widget
    widget-react/          in-widget reaction through toggle_reaction
    send-push/             notifications INSERT → FCM HTTP v1
android/app/src/main/kotlin/com/pictalk/pictalk/
  MainActivity.kt          widget platform channel + deep-link intents
  PicTalkApplication.kt    notification channel + periodic sync
  widget/                  native widget, config screen, workers, storage
```

## 1. Prerequisites

- Flutter 3.50+ with Dart 3.14+ (`flutter doctor`)
- A Supabase project (free tier is enough)
- A Firebase project with an Android app for FCM (optional for everything
  except push notifications)
- Android SDK (API 36+) + JDK 21 for building the APK; `flutter doctor` must
  report the Android toolchain as healthy. NDK/CMake are installed by Gradle on
  the first build if missing.

## 2. Supabase setup

### 2.1 Push the database

The migrations are ordered and idempotent. Using the Supabase CLI:

```bash
supabase link --project-ref YOUR_PROJECT_REF
supabase db push
```

Or open **SQL Editor** in the dashboard and run each file in
`supabase/migrations/` in filename order:

```
20261205000100_core_schema.sql
20261205000200_identity_triggers.sql
20261205000300_rpc.sql
20261205000400_views.sql
20261205000500_rls_grants.sql
20261205000600_storage.sql
20261205000700_realtime_tokens_widget.sql
20261205000800_push_webhook.sql
20261209000100_comments_realtime_validation.sql
```

This creates every table, index, trigger, RPC, security-invoker view, RLS
policy, the `photos` (private) and `avatars` (public) buckets, realtime
publication entries and storage policies. Migration 0008 installs `pg_net` and
the `notifications_push_webhook` trigger that calls `send-push`; its URL and
shared secret are read from Supabase Vault (see 2.4). Migration 0009 adds
`comments` replica identity/indexes for prompt per-photo realtime, publishes
`profiles` for live presence, and aligns the username constraint with the
two-character app minimum.

### 2.2 Auth settings

In **Authentication → Providers** enable Email. For local testing you can turn
off “Confirm email”; for production keep it on and configure the sender.

Password sign-ups and resets require at least 8 characters, both in the app and
in Supabase Auth (`password_min_length = 8`). Usernames are 2–24 characters,
normalised to lowercase, and may contain letters, numbers, dots and underscores.

Add the app redirect URL `com.pictalk.pictalk://login-callback` under
**Authentication → URL Configuration → Redirect URLs** (and as the Site URL for
mobile-only projects). The Android manifest already registers this scheme, so
email-confirmation and password-recovery links reopen PicTalk; recovery links
land on the built-in “choose a new password” screen.

Sharing this repository does **not** require an email provider: every deployment
uses its own Supabase project. For local development, turn off **Confirm email**
(`mailer_autoconfirm = true`) in your own project. For a public deployment, keep
it on and configure a custom SMTP sender (Brevo, Resend, SendGrid, …). Supabase's
shared sender is limited to 2 emails/hour and returns
`429 over_email_send_rate_limit` beyond that, which is not suitable for real
users.

### 2.3 Edge Functions

```bash
supabase functions deploy widget-feed
supabase functions deploy widget-react
supabase functions deploy send-push --no-verify-jwt
```

`send-push` is webhook-only, so it must skip JWT verification and relies on the
shared secret instead. The widget functions keep normal JWT verification and
act as the signed-in user (RLS still applies). `supabase/config.toml` records
these `verify_jwt` settings so later deployments keep them.

Set the function secrets:

```bash
supabase secrets set PUSH_WEBHOOK_SECRET="generate-a-long-random-string"
supabase secrets set FCM_SERVICE_ACCOUNT_JSON="$(cat service-account.json)"
# optional, defaults to the service account project id
supabase secrets set FIREBASE_PROJECT_ID="your-firebase-project-id"
```

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected
by Supabase automatically. Never ship the service-role key in the app.

### 2.4 Database webhook for push

Migration `20261205000800_push_webhook.sql` creates the
`notifications_push_webhook` trigger on `public.notifications` (`INSERT`). It
posts the new row to the `send-push` function through `pg_net`. The function URL
and the shared secret are read from Supabase Vault at trigger time, so neither
is committed to the repository.

Set the two Vault values once (SQL Editor or `supabase db query --remote`):

```sql
select vault.create_secret(
  'https://YOUR_PROJECT_REF.supabase.co/functions/v1/send-push',
  'push_webhook_url',
  'PicTalk send-push URL'
);
select vault.create_secret(
  '<same value as PUSH_WEBHOOK_SECRET>',
  'push_webhook_secret',
  'PicTalk send-push shared secret'
);
```

To rotate them later use `vault.update_secret(...)` with the existing secret id.
If either Vault secret is missing the trigger silently skips delivery, so
local/preview databases keep working without push. Do **not** also create a
Dashboard webhook for the same table, or every notification will be pushed
twice.

`send-push` reads `record.user_id`, loads the user’s `device_tokens`, and sends
an FCM HTTP v1 message to the `pictalk` notification channel. Unregistered
tokens are deleted automatically.

## 3. Firebase / FCM

1. Create a Firebase project and add an Android app with package
   `com.pictalk.pictalk`.
2. For push, the app needs Firebase options. You have two equivalent choices:
   - **Dart-defines (recommended, no file):** pass the six `FIREBASE_*` values
     from `env.json`; the app calls `Firebase.initializeApp(options:)`, so no
     Gradle change and no credentials in source control.
   - **`google-services.json`:** put the file in `android/app/` and apply the
     plugin:
     ```kotlin
     // android/settings.gradle.kts
     plugins {
         // ...
         id("com.google.gms.google-services") version "4.4.4" apply false
     }
     ```
     ```kotlin
     // android/app/build.gradle.kts
     plugins {
         id("com.android.application")
         id("dev.flutter.flutter-gradle-plugin")
         id("com.google.gms.google-services")
     }
     ```
     You can also keep the second `plugins` line out and use
     `apply(plugin = "com.google.gms.google-services")` only when the JSON file
     exists. Do not commit `google-services.json` if the repository is public.
3. Download a service-account JSON (Firebase → Project settings → Service
   accounts) for the `FCM_SERVICE_ACCOUNT_JSON` secret above.
4. Android 13+ asks for notification permission at runtime; the app requests it
   through `firebase_messaging` on first launch.

Some newer Android emulator images ship Google Play services `26.11.x`, which is
older than what `firebase-messaging` 26.x requires (it fails with
`SERVICE_VERSION_UPDATE_REQUIRED` and issues no token). The project pins
`firebase-messaging:25.0.1` and `play-services-cloud-messaging:17.2.0` in
`android/app/build.gradle.kts` so push also works on those emulators. The pin is
harmless on physical devices; remove it only if you need a feature from 26.x.

If Firebase is not configured, the app still runs — only push is disabled.

## 4. Configure the app

```bash
cp env.example.json env.json
```

Fill in at least:

```json
{
  "SUPABASE_URL": "https://YOUR-PROJECT-ref.supabase.co",
  "SUPABASE_ANON_KEY": "YOUR-ANON-OR-PUBLISHABLE-KEY"
}
```

`SUPABASE_ANON_KEY` accepts the legacy anon key or the new publishable key.
Never put a secret/service-role key here.

If Supabase values are missing the app opens a setup screen instead of failing
silently, and it never pretends photos were saved.

## 5. Run and build

```bash
flutter pub get
flutter run --dart-define-from-file=env.json
```

Release build:

```bash
flutter build apk --release --dart-define-from-file=env.json
# or
flutter build appbundle --release --dart-define-from-file=env.json
```

The checked-in Gradle config signs release builds with the debug key so local
installs work out of the box. Replace `signingConfig` in
`android/app/build.gradle.kts` with your own keystore before publishing.

## 6. The Android widget

The widget is intentionally native so it can refresh when Flutter is closed:

- **Small** (`PicTalkWidgetSmallProvider`): newest photo, sender, time and
  three reaction pills.
- **Large** (`PicTalkWidgetLargeProvider`): photo, caption, source label,
  comment count and five reaction pills.
- **Source**: Everyone, one friend (the 1:1 conversation with that friend), or
  one private group. The picker is a native configuration activity shown when
  the widget is added, and the same choice is mirrored to `widget_preferences`
  through `set_widget_preference`.
- **Refresh**: WorkManager every 30 minutes, immediately on add, on app
  foreground, when a new PAP arrives over Realtime, after uploads/reactions, and
  via the in-app **Refresh widget now** button. The in-app button awaits the
  native fetch + repaint and reports success, the source label, or a real error.
- **Offline**: the last feed JSON and thumbnail are cached in app storage; the
  widget keeps rendering them with a `CACHED` badge.
- **Deep links**: tapping the photo opens `/photos/{id}`, tapping the signed-out
  widget opens the auth flow. Routes survive a cold start.
- **Reactions**: tapping a pill updates the widget optimistically, calls
  `widget-react`, then reconciles with the RPC result. Reaction jobs never
  retry, because the RPC toggles and a retry could toggle twice.
- **Session handoff**: the widget stores tokens in `EncryptedSharedPreferences`,
  rotates them when Flutter is closed, and Flutter adopts the rotated session on
  next launch/resume so neither side loses the refresh token.

Add it from the Android launcher: long-press the home screen → **Widgets** →
**PicTalk**, then choose the source. You must sign in to PicTalk at least once
and open the widget settings screen (Profile → Widget) so the friends/groups
lists are cached for the native picker.

## 7. Security model

- Every table has RLS enabled. The UI is never the security boundary.
- Membership-sensitive reads use `security_invoker` views (`friend_overview`,
  `conversation_overview`, `photo_feed`), so the caller’s RLS applies.
- Sends, group membership, roles, reactions, read receipts and widget
  preferences are `security definer` RPCs with explicit permission checks and
  `revoke ... from public, anon`.
- Direct table grants are column-level where it matters: profiles can only
  change user-editable fields (never streaks/timestamps), notifications can only
  flip `is_read`, group managers can only rename, and widget preferences are
  read-only to clients (writes go through `set_widget_preference`).
- Photos are immutable after upload; favorites require an accepted friendship.
- Photos live in a private bucket under
  `{conversation_id}/{user_id}/{photo_id}.jpg`. Storage policies verify both
  conversation membership and ownership.
- Avatars are public but writable only by their owner.
- The app bundle contains only the Supabase anon/publishable key and public
  Firebase client options. The service-role key and FCM service account stay in
  Edge Function secrets.

## 8. Data model (main tables)

`profiles`, `friendships`, `friend_favorites`, `conversations`,
`conversation_members`, `photos`, `photo_reactions`, `comments`,
`notifications`, `device_tokens`, `widget_preferences`.

Views: `friend_overview`, `conversation_overview`, `photo_feed`.

Key RPCs: `search_people`, `send_friend_request`, `respond_friend_request`,
`get_or_create_direct_conversation`, `create_group`, `add_group_members`,
`remove_group_member`, `leave_group`, `set_group_member_role`,
`transfer_group_ownership`, `toggle_reaction`, `mark_conversation_read`,
`register_device_token`, `unregister_device_token`, `set_widget_preference`.

## 9. Verification

Run in this repository:

```bash
flutter analyze   # no issues
flutter test      # validators, date/time, models, shared widgets, splash
```

For step-by-step end-to-end checks once Supabase, Firebase and an Android
device are available, follow [`SMOKE_TEST.md`](../SMOKE_TEST.md).

The Android APK/widget compile requires a machine with JDK 17 and the Android
SDK. It cannot be verified in a Flutter-only environment, so run
`flutter build apk --debug` there before shipping. All Kotlin widget sources,
layouts, drawables, the manifest and Gradle dependencies are included in
`android/`.

## 10. Troubleshooting

| Symptom | Fix |
| --- | --- |
| Setup screen instead of login | `env.json` missing or empty `SUPABASE_URL` / `SUPABASE_ANON_KEY`; pass `--dart-define-from-file=env.json`. |
| Widget says “Sign in” | Open the app and sign in once; widget tokens are written on sign-in and resume. |
| Widget cannot refresh after a long time | The refresh token was invalidated/expired. Open PicTalk; it re-adopts and rotates the session. |
| Friend picker is empty | Open Profile → Widget once so Flutter syncs friends/groups to the native store. |
| No push notifications | Check `google-services.json`/`FIREBASE_*` defines, notification permission, the `notifications_push_webhook` trigger, the Vault `push_webhook_url`/`push_webhook_secret` values, `PUSH_WEBHOOK_SECRET`, `FCM_SERVICE_ACCOUNT_JSON`, and the `device_tokens` row. On an emulator with old Play services, `adb logcat | findstr SERVICE_VERSION_UPDATE_REQUIRED` means the messaging pin was removed from `android/app/build.gradle.kts`; restore it. |
| Storage upload denied | Re-run `20261205000600_storage.sql`; the bucket policies must exist. |
| Realtime feed does not update | Confirm the tables are in the `supabase_realtime` publication (migration 0007 adds them), and that the app stays signed in (the channel is tied to the session). |

## 11. Notes

- No sample production data is seeded. New accounts start empty and create real
  content through the UI.
- “Online now” labels are re-evaluated every 30 seconds while a screen that
  shows presence is visible, and `profiles.last_seen_at` updates arrive over
  Realtime so friends flip online/offline without reopening the app.
- Image compression runs on-device before upload; uploads show progress and can
  be cancelled.
- The widget uses `HttpURLConnection` + `org.json` on purpose: three calls, no
  extra networking dependencies, small APK and fast widget startup.
