# Simulated Systems: Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Mock API and simulated sign-in (Phase 1)](#1-mock-api-and-simulated-sign-in--phase-1)
- [2. Console, rules, faults and reset (Phase 2)](#2-console-rules-faults-and-reset--phase-2)
- [3. Contract checks (Phase 3)](#3-contract-checks--phase-3)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Mock API and<br/>simulated sign-in"]
    end
    subgraph P2["Phase 2"]
        G2["2 Console, rules,<br/>faults, reset"]
    end
    subgraph P3["Phase 3"]
        G3["3 Contract checks"]
    end
    G1 --> S["simulated-systems"]
    G2 --> S
    G3 --> S
```

- **ID legend:** **H** happy path · **E** edge case · **X** error case.
- **Spec short name:** **SS** = integrations/simulated-systems.
- WebMock blocks every outbound request in all scenarios, so a request that tried the network fails the scenario.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on |
| Entity | Beta Partners | Integrations on, has its own simulated Slack connection |
| User | Meera Shah | Alpha company admin |
| User | Bo Lee | Beta company admin |
| Slack starting data | `seed.yml` | one Channel `#simulated` (id `CSIM00001`), no Messages |
| Slack record rules | `schema.yml` | Channel: name (required, ≤ 80), kind (public / private); Message: text (≤ 40,000), blocks (JSON), channel (required) |
| Clock | Nov 20, 2026 10:00 IST | |

---

## 1. Mock API and simulated sign-in (Phase 1)

Feature: `features/integrations/simulated_systems.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Simulated sign-in creates the connection | Meera on Simulators › Slack | Create simulated Slack connection; on the simulated permission page picks #simulated, Allow | Page marked "Simulated", no password field; the normal callback creates "Slack · #simulated (simulated)" Connected; the mock answered `oauth.v2.access` with Slack's response shape; the simulated system holds the seed Channel and no Messages | SS: Allow; SS: Created with starting data | simulated_systems |
| H2 | Test message through the mock | H1's connection | Meera clicks Send test message | `SlackClient` posted to `https://hooks.slack.com/services/TSIM…`; the mock stored Message "CapHive is connected to this channel." in #simulated; Activity "Test message · Delivered"; flash "Test message sent"; no outbound request | SS: Slack test message on a simulated connection | simulated_systems |
| H4 | API call logged and masked | H2 | Meera opens the console's API log | Newest row: POST, status 200, body `ok`; the URL shows `/services/TSIM…/BSIM…/***` (secret masked) | SS: Call logged and masked | simulated_systems |
| E6 | Records separate per connection | Two simulated Slack connections for Alpha | Test message on the first | Message only in the first's Messages tab | SS: Records are separate per connection | simulated_systems |
| E7 | Kept after disconnect | Simulated connection with 2 Messages | Removed (disconnected) | Console still lists 2 Messages | SS: Kept after disconnect | simulated_systems |
| E8 | A real connection never uses the mock | Real Slack connection (WebMock stub for the real webhook) | Test message | Request reached the stubbed hooks.slack.com; no simulated record or API log row created | SS: A real connection never uses the simulated system | simulated_systems |
| E9 | Cancel on the simulated page | Meera on the simulated permission page | Cancel | "Connection cancelled. Nothing was saved." | SS: Cancel | simulated_systems |
| E13 | Vendor-format ids | H2 | Inspect the stored Message | external id matches `\d{10}\.\d{6}`; Channel id matches `C[A-Z0-9]{8}` | SS: Vendor-format ids | simulated_systems |
| E15 | Code used twice | H1's code already redeemed | Exchange it again | Mock answers `invalid_code`; no second connection | SS: Code used twice | simulated_systems |
| X1 | No request leaves CapHive | H1–H2 run with WebMock blocking all | — | No WebMock violation raised; transport handled every request in process | SS: Slack test message on a simulated connection | simulated_systems |
| X2 | Empty message | Simulated connection | The client posts a webhook body with no text (driven through `SlackClient#post_webhook`) | Mock 400 `no_text`; client raises Rejected; Activity "Slack rejected the message"; connection Connected | SS: Empty message | simulated_systems |
| X3 | Revoked token | Simulated connection removed | A call with its old token to `auth.revoke` | Mock `invalid_auth` | SS: Revoked token | simulated_systems |
| H8 | Mock caller signs like Slack | Slack's documented example: signing secret `8f742231b10e8888abcd99yyyzzz85a5`, timestamp `1531420618`, body `token=xyzz0WbapA4vBCDEFasx0q6G&team_id=T1DC2JH3J&team_domain=testteamnow&channel_id=G8PSS9T3V&channel_name=foobar&user_id=U2CERLKJA&user_name=roadrunner&command=%2Fwebhook-collect&text=&response_url=https%3A%2F%2Fhooks.slack.com%2Fcommands%2FT1DC2JH3J%2F397700885554%2F96rGlfmibIGlgcZRskXaIFfN&trigger_id=398738663015.47445629121.803a0bc887a14d10d2c447fce8b6703c` (Slack's "Verifying requests with the signing secret" page; verified by computing the HMAC) | `SlackMockCaller` signs it | `v0=a2114d57b48eac39b9ad189dd8316235a7b4a8d21a10bd27519666489c69b503` | SS: Signs like Slack | simulated_systems |
| H9 | Console slash command | Meera; capture on for her simulated Slack; investor Rhea Family Trust | Console › Messages › Type in Slack as Meera: `note Rhea Family Trust: called about Fund II` | Signed slash command reaches CapHive's real endpoint; note saved on Rhea by Meera, tagged slack; reply shown | Console: capture tools | features/integrations/simulator_console.feature |
| H10 | Console shortcut and form | as H9; a message "Rhea wants 50L more" in #simulated | Save to CapHive on it as Meera; on the Forms tab pick Rhea, Save | CapHive's `views.open` stored as a Form; submitting sends `view_submission`; note saved; "Saved to Rhea Family Trust as a note dated …" | Console: capture tools | features/integrations/simulator_console.feature |
| X12 | Mock caller only reaches CapHive | — | Ask the caller to deliver to `https://example.com/hook` | Refused with "The mock caller only delivers to CapHive"; no request | SS: Only CapHive | simulated_systems |
| X4 | Unknown method | Simulated connection | Request to `https://slack.com/api/chat.scheduleMessage` | `{"ok":false,"error":"unknown_method"}` | SS: Unknown method | simulated_systems |

---

## 2. Console, rules, faults and reset (Phase 2)

Feature: `features/integrations/simulator_console.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | Console lists records | 3 Messages at 10:01, 10:02, 10:03 | Meera opens the console › Messages | Listed 10:03, 10:02, 10:01; tabs Channels, Messages, API log, Faults | SS: Console lists records | simulator_console |
| H5 | Reset | 4 Messages, fault "unavailable, every call" | Meera confirms Reset ("Reset Slack · #simulated (simulated)? Its records are deleted and the starting data loaded again. Faults are cleared.") | Only the seed Channel remains; API log empty; no fault; flash "Reset to starting data" | SS: Reset | simulator_console |
| H6 | Add, edit and delete a record | Console › Messages | Add "Hello from the console"; edit to "Hello again"; delete | "Record saved", "Record saved", "Record deleted"; while present, origin "console", added by Meera | SS: Add a record; SS: Edit and delete | simulator_console |
| E1 | Required field missing | Console › Channels | Add a Channel with no name | "Name is required."; nothing saved | SS: Required field missing | simulator_console |
| E2 | Too long | Console › Messages | Text of 40,001 characters | "Text is too long (at most 40000 characters)." | SS: Too long | simulator_console |
| E3 | Value not allowed | Console › Channels | Kind "shared" | "Kind must be one of: public, private." | SS: Value not allowed | simulator_console |
| E4 | Undeclared field | Console request with field `topic` | Save | Refused; nothing saved | SS: Undeclared field | simulator_console |
| E5 | Full | Simulated system with 5,000 records | Add one | "This simulated system is full (5,000 records). Reset it or delete records." | SS: Full | simulator_console |
| E10 | Every call until cleared | Fault "Temporarily down", every call | Two test messages | Both fail as temporarily unavailable (mock 503); console shows "Fault on: temporarily down (every call)"; after Clear fault: "Fault cleared" and the next test message is delivered | SS: Every call until cleared | simulator_console |
| E11 | Too many requests | Fault "Too many requests", next call | Test message | Mock 429 with `Retry-After: 30`; client raises Transient with retry_after 30; API log row shows the fault | SS: Too many requests | simulator_console |
| E14 | Values shown as text | A Message with text `<b>Hi</b> & *bold*` | Console › Messages | Shown literally, no HTML | SS: Console lists records | simulator_console |
| X5 | Field rejected | Fault "Field rejected: text", next call | Test message | Mock 400 `invalid_payload`; not stored; Activity "Slack rejected the message"; connection Connected | SS: Field rejected | simulator_console |
| X6 | Undeclared record type | Console request for record type `File` | Open / save | Not found; nothing saved | SS: Undeclared field | simulator_console |
| X7 | Access refused, next call | Fault "Access refused", next call | Test message | "Slack refused the message: CapHive's access was removed. Reconnect to fix this."; Needs reconnecting with one alert; fault used up; API log shows 404 `no_service` | SS: Access refused, next call | simulator_console |
| X8 | Console for a real connection | Alpha's real Slack connection | Meera requests its console URL | Refused (not found) | SS: Not for real connections | features/security/integrations_simulated_systems.feature |
| X9 | Another firm's console | Beta's simulated connection | Meera requests its console | Refused | SS: Not for another firm | features/security/integrations_simulated_systems.feature |
| X10 | Support signed in as a client | Support signed in as Meera | Opens Beta's console; then Alpha's | Beta refused; Alpha allowed | SS: Not for another firm | features/security/integrations_simulated_systems.feature |

---

## 3. Contract checks (Phase 3)

Feature: `features/integrations/simulator_contracts.feature`.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Contract checks pass on the mock | Slack `contracts.yml` (5 checks) | Run against the mock | All 5 pass (status and body shape) | SS: Checks pass on the mock | simulator_contracts |
| E12 | Every mock declares checks | The catalogue | Checked | Every connector with a mock has schema, seed and contracts; every endpoint `SlackClient` calls has at least one contract | SS: Every mock declares checks | simulator_contracts |
| X11 | Live run skipped without credentials | No `integrations.slack.sandbox` credentials | `@contract_live` scenario runs | Reported skipped with "No Slack sandbox credentials" (not failed) | SS: Checks pass on the mock | simulator_contracts |

---

## Coverage

> **Not built in M1:** § 3 Contract checks (H7, E12, X11) — tasks phase 3; needs a staging Slack app.

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Mock API, sign-in, mock caller | 4 | 6 | 5 | simulated_systems |
| 2 Console, rules, faults, reset, capture tools | 5 | 8 | 6 | simulator_console, security/integrations_simulated_systems |
| 3 Contract checks | 1 | 1 | 1 | simulator_contracts |
| **Total** | **10** | **15** | **12** | **37 scenarios** |

All 32 spec scenarios appear in the Spec scenario column.
