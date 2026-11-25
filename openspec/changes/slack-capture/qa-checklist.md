# Capture from Slack: Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** tick ☐ → ☑, write Pass or Fail, link defects in Notes. IDs match business-rules.md.

**ID legend:** **H** happy · **E** edge · **X** error · **J** journey step · **R** role sweep · **C** cross-cutting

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
| Environment | staging IN, after post-deploy step `slack-app-capture-staging-in` |
| Accounts | Meera (company admin), Raj (employee; access to Rhea Family Trust and Rhea Capital LLP only), Dev (deactivated); Slack users with the same emails; Sam (Slack only, sam@contractor.io) |
| Second entity | Beta Partners, user Bo; Bo also in Alpha's Slack workspace |
| Seed data | Investors Rhea Family Trust, Rhea Capital LLP, Nadia Holdings (Alpha); Orion Pension (Beta); Asha's message in #fund-ops |
| Slack | Workspace "Alpha Capital" connected via `integration-connections`, reconnected for the new permissions, capture on |
| Automated only | Test messenger rows and crafted requests (X1, X2, X11, X12, X14, X16, E4–E6 via API): check the green Cucumber run |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1/H7 | Save a message | Raj | 1. ⋯ on Asha's message › Save to CapHive 2. Investor "Rhea" › Rhea Family Trust 3. Save | Form: "Saved to Rhea Family Trust · Open in CapHive". In CapHive, Rhea's Notes: note by Raj, today, tag `slack`, text as posted, line "Saved from Slack: #fund-ops, posted by Asha Menon, <Mon dd, yyyy> · Open in Slack" (link opens the message) | | |
| ☐ | H2 | Picker hides investors | Raj | Type "a" in Investor | Nadia Holdings never appears | | |
| ☐ | H3 | Save again updates | H1 | Save the same message, edit the text | Same note updated; still one note | | |
| ☐ | H4 | Admin switches capture on | capture off | Connection › Capture › switch on | "People in Alpha Capital's Slack can now save messages to CapHive."; Security Events entry | | |
| ☐ | H5 | Fast second save | Raj saved minutes ago | Save another message | Works (no visible change; dev may confirm no email lookup) | | |
| ☐ | H6 | Form contents | Raj | Open Save to CapHive | Text prefilled, today's date, "Posted by Asha Menon in #fund-ops" | | |
| ☐ | H8 | Command | Raj | `/caphive note Rhea Family Trust: met at the AGM, keen on Fund II` | Private: "Saved to Rhea Family Trust as a note dated <Mon dd, yyyy>. Open in CapHive"; note exists | | |
| ☐ | H9 | Help | Sam | `/caphive help` | Private usage text | | |
| ☐ | H10 | Reconnect grants permissions | old connection | Meera: Capture tab › Reconnect › approve | Switch now available; Events and Activity unchanged | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Re-check after 24h | Dev's Slack email swapped to a deactivated user (dev assist, backdate link) | Save | Refused with the no-match message | | |
| ☐ | E2 | Edited in CapHive wins | H1; Meera edits the note | Raj saves again | "That note was edited in CapHive, so it wasn't changed."; Meera's text kept | | |
| ☐ | E3 | HTML stays text | Message `<b>Rhea</b>` | Save | Note shows `<b>Rhea</b>` literally | | |
| ☐ | E4–E6 | Length and empty | — | Automated only | — | N/A | |
| ☐ | E7 | Two channels, one firm | #fund-ops and #deals connected | Save | Saved; Activity on the older connection | | |
| ☐ | E8 | Refusal logged | Sam saves | Open Activity | "Skipped · no CapHive user for sam@contractor.io" | | |
| ☐ | E9 | Not ready | old connection | Open Capture tab | "Reconnect Slack to allow saving messages into CapHive.", no switch | | |
| ☐ | E10 | Unknown type | — | Automated only | — | N/A | |
| ☐ | E11 | Past date | — | Save with date 2 weeks ago | Note dated that day | | |
| ☐ | E12 | Already saved notice | H7 | Shortcut on the same message | "Already saved to Rhea Family Trust on <date>. Saving again updates that note." | | |
| ☐ | E13 | Mentions and links | Message with @Raj and a link | Save | "@Raj Iyer"; link as "label (url)" | | |
| ☐ | E14 | Attachments | Message with 2 files | Save | Ends "(2 attachments in Slack not saved)" | | |
| ☐ | E15 | Several matches | — | `/caphive note Rhea: called back` | Form with both Rheas and the text | | |
| ☐ | E16 | No match | — | `/caphive note Zeta: hello` | Form hint "No investor you can access matches “Zeta”." | | |
| ☐ | E17 | No colon | — | `/caphive note Rhea Family Trust met at AGM` | "Use /caphive note <investor>: <text>" | | |
| ☐ | E18 | Case | — | `/caphive note rhea family trust: hi` | Saved on Rhea Family Trust | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X3 | Unconnected workspace | another workspace with the app installed but not connected | Save | "This Slack workspace isn't connected to CapHive." | | |
| ☐ | X4 | Capture off | switch off | Save | "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations." | | |
| ☐ | X5 | Two firms | Beta connects the same workspace with capture on | Save | "This Slack workspace is connected to more than one CapHive firm…" | | |
| ☐ | X6 | Paused | Pause the connection | Save | "CapHive's Slack connection needs attention…" | | |
| ☐ | X7 | Integrations off | support unticks the flag | Save | "CapHive integrations are switched off for your firm." | | |
| ☐ | X8 | Sam | — | Save | "Your Slack email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." | | |
| ☐ | X9 | Deactivated | Dev | Save | Same message with dev@alphacap.com | | |
| ☐ | X10 | Other firm's user | Bo | Save | Same message with Bo's email; nothing in Beta | | |
| ☐ | X13 | Non-admin toggle | Raj | Open the connection page URL | Refused | | |
| ☐ | X15 | Old permissions | not reconnected | Save | "CapHive needs extra Slack permissions to save messages. Ask a CapHive company admin to reconnect Slack." | | |
| ☐ | X17 | Inaccessible name | Raj | `/caphive note Nadia Holdings: hi` | Form hint "No investor you can access matches “Nadia Holdings”." | | |
| ☐ | X1, X2, X11, X12, X14, X16 | Signature, crafted ids, rate limit | — | Automated only | — | N/A | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Capture tab | hover ⓘ | Explains who can save and onto what | | |
| ☐ | J1.2 | Capture tab | read kinds | Note ticked; Task, Event greyed "coming soon" | | |
| ☐ | J1.3 | Capture tab | toggle | Pane updates in place with flash | | |
| ☐ | J2.1 | Slack | ⋯ › Save to CapHive | Form opens within ~2 s | | |
| ☐ | J2.2 | Slack form | type in Investor | Options appear as you type | | |
| ☐ | J2.3 | Slack form | Save | Confirmation view with the Open in CapHive link | | |

## Role Sweep

| ID | Screen / action | Company admin | Employee | Support as admin | Other-entity user | Slack user without CapHive login |
|---|---|---|---|---|---|---|
| R1 | Capture tab toggle | ✓ | ✗ | ✓ | ✗ | — |
| R2 | Save from Slack | ✓ | ✓ (own investors) | — | ✗ | ✗ |
| R3 | Pick an investor they can't see | ✗ | ✗ | — | ✗ | ✗ |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates in Slack replies | `Nov 20, 2026` style | | |
| ☐ | C2 | Dates in CapHive | Note date in the user's locale format | | |
| ☐ | C3 | Narrow width | Capture tab usable on mobile | | |
| ☐ | C4 | Tenant isolation | Nothing from Alpha's Slack lands in Beta | | |
| ☐ | C5 | Regression | Notes typed in CapHive unchanged; Slack posting from `integration-connections` still works | | |
| ☐ | C6 | Empty states | Capture tab text when not ready | | |
| ☐ | C11 | Names with HTML | Investor named `<b>Test</b>` shows as text in the Slack options and the note | | |
| ☐ | C12 | Security events | Capture on/off listed with advice | | |
| ☐ | C15 | Speed | Form opens in under ~2 s; never Slack's "operation timed out" | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
