# AQUA COMMUNICA app documents

Documents for the AQUA COMMUNICA mobile app (Flutter, Android and iOS). They describe the app as built on `main`. When the code and a document differ, the code is right: fix the document.

| Document                                                                                       | For                      | What it holds                                                                         |
| ---------------------------------------------------------------------------------------------- | ------------------------ | ------------------------------------------------------------------------------------- |
| [SRS.md](SRS.md)                                                                               | Everyone                 | Software requirements: scope, roles, functions, rules, non-functional needs           |
| [WIREFRAMES.md](WIREFRAMES.md)                                                                 | Design, test             | Screen layouts per flavor and role                                                    |
| [UI.md](UI.md)                                                                                 | Design, developers, test | Look and feel, tokens, tabs per role, screen inventory, shared components, states     |
| [FLOWCHARTS.md](FLOWCHARTS.md)                                                                 | Developers, test         | Sign-in, navigation, pump commands, Bluetooth, polling, token refresh                 |
| [team/](team/README.md)                                                                                 | Each development team    | Open items per team (app, server, each firmware board) and the decisions that block them |
| [CODE_TREE.md](CODE_TREE.md)                                                                   | Developers               | Source layout, what each file does, how the layers connect                            |
| [API.md](API.md)                                                                               | Developers, server team  | Every server call the app makes, with request and response shapes                     |
| [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md)                                               | Server team              | Contract for the customers API that the server still has to build                     |
| [ROLE_TEST_RESULTS_30-12-2026.md](ROLE_TEST_RESULTS_30-12-2026.md) | Developers, test | Role test results, main 0a3c381 |
| [EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md](EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md) | Developers, test | Android emulator results, main 1f56cd5 (demo) |
| [TESTING.md](TESTING.md)                                                                       | Developers, test         | Automated tests, demo accounts, manual test checklist                                 |
| [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md)                                                   | Developers               | Flavors, build commands, settings, release steps                                      |
| [user-guides/](user-guides/)                                                                   | End users, support       | How each kind of user works with the app                                              |

## User guides

| Guide                                                   | Role                                | App            |
| ------------------------------------------------------- | ----------------------------------- | -------------- |
| [Account holder](user-guides/ACCOUNT_HOLDER.md)         | parent_user                         | AQUA COMMUNICA |
| [Family member](user-guides/FAMILY_MEMBER.md)           | child_user                          | AQUA COMMUNICA |
| [Dealer and executive](user-guides/DEALER_EXECUTIVE.md) | dealer, executive, dealer_executive | AQUA Staff     |
| [Production](user-guides/PRODUCTION.md)                 | production                          | AQUA Staff     |

Earlier review documents (28–29-12-2026, mismatches, fix requests, audits, 23-12 handoff) were replaced by `team/` and removed; they remain in git history.

## Sources

- AQUA API specification v1.1 (`../aqua_kit/specs/`): data API (section 12), screen rules (section 15), Receiver Bluetooth (section 16).
- AQUA phone–device interface v0.9 (`../aqua_kit/specs/AQUA_PHONE_DEVICE_INTERFACE_v0.9.md`): Bluetooth frames and result codes.
- Briefs in `../aqua_kit/briefs/`.
- The live server's APK API (`/AQUACOMMUNICA/apk/...`) for sign-in and device registration.
