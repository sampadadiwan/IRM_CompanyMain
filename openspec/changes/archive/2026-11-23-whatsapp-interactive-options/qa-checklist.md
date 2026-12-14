# WhatsApp Interactive Options — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and journeys (J).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | Staging (IN), with the WATI webhook pointing at staging |
| Accounts | Investor user "Priya" with your test phone; a second investor in another firm with a second phone |
| Second entity | A different fund manager whose funds Priya cannot access |
| Seed data | Demo Fund with WhatsApp enabled, an LP Assistant (chat on), a Platform support assistant (chat on), an LLM key; Priya approved on 6 funds: "Fund 1 (INR)", "One (INR)", "Growth Fund (USD)", "Domestic Opportunities Fund (INR)", "Test Fund II (INR)", "New Test Fund (USD)" |
| Background work | Runs on each WhatsApp message; nothing to trigger by hand |
| Restart a chat | Send "menu", or wait 30 minutes |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H5 | Tap the investment assistant | Fresh chat | 1. Send "hi" 2. Tap *Investment queries* | Two buttons appear ("Investment queries", "Platform support"); after the tap, the fund list appears | | |
| ☐ | H1 | Tap a fund | H5 done | 1. Tap *Choose fund* 2. Tap *One (INR)* 3. Send | "Great! I'll answer your questions about *One (INR)*. What would you like to know?" | | |
| ☐ | H2 | Three choices as buttons | Fund chosen | 1. Ask "what can you show me for this fund?" | The answer, with up to three buttons under it (if the assistant offered 2–3 choices) | | Depends on the assistant offering choices |
| ☐ | H3 | Options not shown as text | H2 | Look at the answer text | No "Options" heading or bullet list of the choices in the text | | |
| ☐ | H4 | Tapping a choice | H2 | 1. Tap one button | The assistant answers about that exact choice | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Type a fund number | Fund list showing | 1. Type "2" | Second fund in the list is selected | | |
| ☐ | E2 | Type a fund name | Fund list showing | 1. Type "one (inr)" | "Great! I'll answer your questions about *One (INR)*…" | | |
| ☐ | E3 | More than 10 funds | Priya has 11 funds | 1. Choose *Investment queries* | Numbered text "1 - … 11 - …" ending "Reply with the number." | | |
| ☐ | E4 | Long fund name | Fund list showing | 1. Open *Choose fund* | "Domestic Opportunities…" title with "Domestic Opportunities Fund (INR)" underneath | | |
| ☐ | E5 | Similar long names | Two funds sharing the first 24 characters | 1. Open *Choose fund* | The two rows have different titles | | |
| ☐ | E6 | Single option | Assistant offers one choice | 1. Ask a question that has one obvious follow-up | Answer arrives as text only, no buttons | | Hard to force; skip if not reproducible |
| ☐ | E7 | Type option number | Buttons showing | 1. Type "2" | The assistant answers about the second choice | | |
| ☐ | E8 | Ask something else | Buttons showing | 1. Type "what is my IRR?" 2. Then type "1" | First: an IRR answer. Second: the assistant treats "1" as a normal message | | |
| ☐ | E9 | Shortened choice | A list with a shortened title | 1. Tap it | The assistant answers about the full choice | | |
| ☐ | E10 | Tap with no typed text | Fund list showing | 1. Tap a fund (do not type) | Fund selected as in H1 | | |
| ☐ | E11 | Web chat unchanged | Signed in on the web | 1. Open the assistant chat 2. Ask the same question | Web answer looks as before (no "Options" section) | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | WhatsApp refuses the list | Ask a developer to make WATI refuse (or wait >24 h since your last message and have a developer trigger a menu) | 1. Trigger the fund menu | Numbered list ending "Reply with the number."; developer sees a warning in the log | | |
| ☐ | X2 | Too many options | Assistant offers 11+ choices | 1. Ask for a long list of choices | Answer arrives as text, no list | | Hard to force |
| ☐ | X3 | Tap an old button | Buttons from an earlier answer; then ask a new question | 1. Scroll up and tap an old button | The assistant answers the tapped text as a normal question | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | WhatsApp | Send "show me my funds" | Two buttons: Investment queries · Platform support | | |
| ☐ | J1.2 | WhatsApp | Tap *Investment queries* | "Which fund would you like to query?" with a *Choose fund* button | | |
| ☐ | J1.3 | WhatsApp | Tap *Choose fund* | List of 6 funds | | |
| ☐ | J1.4 | WhatsApp | Tap a fund, Send | "Great! I'll answer your questions about *<fund>*. What would you like to know?" | | |
| ☐ | J1.5 | WhatsApp | Type "menu" | The assistant buttons again | | |

---

## Role Sweep

| ID | Screen / action | Investor with access | Investor of another firm | Unknown phone number |
|---|---|---|---|---|
| R1 | Fund list | ✓ own funds only | ✓ only their own firm's funds | ✗ no reply |
| R2 | Tap a fund name copied from another firm's list | ✗ treated as a normal message, no selection | — | — |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | WhatsApp messages | Arrive at the investor's number only, in the order: answer, then choices | | |
| ☐ | C2 | Dates | N/A — no dates shown | | |
| ☐ | C3 | Narrow / mobile width | Lists and buttons readable on a small phone; titles not cut mid-word except with "…" | | |
| ☐ | C4 | Tenant isolation | The other firm's investor never sees Priya's funds in their list | | |
| ☐ | C5 | Regression | "menu", "thanks"/"bye", and feedback YES/NO on platform support work as before | | |
| ☐ | C6 | Empty state | Investor with no funds gets "You don't appear to have access to any funds…" | | |
| ☐ | C8 | Direct link without the role | N/A — no screen | | |
| ☐ | C9 | Support signed in as a client | N/A — WhatsApp only | | |
| ☐ | C10 | Maker can't approve | N/A — no approvals | | |
| ☐ | C11 | Names with HTML | A fund named `<b>Test</b>` shows the tags as text in the list | | |
| ☐ | C12 | Security events | N/A — no privileged actions | | |
| ☐ | C7 | Looks like the rest of CapHive | N/A — no CapHive screen | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
