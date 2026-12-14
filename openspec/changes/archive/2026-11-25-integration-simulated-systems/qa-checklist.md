# Simulated Systems: Manual QA Checklist

> **Audience:** Testers on a deployed build. **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** tick ☐ → ☑, write Pass or Fail, link defects. IDs match business-rules.md.

**ID legend:** H happy · E edge · X error · J journey · R role · C cross-cutting

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging IN |
| Accounts | Alpha company admin (Meera), Beta company admin (Bo), a support user mapped to Alpha |
| Data | Alpha and Beta with Integrations on |
| Automated only | H8, X1, X2, X3, X4, X12, E4, E5, E15, X6, H7, E12, X11 (signing vectors, crafted requests, limits, contracts) |

## Happy Path

| ☐ | ID | What to check | Steps | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | H1 | Simulated sign-in | Simulators › Slack › Create; pick #simulated; Allow | Page says Simulated, no password; back on Simulators with "Slack · #simulated (simulated)" Connected | | |
| ☐ | H2 | Test message | Connection page › Send test message | "Test message sent"; Activity entry Delivered | | |
| ☐ | H3 | Console | Simulators row › Open console | Tabs Channels, Messages, API log, Faults; message listed | | |
| ☐ | H4 | API log | Console › API log › open the row | POST 200 `ok`; URL secret part masked; no token visible | | |
| ☐ | H5 | Reset | Console › Reset; read; confirm | Only #simulated channel left; API log empty; "Reset to starting data" | | |
| ☐ | H6 | Edit records | Add, edit, delete a message | "Record saved" ×2, "Record deleted" | | |

## Edge Cases

| ☐ | ID | What to check | Steps | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | E1 | Required | Add a channel without a name | "Name is required." | | |
| ☐ | E2 | Too long | Paste 40,001 characters into a message | "Text is too long (at most 40000 characters)." | | |
| ☐ | E3 | Allowed values | Channel kind other than public/private (via form) | "Kind must be one of: public, private." | | |
| ☐ | E6 | Separate systems | Two simulated connections; test on one | Message only on that one | | |
| ☐ | E7 | Kept after remove | Remove a connection with messages; open its console | Messages still listed | | |
| ☐ | E8 | Real connection | On a staging workspace with real Slack: test message | Arrives in real Slack; nothing in any console | | |
| ☐ | E9 | Cancel | Create; Cancel on the simulated page | "Connection cancelled. Nothing was saved." | | |
| ☐ | E10 | Every-call fault | Faults › Temporarily down, every call; two test messages; Clear | Both fail; red "Fault on…"; after Clear: "Fault cleared", next works | | |
| ☐ | E11 | Rate limited | Faults › Too many requests; test message | Fails as rate limited; API log row shows 429 with Retry-After 30 | | |
| ☐ | E13 | Ids | Look at the message id in the console | Like `1732086300.000001` | | |
| ☐ | E14 | Text shown as text | Add message `<b>Hi</b>` | Shown literally | | |

## Error Cases

| ☐ | ID | What to check | Steps | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | X5 | Field rejected | Faults › Field rejected: text; test message | "Slack rejected the message"; still Connected | | |
| ☐ | X7 | Access refused | Faults › Access refused (next call); test message | "Slack refused the message: CapHive's access was removed. Reconnect to fix this."; red banner; one alert | | |
| ☐ | X8 | Real connection console | Paste a console URL with a real connection id | Refused | | |
| ☐ | X9 | Other firm | Meera opens Beta's console URL | Refused | | |
| ☐ | X10 | Support as Meera | Open Alpha's, then Beta's console | Alpha allowed, Beta refused | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Consent page | Open | "Simulated" ribbon, workspace name, channel picker, Cancel / Allow | | |
| ☐ | J1.2 | Console | Switch tabs | Lazy tabs, no full reload | | |
| ☐ | J1.3 | Console | Add record | Form in a modal; field tooltips | | |

## Role Sweep

| ID | Action | Company admin (own firm) | Company admin (other firm) | Employee | Support mapped | Super |
|---|---|---|---|---|---|---|
| R1 | Open console | ✓ | ✗ | ✗ | ✓ | ✓ |
| R2 | Change records / faults / reset | ✓ | ✗ | ✗ | ✓ | ✓ |
| R3 | Simulated sign-in | ✓ | ✗ | ✗ | ✓ | ✓ |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C2 | Dates | Console times in the user's locale | | |
| ☐ | C3 | Narrow width | Console usable on mobile | | |
| ☐ | C4 | Tenant isolation | Nothing of Alpha visible to Beta | | |
| ☐ | C5 | Regression | Real Slack connections unaffected; Simulators page and rake tasks still work | | |
| ☐ | C11 | Names with HTML | Record values with tags show as text | | |
| ☐ | C15 | Secrets | No token, client secret or webhook secret visible anywhere | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
