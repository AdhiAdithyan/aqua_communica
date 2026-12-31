# AQUA COMMUNICA app: documentation index

## What the app is

AQUA COMMUNICA is a Flutter app for Android and iOS. It shows water tank levels and alerts from AQUA devices, lets users start and stop pumps over the internet or over Bluetooth, and gives staff tools to register devices and manage customers.

The same code base builds two apps, called flavors. Each flavor allows a different set of user roles (see `lib/core/config.dart`, `AppFlavor.allows`).

| Flavor | App name on the phone | Android application id | iOS bundle id | Who signs in |
|---|---|---|---|---|
| `customer` | AQUA COMMUNICA | `in.co.softland.aquacommunica` | `in.co.softland.aquacommunica` (per `CLAUDE.md`; not checked in the iOS project files) | parent_user and child_user (customers) |
| `staff` | AQUA Staff | `in.co.softland.aquacommunica.staff` | `in.co.softland.aquacommunica.staff` | executive, dealer, dealer_executive, production |

The Android ids come from `android/app/build.gradle.kts` (`applicationId`, and `applicationIdSuffix = ".staff"` on the staff flavor). The iOS staff bundle id and display name are set in the iOS build configurations (see `CLAUDE.md`, section Flavors).

The app version in `pubspec.yaml` is `1.0.0+1`. The Dart SDK constraint is `^3.14.0`.

## How to run

The flavor is chosen with `--flavor` on Android. The app reads its server and demo settings from `--dart-define` values (`lib/core/config.dart`).

```
# Customer app, real login and live data
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server>

# Customer app, offline demo (any password, OTP 1234)
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true

# Staff app, offline demo (any password, no OTP; demo accounts for the production, dealer and executive roles)
flutter run --flavor staff --dart-define=USE_FAKE_AUTH=true

# Unit and widget tests
flutter test
```

A release build without `API_ORIGIN` fails with an error when the HTTP client is built (`lib/core/api_client.dart`, `AppConfig.originMissingInRelease`).

On iOS the flavor comes from the Xcode scheme or configuration, not from `--dart-define=APP_FLAVOR` (see `CLAUDE.md`).

Other `--dart-define` settings are listed in `docs/ARCHITECTURE.md`.

## Documents in this folder

| Document | What it covers |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Flavors, sign-in flows, roles and permissions, screens per role, state management, HTTP and token handling, data sources, weak-signal behaviour, staff license |
| [CODE_TREE.md](CODE_TREE.md) | Directory tree of `lib/`, `test/` and `integration_test/` with one line per file |
| [API.md](API.md) | Server endpoints used by the app |
| [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md) | Customers API used by the staff app |
| [BLUETOOTH.md](BLUETOOTH.md) | Receiver and device Bluetooth protocol as used by the app |
| [TESTING.md](TESTING.md) | Test suites, live server tests and device tests |
| [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md) | Building, signing and releasing both flavors |
| [user-guides/ACCOUNT_HOLDER.md](user-guides/ACCOUNT_HOLDER.md) | User guide for customers (parent and child accounts) |
| [user-guides/STAFF.md](user-guides/STAFF.md) | User guide for staff roles |

## Related files outside this folder

- `CLAUDE.md` (repository root): working rules, flavor and role summary, run commands.
- `pubspec.yaml`: package list. `aqua_codec` is a path dependency on `../aqua_kit/dart`, and `sil_license` is a path dependency on `packages/sil_license`.
- `analysis_options.yaml`: includes `package:flutter_lints/flutter.yaml`.
