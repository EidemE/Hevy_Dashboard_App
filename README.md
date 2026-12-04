# Hevy Dashboard
![Version](https://img.shields.io/github/v/release/eideme/hevy_dashboard_app)
[![Docker](https://img.shields.io/badge/Docker-Hub-2496ED?logo=docker&logoColor=white)](https://hub.docker.com/r/eideme/hevy-dashboard-app)
[![Android APK](https://img.shields.io/badge/Android-APK-34A853?logo=android&logoColor=white)](https://github.com/EidemE/Hevy_Dashboard_App/releases/latest)

![Hevy Dashboard Banner](assets/banner.png)

Hevy Dashboard is a Flutter app that turns your Hevy workout exports into a clean, interactive statistics dashboard. Import your Hevy CSV and explore your training history, trends, and progress in one place.

This application does not require an Hevy Pro (premium paid) account; it uses an Hevy export feature available to all accounts.

## Features

- Import Hevy CSV exports
- Global training stats (sessions, volume lifted, sets, etc.)
- Exercise-level charts and progress tracking
- Monthly overview and performance comparisons
- Responsive layout (mobile and web)

## Screens

The app focuses on three areas:

- Dashboard overview
- Exercise analytics
- Monthly statistics

## Download

- **Android (APK):** attached to every [GitHub release](https://github.com/EidemE/Hevy_Dashboard_App/releases/latest) as `hevy-dashboard-vX.Y.Z.apk`
- **Web (Docker Hub image):** https://hub.docker.com/r/eideme/hevy-dashboard-app

The app is no longer distributed on the Google Play Store. GitHub releases are the only official source for the Android app.

### Installing the Android APK

1. On your phone, download `hevy-dashboard-vX.Y.Z.apk` from the [latest release](https://github.com/EidemE/Hevy_Dashboard_App/releases/latest).
2. Open the file. When Android asks, allow your browser or file manager to install unknown apps.
3. Open the app and import your Hevy CSV export.

To verify the download, compare its SHA-256 checksum with the `.sha256` file attached to the same release.

**Updating:** the app does not update itself. Download the APK from a newer release and install it over the current version; your data is kept.

**Coming from the Play Store version:** the Play Store build is signed with a different key, so Android refuses to install the APK over it. Uninstall the Play Store version first, install the APK, then import your Hevy CSV again (imported data is stored on the device and is removed with the app).

### Web

For the web version, hosting remains your responsibility.

## Informations

No data is collected or stored outside of your application's local and personal environment.
Nothing is transmitted to a server outside your environment.

This app is free, open-source and is not official or affiliated with Hevy Studios.

## License

MIT License. See [LICENSE](LICENSE).
