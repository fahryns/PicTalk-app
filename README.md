# PicTalk

Private photo sharing for friends and small groups — Flutter + Supabase, with a
native Android home-screen widget.

[![Download APK](https://img.shields.io/badge/Download-APK%20v1.0.0-84cc16?style=for-the-badge&logo=android&logoColor=black)](https://github.com/fahryns/PicTalk-app/releases/latest)

**Download the latest build:** <https://github.com/fahryns/PicTalk-app/releases/latest>

## Install on Android

1. Open the [latest release](https://github.com/fahryns/PicTalk-app/releases/latest).
2. Download the `.apk` file from the **Assets** section.
3. Open the downloaded APK.
4. If Android asks, allow **Install unknown apps** for your browser or file manager.
5. Tap **Install**, then **Open**.

Newer versions always appear at the top of the
[Releases](https://github.com/fahryns/PicTalk-app/releases) page. Install the new
APK over the old one to update.

## What you can do

- Share photos with one friend or a whole group, with multi-photo and
  multi-recipient sending and a partial-failure report.
- React and comment in real time; comments stay attached to each photo.
- Follow friends, see who is online, and keep favorites handy.
- Browse memories by date and conversation.
- Put the newest photo on your home screen with the **small** or **large**
  widget: live feed, offline cache, refresh button, and in-widget reactions.
- Get push notifications for photos, reactions, comments and friend requests.

Dark, compact, mobile-first UI with a lime accent.

## The widget

The widget is native Kotlin (`AppWidgetProvider` + `RemoteViews` + WorkManager),
so it keeps working when Flutter is closed. Choose **Everyone**, one friend, or
one private group as the source; long-press the home screen → **Widgets** →
**PicTalk**.

## Built with

Flutter 3.50 / Dart 3.14 · Riverpod 3 · GoRouter · Supabase (Auth, Postgres,
Storage, Realtime, RLS) · Firebase Cloud Messaging · Kotlin widgets.

## Documentation

- [Setup & development guide](docs/SETUP.md) — Supabase migrations, Edge
  Functions, FCM, configuration, building, widget internals, security model.
- [Smoke test checklist](SMOKE_TEST.md) — end-to-end checks for a device.

## Notes

- No production data is seeded; new accounts start empty.
- The APK is built from this repository with the Supabase project configured at
  build time.
- This repository contains no secrets: `env.json`, service-role keys, FCM
  service accounts and `google-services.json` are git-ignored.
