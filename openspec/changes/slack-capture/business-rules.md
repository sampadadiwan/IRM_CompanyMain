# Capture from Slack: Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Capture foundation (Phase 1)](#1-capture-foundation--phase-1)
- [2. Slack shortcut and command (Phase 2)](#2-slack-shortcut-and-command--phase-2)
- [3. Tasks and calendar events (built with M1)](#3-tasks-and-calendar-events--built-with-m1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Capture foundation<br/>(Test messenger)"]
    end
    subgraph P2["Phase 2"]
        G2["2 Slack shortcut<br/>and command"]
    end
    G1 --> S1["inbound-capture"]
    G2 --> S2["slack-capture"]
    G2 --> S1
```

- **ID legend:** **H** happy path · **E** edge case · **X** error case. IDs run across the file.
- **Spec short names:** **IC** = integrations/inbound-capture, **SC** = integrations/slack-capture.
- **Test messenger**: a stand-in capture connector defined only in Cucumber support (as the
  Test fetcher in `integration-connections`). It signs requests with a test secret and reports
  a workspace id, a user id and an email. Section 1 uses it, so the foundation is proven
  without Slack. Its user-facing label is "Slack" in messages only when the row says Slack.
- All Slack API calls (`users.info`, `views.open`, `views.update`) are WebMock stubs.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; time zone IST |
| Entity | Beta Partners | Integrations on |
| User | Meera Shah | Alpha, company admin, meera@alphacap.com, Slack U0MEERA |
| User | Raj Iyer | Alpha, employee, raj@alphacap.com, Slack U0RAJ; investor access to Rhea Family Trust and Rhea Capital LLP only |
| User | Dev Rao | Alpha, **deactivated**, dev@alphacap.com, Slack U0DEV |
| User | Bo Lee | Beta, bo@betapartners.com, Slack U0BO in Alpha's workspace |
| Slack user | Sam | U0SAM, sam@contractor.io, no CapHive user |
| Slack user | Asha Menon | U0ASHA, original poster |
| Investors (Alpha) | Rhea Family Trust, Rhea Capital LLP, Nadia Holdings | |
| Investor (Beta) | Orion Pension | |
| Connection | Slack · #fund-ops | Alpha, workspace T0ALPHA, Connected, capture **on**, has capture permissions |
| Slack message | in #fund-ops (C0FUND) | ts 1732086000.123456, by Asha, text "Rhea called: wants to increase commitment by 50L in Fund II" |
| Clock | Nov 20, 2026 10:00 IST | |

---

## 1. Capture foundation (Phase 1)

Feature: `features/integrations/inbound_capture.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Note saved | Raj matched; capture on | Test messenger saves the message onto Rhea Family Trust dated Nov 20, 2026 | Note on Rhea by Raj, `on` 2026-11-20, tags `slack`, text as sent, source line "Saved from Slack: #fund-ops, posted by Asha Menon, Nov 20, 2026" with link; matched record message → note; Activity "Note saved · Rhea Family Trust · by Raj Iyer" | IC: Note saved | inbound_capture |
| H2 | Search hides inaccessible investors | Raj | Searches "Rhea" (and "a") | "Rhea" → exactly Rhea Family Trust, Rhea Capital LLP; "a" never includes Nadia Holdings; at most 20 | IC: Search hides inaccessible investors | inbound_capture |
| H3 | Saved again updates | H1 done | Same message saved with text "…by 75L" | Same note updated, still one note | IC: Saved again | inbound_capture |
| H4 | Admin switches capture on | Capture off; Meera | Switches **Allow saving from Slack** on | On; flash "People in Alpha Capital's Slack can now save messages to CapHive."; security event "Integration capture switched on" | IC: Switch on | inbound_capture |
| H5 | Sender match remembered | Raj matched at 09:00 | Second request at 10:00 | No email lookup call made; saved | IC: Remembered match re-checked (within 24h) | inbound_capture |
| E1 | Match re-checked after 24h | Raj matched Nov 19 09:00; his Slack email now resolves to dev@alphacap.com | Request Nov 20 10:00 | Lookup made; Dev is deactivated → refused with the no-match message; old match removed | IC: Remembered match re-checked | inbound_capture |
| E2 | Edited in CapHive since | H1 done; Meera edits the note's text in CapHive | Message saved again | Note unchanged; sender sees "That note was edited in CapHive, so it wasn't changed." | IC: Edited in CapHive since | inbound_capture |
| E3 | HTML stays text | — | Text `<script>alert(1)</script><b>Rhea</b>` saved | Note page shows the tags literally; no script runs | IC: Text is never active content | inbound_capture |
| E4 | Exactly 10,000 characters | — | 10,000-character text | Saved | IC: Too long (boundary) | inbound_capture |
| E5 | 10,001 characters | — | 10,001-character text | Refused "Notes saved from Slack are limited to 10,000 characters."; no note | IC: Too long | inbound_capture |
| E6 | Whitespace only | — | Text "   \n " | Refused "Add some text to save as a note." | IC: Empty | inbound_capture |
| E7 | Two connections, one firm | Alpha has #fund-ops (connected Nov 1) and #deals (Nov 10) in T0ALPHA, both capture on | Request | Saved; Activity on #fund-ops (oldest) | IC: The request is tied to exactly one firm's connection | inbound_capture |
| E8 | Refusal logged | Sam | Sam's request | Activity "Skipped · no CapHive user for sam@contractor.io" | IC: Refusal logged | inbound_capture |
| E9 | Missing permissions | Connection without capture permissions | Meera opens Capture tab; posts the switch directly | Tab shows "Reconnect Slack to allow saving messages into CapHive.", no switch; direct request refused | IC: Missing permissions | inbound_capture |
| E10 | Unknown record type | — | Request to save a "document" (tasks and events are now built, § 3) | Refused "That isn't something CapHive can save from Slack yet."; nothing created | IC: Unknown record type | inbound_capture |
| E11 | Past date | — | Saved with date Nov 2, 2026 | Note `on` 2026-11-02 | IC: Note saved (chosen date) | inbound_capture |
| X1 | Bad signature | — | Request with a wrong signature | 401; no note; no Activity on any connection | IC: Bad signature | inbound_capture |
| X2 | Stale timestamp | — | Correct signature, timestamp 6 minutes old | 401; nothing created | IC: Stale request | inbound_capture |
| X3 | Workspace not connected | Request from T0OTHER | | "This Slack workspace isn't connected to CapHive." | IC: Workspace not connected | inbound_capture |
| X4 | Capture off | Capture off on all T0ALPHA connections | Raj's request | "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations." | IC: Capture switched off | inbound_capture |
| X5 | Two firms share a workspace | Beta also has a capture-on connection to T0ALPHA | Raj's request | "This Slack workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support."; nothing saved | IC: Two firms share a workspace | features/security/integrations_capture.feature |
| X6 | Unhealthy connection | Connection Paused (then: Needs reconnecting) | Raj's request | "CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations." (both cases) | IC: Unhealthy connection | inbound_capture |
| X7 | Firm integrations off | Alpha's flag switched off | Raj's request | "CapHive integrations are switched off for your firm." | IC: Firm's integrations switched off | inbound_capture |
| X8 | No matching user | Sam | Request | "Your Slack email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." | IC: No matching user | inbound_capture |
| X9 | Deactivated user | Dev | Request | Same message with dev@alphacap.com | IC: Deactivated user | inbound_capture |
| X10 | User of another firm | Bo (Beta user) in Alpha's workspace | Request | Same message with bo@betapartners.com; no note in either firm | IC: User of another firm | features/security/integrations_capture.feature |
| X11 | Inaccessible investor | Raj | Save naming Nadia Holdings' id | "You don't have access to that investor in CapHive."; no note | IC: Crafted investor id | features/security/integrations_capture.feature |
| X12 | Other firm's investor | Raj | Save naming Orion Pension's id | Same refusal | IC: Crafted investor id | features/security/integrations_capture.feature |
| X13 | Non-admin switches capture | Raj | PATCH to switch capture on | Refused; still off | IC: Not an admin | features/security/integrations_capture.feature |
| X14 | Rate limit | 60 requests from T0ALPHA in the last minute | 61st | 429; nothing created | IC: Burst | inbound_capture |

---

## 2. Slack shortcut and command (Phase 2)

Feature: `features/integrations/slack_capture.feature` unless stated. Requests are real Slack
payload shapes signed with the test signing secret.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Form opens | Raj; message in #fund-ops | `message_action` "Save to CapHive" | `views.open` called with Investor (external select), Date Nov 20, 2026, Note prefilled with the message, context "Posted by Asha Menon in #fund-ops" | SC: Form opens | slack_capture |
| H7 | Saved from the form | H6 | `view_submission` with Rhea Family Trust | Note saved (as H1); response updates the view to "Saved to Rhea Family Trust · Open in CapHive" | SC: Saved from the form | slack_capture |
| H8 | Command exact match | Raj | `/caphive note Rhea Family Trust: met at the AGM, keen on Fund II` | Note saved; ephemeral "Saved to Rhea Family Trust as a note dated Nov 20, 2026. Open in CapHive" | SC: Exact match | slack_capture |
| H9 | Help | anyone (even Sam) | `/caphive help` | Ephemeral usage text naming the shortcut and `/caphive note <investor>: <text>` | SC: Help | slack_capture |
| H10 | Reconnect grants permissions | Connection with only `incoming-webhook` | Meera reconnects; stubbed Slack grants `incoming-webhook,commands,users:read,users:read.email` | Capture switch available; events and Activity unchanged | SC: Reconnect grants permissions | slack_capture |
| E12 | Already saved | H7 done | Shortcut on the same message | Form shows "Already saved to Rhea Family Trust on Nov 20, 2026. Saving again updates that note." with Rhea preselected | SC: Already saved | slack_capture |
| E13 | Mentions and links | Message "*Call* <@U0RAJ> re <https://docs.example.com/x\|the deck>" | Shortcut, save | Note text "Call @Raj Iyer re the deck (https://docs.example.com/x)" | SC: Mentions and links | slack_capture |
| E14 | Attachments | Message with 2 files | Shortcut, save | Text ends "(2 attachments in Slack not saved)" | SC: Attachments | slack_capture |
| E15 | Several matches | Raj | `/caphive note Rhea: called back` | `views.open` with text "called back" and both Rheas as initial options | SC: Several matches | slack_capture |
| E16 | No match | Raj | `/caphive note Zeta: hello` | Form with hint "No investor you can access matches “Zeta”." | SC: No match | slack_capture |
| E17 | No colon | Raj | `/caphive note Rhea Family Trust met at AGM` | Ephemeral "Use /caphive note <investor>: <text>" | SC: No colon | slack_capture |
| E18 | Case-insensitive exact | Raj | `/caphive note rhea family trust: hi` | Saved on Rhea Family Trust | SC: Exact match | slack_capture |
| X15 | Old connection | Connection lacks `commands` / email scopes | Raj uses the shortcut | Ephemeral "CapHive needs extra Slack permissions to save messages. Ask a CapHive company admin to reconnect Slack."; nothing saved | SC: Old connection | slack_capture |
| X16 | Slack signature mismatch | — | `v0=` signature computed with a wrong secret | 401 | IC: Bad signature | features/security/integrations_capture.feature |
| X17 | Command for an inaccessible investor name | Raj | `/caphive note Nadia Holdings: hi` | Treated as no match: form with "No investor you can access matches “Nadia Holdings”." (Nadia's existence not revealed) | IC: Search hides inaccessible investors | slack_capture |

---

## 3. Tasks and calendar events (built with M1)

Feature: `features/integrations/slack_capture.feature`. The same pipeline as notes; each kind's own policy
decides (`TaskPolicy#create?`, `EventPolicy#create?`), as the matched user.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H11 | Task by command | Meera (admin) | `/caphive task Rhea Family Trust: chase KYC documents due Nov 28 @Raj` | Task on Rhea, assigned to Raj Iyer, due the next Nov 28; ephemeral "Saved to Rhea Family Trust as a task for Raj Iyer, due Nov 28, 2026." | SC: Task by command | slack_capture |
| H12 | Event by command | Raj | `/caphive event Rhea Family Trust: AGM follow-up call Nov 25 15:00-15:30` | Event on Rhea's calendar 15:00–15:30 on the next Nov 25, source `slack` | SC: Event by command | slack_capture |
| E19 | Task from the form | Meera | Form submitted as Task, Rhea, "send deck", date 2026-12-01, assignee U0RAJ (Slack user picker) | Task due 2026-12-01 assigned to Raj | SC: Task from the form | slack_capture |
| E20 | Task without assignee | Meera | `/caphive task Rhea Family Trust: call back` | Assigned to the sender, no due date | SC: Task by command | slack_capture |
| E21 | All-day event | Raj | `/caphive event Rhea Family Trust: Fund II closing Dec 15` | All-day event on the next Dec 15 | SC: Event by command | slack_capture |
| E22 | Event ends before it starts | Raj | `… call Nov 25 16:00-15:00` | "The event ends before it starts."; no event | SC: Event by command | slack_capture |
| E23 | Task refused by the user's access | Raj (read-only access to Rhea) | `/caphive task Rhea Family Trust: call back` | "You don't have access to that investor in CapHive."; no task — CapHive's own task rule, not a capture rule | SC: Task by command | slack_capture |

---

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Capture foundation | 5 | 11 | 14 | inbound_capture, security/integrations_capture (X5, X10–X13) |
| 2 Slack | 5 | 7 | 3 | slack_capture, security/integrations_capture (X16) |
| 3 Tasks and events | 2 | 5 | 0 | slack_capture |
| **Total** | **12** | **23** | **17** | **52 scenarios** |

Spec scenarios covered:
- IC 25/25
- SC 12/12
