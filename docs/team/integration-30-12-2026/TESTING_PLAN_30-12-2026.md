# Combined testing plan: app, server, firmware (30-12-2026)

For: app, server and firmware teams, and the test lead.
Existing test docs: `docs/TESTING.md` (how to run), `docs/BOARD_TEST_CHECKLIST.md` (bench checklist), `docs/EMULATOR_TEST_RESULTS_29-12-2026.md` (earlier run).
Current baseline (30-12-2026): app `main` `1c54f5f`: `flutter test` 501 passed, 8 skipped, 0 failed. `flutter analyze`: no issues. Server: 636 tests pass on PostgreSQL 16 (older zip). Live app read tests: 6/6 against a local server.

Read this with the pending items in `SERVER_PENDING_REPORT.md` and `FIRMWARE_REQUEST_30-12-2026.md`.

---

## 1. Test levels

| Level               | What runs                                                            | Where                              | Needs                                     | Status                                     |
| ------------------- | -------------------------------------------------------------------- | ---------------------------------- | ----------------------------------------- | ------------------------------------------ |
| L1 Unit             | `flutter test`, server `manage.py test`                              | Any machine                        | Nothing extra                             | Passing                                    |
| L2 Demo integration | `integration_test/` with `USE_FAKE_AUTH=true` / `USE_FAKE_DATA=true` | iOS simulator, Android emulator    | Flutter, simulator                        | Passing (production flow fixed 30-12-2026) |
| L3 Live server      | `test/live_server_test.dart`, `integration_test/live_app_test.dart`  | Test server with a seeded database | Server URL, test accounts, access token   | Reads pass; writes not run                 |
| L4 Bench Bluetooth  | Phone app against a real Receiver, TX, FR2, Gateway, FR1             | Bench with real hardware           | Hardware, firmware, key fingerprint match | Not run                                    |
| L5 Field-like       | Full flow: Give Life, replace, release, reset, transfer, pump        | Test server + bench + printer      | All of the above                          | Not run                                    |

Rule: a level passes only when the level below passes. Do not run L4 until L3 reads pass. Do not run L5 until each L4 area passes.

---

## 2. Test areas and what each must prove

Each area lists the test, the expected result, and the blocker.

### A. Login and roles
- Customer: email, OTP, tokens. Expected: OTP screen, then Home.
- Staff: email and password, no OTP. Expected: Customers tab for dealer, executive.
- Refused roles (technician, superadmin): expected message to use the other app.
- Blocker: none for demo. Live needs seeded accounts for each role.

### B. Transfer ownership (decided 30-12-2026)
- Request, then confirm with OTP. Expected: sites and devices move; holder keeps login; family removed.
- Wrong code: refused. Expired code: refused. Reused code: refused. Same Idempotency-Key again: no change.
- Status: server routes and app code-entry (APP-11, PR #208) built. Blocker: live run against server, not done.

### C. Device registration (production)
- Give Life: type, Bluetooth scan, read identity, create, write, read back, print label.
- Expected: one number used per create; success saved on phone.
- Blocker: server Bluetooth name and `enc_uid` sent by create (server answered; verify live). Bench Receiver for write-back.

### D. Reset, replace, release
- Replace: `old_unit` asked before the number is written; `can_replace` read first.
- Release: `cleared: true` only after clear reply.
- Reset: refused on a never-cleared unit (`device_not_cleared`).
- Blocker: server live test (Q7 release); bench for clear reply.

### E. Receiver Bluetooth config and pump
- Config identity link: check, set, clear, mismatch. Expected: consistent for factory record (Q1).
- Pump start and stop over Bluetooth and internet. Expected: result code shown; status poll until deadline.
- Blocker: Q1 answer (APP-2); Q2 length (APP-3); SERVER-10 bench Receiver (APP-6).

### F. Level, alerts, freshness
- "No data" only when server state is COMM_LOSS or WAIT_FRESH. Stale OK reading shows as live (server must not keep OK when data is old).
- Alerts poll 30 s; no overlap.
- Blocker: SERVER-8 confirm; live transmitter with a reporting interval.

### G. Other devices (in scope, D2)
- TX: advertisement detected in Nearby (company ID 0x2ED0, Origin24).
- FR2 and Gateway: phone services (after Q6 frame lists).
- Blocker: Q5, Q6, Q2.

### H. Wi-Fi (in scope, D1)
- Write Wi-Fi to Receiver over Bluetooth (0x11). Expected: result OK; Receiver joins network.
- Blocker: Q3 frame layout.

### I. Customer and staff writes (live)
- Sites, devices, settings, family, transfer (after B). Expected: the server saves, app shows the new state on refresh.
- Blocker: live run (APP-8, APP-10). Needs a seeded customer and staff account.

### J. Errors and weak signal
- No network: retry for GET and Idempotency-Key requests only; token refusal signs out.
- Captive portal, timeout, 5xx: keeps session, shows Try again.
- Bluetooth lost link: shows Reconnect; command re-signed once if challenge moved.
- Blocker: none for demo; bench for Bluetooth parts.

---

## 3. Details needed, by area

For each: what, an example, options with pros and cons, and who provides it.

### 3.1 Test server

**Needed.** URL, database with seed data, MQTT broker reachable from the Receiver, `PUMP_COMMANDS_ENABLED`, `BLE_APP_KEY_HEX` set (fingerprint only in docs).

**Example.** `API_ORIGIN=https://test.example` with `PUMP_COMMANDS_ENABLED=true`.

| Option                                      | Pros                        | Cons                                    |
| ------------------------------------------- | --------------------------- | --------------------------------------- |
| A. Shared test server, owned by server team | Real environment; one place | Others may change data during test      |
| B. Local server per tester (PostgreSQL 16)  | Isolated; repeatable        | Setup time; not the same as deployed    |
| C. Production server                        | Real data                   | Never for tests; risk of real customers |

**Recommendation.** A for L3 and L5, B for developers. Never C.

**Provider.** Server team.

### 3.2 Test accounts

**Needed.** One account per role: parent_user, child_user, dealer, dealer_executive, executive, production. Each with a known password (stored in the team's password manager, not in docs) and, for customers, a working inbox.

**Example.** `dealer@test...` (dealer), `prod@test...` (production).

| Option                             | Pros              | Cons                     |
| ---------------------------------- | ----------------- | ------------------------ |
| A. Seeded accounts per role        | Covers every rule | Setup per environment    |
| B. Create accounts in the test run | Fresh each time   | Slow; needs admin rights |

**Recommendation.** A. Keep the test inboxes reachable for OTP.

**Provider.** Server team. Inbox owner: project.

### 3.3 Receiver hardware and firmware

**Needed.** One Receiver on the bench: firmware version, serial number, Bluetooth name, factory record state (blank or set), key fingerprint result. Two Receivers: one blank, one with a factory record (Q1).

**Example.** Receiver v1.2.1, blank; Receiver v1.2.1, factory record present.

| Option                | Pros           | Cons                           |
| --------------------- | -------------- | ------------------------------ |
| A. Real Receivers     | True behaviour | Limited number; setup          |
| B. Firmware simulator | No hardware    | Misses timing and radio issues |

**Recommendation.** A for L4 and L5; B for early checks.

**Provider.** Firmware team (hardware), test lead.

### 3.4 TX, FR2, Gateway, FR1

**Needed.** One of each device type on the bench with its firmware version and serial. Gateway reply lengths measured (Q2).

**Example.** Gateway with settings write of 178 bytes (AQGW) and result.

| Option           | Pros          | Cons                          |
| ---------------- | ------------- | ----------------------------- |
| A. Real devices  | Proves frames | Hardware needed for each type |
| B. Only TX first | Faster start  | Gateway and FR2 later         |

**Recommendation.** A, TX first, then FR2 and Gateway (D2).

**Provider.** Firmware team.

### 3.5 Phones and printer

**Needed.** iOS device and Android device with the app builds (`customer` and `staff` flavors). Paired 58 mm ESC/POS printer for label printing (Android only).

**Example.** iPhone running `staff` flavor with `BLE_CONFIG=true`.

| Option                      | Pros                        | Cons                     |
| --------------------------- | --------------------------- | ------------------------ |
| A. Physical iOS and Android | Bluetooth works as in field | Devices to maintain      |
| B. Simulator and emulator   | Fast; no hardware           | No Bluetooth; no printer |

**Recommendation.** A for L4 and L5. B for L2.

**Provider.** App team.

### 3.6 Email for OTP

**Needed.** A working mailbox for each test customer and the holder in transfer tests. The server must send from a sender the mailbox accepts.

**Example.** `holder@test...` receives the 6-digit code.

| Option                     | Pros                     | Cons              |
| -------------------------- | ------------------------ | ----------------- |
| A. Real test inboxes       | Proves delivery          | Need access       |
| B. Mail catcher (dev SMTP) | Codes visible to testers | Not real delivery |

**Recommendation.** A for L5, B for L3.

**Provider.** Server team.

### 3.7 Network and MQTT

**Needed.** Receiver can reach the MQTT broker from its network; server can reach the same broker. Weak-signal test: a way to drop the phone connection (airplane mode, or a proxy that times out).

**Example.** Receiver on Wi-Fi reaches `mqtt` on the test server; status reaches the app in 30 s.

| Option                          | Pros                     | Cons                 |
| ------------------------------- | ------------------------ | -------------------- |
| A. Test network with the broker | Real path                | Setup                |
| B. Proxy that drops or delays   | Repeatable failure tests | Not the real network |

**Recommendation.** A for normal path, B for weak-signal tests.

**Provider.** Server team and test lead.

### 3.8 Keys and fingerprints

**Needed.** Server key fingerprint (method and value), firmware key fingerprint, and a note of the procedure. No key values.

**Example.** Fingerprint `ab12…` on both sides (illustrative).

| Option                 | Pros                   | Cons                                |
| ---------------------- | ---------------------- | ----------------------------------- |
| A. Fingerprint compare | No key leaves the team | Needs the same method on both sides |
| B. Full key compare    | Certain                | Key exposure risk; not allowed      |

**Recommendation.** A only.

**Provider.** Server team and firmware team (SERVER-5, Q7).

### 3.9 Bench checklist and evidence

**Needed.** For each L4 and L5 test: date, build (app commit, server commit, firmware version), device serials, result, screenshot or log, and tester name.

**Example.** `2027-01-05, app 1c54f5f, server <commit>, Receiver v1.2.1 SN …, pump start OK, log attached`.

| Option                              | Pros                 | Cons         |
| ----------------------------------- | -------------------- | ------------ |
| A. Shared results table in the docs | Visible to all teams | Manual entry |
| B. Test tool export                 | Automatic            | Not set up   |

**Recommendation.** A now. Keep serials; never keys or tokens in evidence.

**Provider.** Test lead.

---

## 4. Entry and exit criteria

**Entry to L4 (bench).**
- L1 all pass on the commit under test.
- L3 reads pass against the test server.
- Q1, Q2, Q7 answered.
- Receiver key fingerprint match recorded (SERVER-5).

**Exit for release.**
- L1 and L2 pass.
- L3 reads and writes pass.
- L4 pass for: Give Life, pump, config, replace, release, reset, transfer (after SERVER-17).
- No open critical item in SERVER_PENDING_REPORT or FIRMWARE_REQUEST.

---

## 5. Order of work

1. Server: commit the tree (SERVER-6), repo check (SERVER-16), seed test accounts and server (3.1, 3.2).
2. Firmware: answer Q1, Q2, Q7; send bench Receivers (3.3).
3. App: run L3 writes once server is seeded (APP-8, APP-10).
4. Bench: L4 per area in section 2 order.
5. Transfer last: live run after server test environment is up.

---

## 6. Warnings

- Do not write keys, tokens, passwords or `.env` content in this plan or in evidence.
- Do not run any test that writes to production data.
- Do not run live writes against a server that has real customers.
