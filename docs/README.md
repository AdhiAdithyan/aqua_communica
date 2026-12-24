# AQUA COMMUNICA app documents

Documents for the AQUA COMMUNICA mobile app (Flutter, Android and iOS). They describe the app as built on `main`. When the code and a document differ, the code is right: fix the document.

| Document                                                                                       | For                               | What it holds                                                                       |
| ---------------------------------------------------------------------------------------------- | --------------------------------- | ----------------------------------------------------------------------------------- |
| [SRS.md](SRS.md)                                                                               | Everyone                          | Software requirements: scope, roles, functions, rules, non-functional needs         |
| [WIREFRAMES.md](WIREFRAMES.md)                                                                 | Design, test                      | Screen layouts per flavor and role                                                  |
| [UI.md](UI.md)                                                                                 | Design, developers, test          | Look and feel, tokens, tabs per role, screen inventory, shared components, states   |
| [FLOWCHARTS.md](FLOWCHARTS.md)                                                                 | Developers, test                  | Sign-in, navigation, pump commands, Bluetooth, polling, token refresh               |
| [CODE_TREE.md](CODE_TREE.md)                                                                   | Developers                        | Source layout, what each file does, how the layers connect                          |
| [API.md](API.md)                                                                               | Developers, server team           | Every server call the app makes, with request and response shapes                   |
| [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md)                                               | Server team                       | Contract for the customers API that the server still has to build                   |
| [BACKEND_MISMATCHES.md](BACKEND_MISMATCHES.md)                                                 | Developers, server team           | Differences between the web server source and the app, with status                  |
| [BACKEND_MISMATCHES_24-12-2026.md](BACKEND_MISMATCHES_24-12-2026.md)                           | Firmware, app and web developers  | Mismatches with the 24-12 server zip: fixes, pros and cons per developer            |
| [OPEN_ISSUES.md](OPEN_ISSUES.md)                                                               | Developers, firmware, server team | Open items: firmware and server needs, app fixes still to do, decisions             |
| [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md)                                     | Firmware, server team             | What each team must change to close the open items                                  |
| [APP_FIXES.md](APP_FIXES.md)                                                                   | Developers                        | App fixes: done, open, blocked by another team                                      |
| [OPEN_ITEMS_REPORT.md](OPEN_ITEMS_REPORT.md)                                                   | Everyone                          | Detailed report: every open item with examples, options, pros and cons              |
| [FIRMWARE_SERVER_APP_REPORT.md](FIRMWARE_SERVER_APP_REPORT.md)                                 | Firmware, server, app teams       | Per-team report: what each side must provide, with examples, options, pros and cons |
| [audits/APP_DEVELOPER_AUDIT_24-12-2026.md](audits/APP_DEVELOPER_AUDIT_24-12-2026.md)           | Developers                        | Server team audit for the app (24-12), copied with corrections                      |
| [audits/FIRMWARE_DEVELOPER_AUDIT_24-12-2026.md](audits/FIRMWARE_DEVELOPER_AUDIT_24-12-2026.md) | Firmware teams                    | Server team audit for firmware (24-12), copied with corrections                     |
| [audits/FIRMWARE_QUESTIONS_24-12-2026.md](audits/FIRMWARE_QUESTIONS_24-12-2026.md)             | Firmware teams                    | Questions the server needs answered (24-12), copied with corrections                |
| [DEVELOPER_HANDOFF.md](DEVELOPER_HANDOFF.md)                                                   | Developers, server team           | Handoff: task status, open items, hardware checks, commands                         |
| [TESTING.md](TESTING.md)                                                                       | Developers, test                  | Automated tests, demo accounts, manual test checklist                               |
| [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md)                                                   | Developers                        | Flavors, build commands, settings, release steps                                    |
| [user-guides/](user-guides/)                                                                   | End users, support                | How each kind of user works with the app                                            |

## User guides

| Guide                                                   | Role                                | App            |
| ------------------------------------------------------- | ----------------------------------- | -------------- |
| [Account holder](user-guides/ACCOUNT_HOLDER.md)         | parent_user                         | AQUA COMMUNICA |
| [Family member](user-guides/FAMILY_MEMBER.md)           | child_user                          | AQUA COMMUNICA |
| [Dealer and executive](user-guides/DEALER_EXECUTIVE.md) | dealer, executive, dealer_executive | AQUA Staff     |
| [Production](user-guides/PRODUCTION.md)                 | production                          | AQUA Staff     |

## Sources

- AQUA API specification v1.1 (`../aqua_kit/specs/`): data API (section 12), screen rules (section 15), Receiver Bluetooth (section 16).
- AQUA phone–device interface v0.9 (`../aqua_kit/specs/AQUA_PHONE_DEVICE_INTERFACE_v0.9.md`): Bluetooth frames and result codes.
- Briefs in `../aqua_kit/briefs/`.
- The live server's APK API (`/AQUACOMMUNICA/apk/...`) for sign-in and device registration.
