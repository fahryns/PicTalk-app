# PicTalk manual smoke test

Run this checklist on a physical Android device after deploying the backend and
building the APK. It covers every user-visible flow, including the native widget
and push notifications. Automated coverage lives in `test/`; this file covers
the parts that need real Supabase, Firebase and Android services.

## 0. Before you start

```bash
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=env.json
```

Prerequisites:

- [ ] All nine migrations applied in filename order.
- [ ] `widget-feed`, `widget-react` and `send-push` deployed.
- [ ] `PUSH_WEBHOOK_SECRET` + `FCM_SERVICE_ACCOUNT_JSON` set.
- [ ] Vault `push_webhook_url` + `push_webhook_secret` set and the
      `notifications_push_webhook` trigger exists (migration 0008).
- [ ] Auth email provider enabled.
- [ ] `com.pictalk.pictalk://login-callback` in Auth → URL Configuration.
- [ ] Firebase Android app configured (dart-define options or
      `google-services.json` + plugin).
- [ ] Two test accounts on two devices/emulators (A and B), optionally a third
      account C that is **not** a friend.

Record the app version and device model at the top of your test run.

## 1. First launch and auth

- [ ] Fresh install without `env.json` shows the Setup screen, not a crash.
- [ ] With env configured, splash → login screen appears.
- [ ] Register a new account: profile is created, no error.
- [ ] Password shorter than 8 characters is rejected with `Minimal 8 karakter`.
- [ ] One-character username is rejected; a two-character username is accepted.
- [ ] Username availability rejects a duplicate and accepts a free one.
- [ ] Email confirmation (if enabled) opens PicTalk and signs in.
- [ ] Login with a wrong password shows a readable error.
- [ ] Kill and reopen the app: the session persists.
- [ ] Forgot password sends a link; the link opens `/reset-password`, saving a
      new password works and the old password stops working.
- [ ] Logout returns to login and clears cached private data.

## 2. Profile

- [ ] Edit display name, username and bio; changes persist after restart.
- [ ] Upload an avatar; it appears in the header, friends list and photo cards.
- [ ] Avatar is visible from account B after a refresh; the online badge is a
  small corner dot (green only while online) and flips live when B leaves or
  returns.
- [ ] File/URL validation errors are readable.

## 3. Friends

- [ ] Account A searches for B by username and by display name.
- [ ] A sends a request; B receives it under Requests.
- [ ] B accepts; both see each other under Friends.
- [ ] A rejects a second request; it disappears from Requests.
- [ ] Remove a friend; both lists update.
- [ ] Favorite/unfavorite a friend; the state survives restart.
- [ ] Search filters (All / Online / Favorites / Recent) return correct rows.
- [ ] With B backgrounded for over five minutes, B shows offline; when B
      returns, B shows “Online now” within one minute without manual refresh.
- [ ] Account C cannot see A/B friendship rows through the UI.

## 4. Groups

- [ ] Create a private group with A as owner and B as member.
- [ ] C cannot find the group by search and cannot open its deep link.
- [ ] Group detail shows members, roles and the latest photos.
- [ ] Owner promotes B to admin, then demotes B.
- [ ] Admin can invite a friend, remove a member and rename the group.
- [ ] A regular member cannot see owner-only actions.
- [ ] Transfer ownership; the old owner becomes a member.
- [ ] Leave the group; the group disappears for that user.
- [ ] Removed/left members can no longer read the group feed or storage.

## 5. Upload and feed

- [ ] Camera upload works; permission prompts are handled.
- [ ] Gallery upload accepts multiple photos; the selected count is shown.
- [ ] “Send to” accepts multiple friends and groups; send stays disabled until
  at least one photo and one recipient are selected.
- [ ] One send delivers every photo to every selected recipient; a failed
  recipient is listed while successful deliveries still appear.
- [ ] Large images are compressed; upload progress is visible and reaches 100%.
- [ ] Add a caption; it appears on the card and in full view.
- [ ] Delete a photo; it disappears for every member and the files are gone.
- [ ] Post to a direct friend conversation and to a group.
- [ ] Feed is newest-first for both sender and recipient.
- [ ] Pull-to-refresh works.
- [ ] Empty state appears when there are no photos.
- [ ] Offline upload shows a readable error and does not create a half row.

## 6. Photo viewer, reactions and comments

- [ ] Tap a card: full-size image loads (signed URL), not the thumbnail.
- [ ] All five reactions (`❤️ 😂 🔥 😍 👏`) toggle for the same user.
- [ ] Switching reaction updates counts for both users.
- [ ] Reaction counts persist after restart.
- [ ] Add a comment; both users see it in order and without reopening the photo.
- [ ] Your own comment appears immediately as “Sending…” and becomes a normal
  comment when the server accepts it.
- [ ] With the network blocked, sending a comment removes the optimistic row and
  shows an error.
- [ ] Comment length validation and empty-comment prevention work.
- [ ] Comment author can delete; photo sender can delete any comment.
- [ ] Photo sender can delete the photo; non-senders cannot.
- [ ] Unauthenticated users cannot fetch `photos` rows or storage objects.

## 7. Memories

- [ ] All / month / last 30 days / year filters return the expected photos.
- [ ] Conversation filter narrows to one friend or group.
- [ ] Empty states are clear.
- [ ] Old and current photos open in the viewer.

## 8. Notifications and push

- [ ] In-app notification list shows friend requests, accepts, photos,
      reactions, comments and group invites.
- [ ] Mark one read and mark all read; unread badge updates.
- [ ] Delete a notification.
- [ ] With the app backgrounded, B receives a push for A’s new photo.
- [ ] With the app foregrounded, a SnackBar appears and its action opens the
      correct photo/conversation.
- [ ] Notification permission denial does not crash the app.
- [ ] `device_tokens` contains one row per device; signing out removes it.
- [ ] A stale/deleted FCM token is cleaned up by `send-push`.

## 9. Android widget

- [ ] Long-press home → add both the small and large PicTalk widgets.
- [ ] Widget config screen opens; choosing All / Friend / Group saves.
- [ ] “One friend” shows the newest PAP from the 1:1 conversation with that
  friend, not photos authored by them in other groups.
- [ ] Switching sources rapidly does not blank the screen; the final choice wins
  and the widget ends on that source.
- [ ] “Refresh widget now” shows loading feedback, repaints the home-screen
  widget, and reports success or a readable error.
- [ ] Small widget shows the newest photo, sender and three reactions.
- [ ] Large widget shows source, caption, five reactions, counts and refresh.
- [ ] Tapping the photo opens the correct photo screen while signed in.
- [ ] Tapping a friend/group source opens the correct conversation.
- [ ] In-widget reaction updates the count in the app and survives refresh.
- [ ] Refresh button updates the photo without opening the app.
- [ ] Turn off network, reopen the launcher: cached thumbnail still renders.
- [ ] After the app is force-stopped, the periodic worker still refreshes.
- [ ] While signed out, the widget shows “Open PicTalk to sign in”.
- [ ] Sign in again: widget updates without re-adding it.
- [ ] Source preference changed in Flutter is reflected in the widget.

## 10. Security and negative checks

- [ ] Account C cannot call `toggle_reaction` on A/B photos.
- [ ] Account C cannot insert photos into a conversation they are not in.
- [ ] Account C cannot read or write `widget_preferences` through PostgREST.
- [ ] An authenticated user cannot update `profiles.streak_count`,
      `notifications.title` or `photos.caption` directly via PostgREST.
- [ ] Favoriting a non-friend via PostgREST is rejected.
- [ ] Realtime events do not leak rows from private groups C is not in.
- [ ] No service-role key or FCM service account is present in the APK.

## 11. Release build

- [ ] Replace the debug signing config with a real upload key.
- [ ] `flutter build appbundle --release --dart-define-from-file=env.json`
      succeeds.
- [ ] Install the release build and repeat sections 1, 5, 8 and 9.
- [ ] Confirm ProGuard/R8 did not break Firebase or WorkManager.
