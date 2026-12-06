# WhatsApp Assistant — Trust and Oversight (Phase 2) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J1.3 = journey 1, step 3) · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in (the WATI staging number) |
| Phone | Phone A (yours), with WhatsApp |
| Fund managers | **Alpha Capital** and **Beta Partners**: Settings › WhatsApp on; each has an LP Assistant with chat on |
| Investors | **Kumar Family Office** at Alpha; **Priya Sharma** at Beta |
| Logins | **Login 1**: priya@kumarfo.com, Phone A, *WhatsApp* on in My profile, approved for Kumar Family Office at Alpha · **Login 2**: priya.sharma@gmail.com, Phone A, *WhatsApp* on, approved for Priya Sharma at Beta |
| Staff | **Meera**: Alpha company admin · **Alpha employee**: Alpha user, not company admin · **Ravi**: Beta company admin |
| Second entity | Ravi (Beta Partners) for isolation checks |
| Background work | WhatsApp replies arrive on their own within ~30 s. The daily limit (E3): ask a developer to set login 1's question count for today to 49. |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | One login is answered directly | Login 2's number removed for this row | 1. From Phone A send "What is my commitment?" | An answer from Alpha Capital about Kumar Family Office; no menu | | |
| ☐ | H2 | Two logins: both fund managers offered | Both logins on Phone A | 1. Send a question 2. Tap "Beta Partners" | Menu shows Alpha Capital and Beta Partners; the answer is about Priya Sharma at Beta | | |
| ☐ | H3 | Two logins at the same fund manager | Login 2 also approved for Priya Sharma at Alpha; Beta's assistant chat off | 1. Send a question | Choices "Alpha Capital · Kumar Family Office" and "Alpha Capital · Priya Sharma"; tapping the second answers about Priya Sharma | | |
| ☐ | H4 | The menu is saved in the conversation | Both logins | 1. Send "What is my unfunded commitment?" 2. Tap "Alpha Capital" 3. As Meera, open the transcript | In order: the question, the menu, "Alpha Capital", the answer | | |
| ☐ | H5 | Conversations are listed | After H4 plus one more question | 1. Meera: Support Agents › Alpha Capital LP Assistant › *WhatsApp conversations* | A row: Kumar Family Office, Priya, start time, 6 messages, last message | | |
| ☐ | H6 | Transcript shows both sides | After H5 | 1. Click the row | Both sides with times; the menu reads "Fund-manager menu · Priya chose Alpha Capital"; number shown as "+91 ••••••" and the last 4 digits | | |
| ☐ | H7 | Welcome says the fund manager can see the chat | Login 1 only | 1. Send "hi" | The welcome ends "Alpha Capital can see this conversation." | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | WhatsApp off in the profile | Login 1 only, *WhatsApp* off in My profile | 1. Send a question | "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the assistant here." No answer follows | | |
| ☐ | E2 | One of two logins off | Both logins; login 2 *WhatsApp* off | 1. Send a question | No menu; Alpha answers | | |
| ☐ | E3 | 50th answered, 51st refused | Login 1's count set to 49 (ask a developer) | 1. Send a question 2. Send another | First answered. Second: "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." | | |
| ☐ | E4 | 2,000 characters allowed, 2,001 refused | — | 1. Paste a 2,000-character question 2. Paste one of 2,001 characters | First answered. Second: "Question is too long (2,000 characters at most)" | | |
| ☐ | E5 | Taps and commands are not counted | After E3 (at the limit) | 1. Send "menu" and tap a fund manager 2. Send "STOP" 3. Send "Thanks!" | None of these gets the limit message | | |
| ☐ | E6 | STOP | — | 1. Send "stop" 2. Open My profile | Reply: "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile." The profile's *WhatsApp* setting is unchanged | | |
| ☐ | E7 | STOP inside a sentence is a question | — | 1. Send "stop the reminder for call 3" | An assistant answer, not the STOP reply | | |
| ☐ | E8 | The menu doesn't confuse the assistant | After H4 | 1. Read the answer in H4 | It answers the question; it does not treat the menu or "Alpha Capital" as the question | | |
| ☐ | E9 | A held question shows once | After H4 | 1. Read the transcript | The question appears once, before the menu | | |
| ☐ | E10 | Limit is per fund manager | At the limit with Alpha | 1. Send "menu", tap "Beta Partners" 2. Ask a question | Answered | | |
| ☐ | E11 | Switching fund manager starts a new conversation | After H4 | 1. Send "menu" 2. Tap "Beta Partners" 3. Ask a question 4. As Meera, reopen the Alpha transcript | Alpha's transcript is unchanged — no "menu", no Beta question | | |
| ☐ | E12 | Search and period on the list | One conversation older than 30 days, one new | 1. Open the tab (default period) 2. Type "Kumar" in search | The old one is hidden by default; search keeps only Kumar rows | | |
| ☐ | E13 | Quick messages are answered in order | Both logins | 1. Send three questions quickly, one after another | Three answers, in the order asked | | |
| ☐ | E14 | Investor access WhatsApp setting doesn't matter | Login 1's investor access at Alpha has WhatsApp off; profile *WhatsApp* on | 1. Send a question | Answered | | |
| ☐ | E15 | Switching back to the fund manager listed first | Both logins | 1. Ask a question, tap "Beta Partners" 2. Send "menu", tap "Alpha Capital" 3. Ask a question 4. As Ravi, open Beta's transcript; as Meera, open Alpha's | Beta's transcript has only the Beta question and answer; Alpha's starts at "menu" | | |
| ☐ | E16 | Switching before asking anything | Both logins | 1. Send "hi", tap "Alpha Capital" 2. Send "menu", tap "Beta Partners" 3. As Ravi, open Beta's transcript | Beta's transcript has no Alpha welcome and no "Alpha Capital" tap | | |
| ☐ | E17 | An earlier menu's button switches | Both logins | 1. Send "hi", tap "Alpha Capital", ask a question 2. Scroll up and tap "Beta Partners" on the first menu 3. Ask a question | Beta's welcome, then a Beta answer; Alpha never answers "Beta Partners" | | |
| ☐ | E18 | "Main menu" and "back" | Chatting with Alpha | 1. Send "Main menu" 2. Tap Alpha, then send "back" | The fund-manager menu both times | | |
| ☐ | E19 | A number doesn't switch | Chatting with Alpha | 1. Send "2" | An Alpha answer, no menu | | |
| ☐ | E20 | Old suggestion buttons send the full question | Chatting with Alpha | 1. Ask two questions 2. Scroll up and tap a suggestion under the first answer 3. Open the conversation on the **WhatsApp Conversations** tab | The answer fits the full question; the transcript shows the full question after the cut tap | | |
| ☐ | E21 | A statement arrives as a file | Chatting with a fund manager whose fund has an approved SOA | 1. Tap **Latest statement** 2. Open the PDF in WhatsApp 3. As a company admin, open the conversation on the **WhatsApp Conversations** tab | The PDF arrives before the answer; the answer names it "(attached above)" with no long link; the transcript's 📎 row opens the document page | | |
| ☐ | E22 | No long link even if attaching fails | As E21, a document over 15 MB (or WATI refusing files) | 1. Ask for that document | A short CapHive document link, not an amazonaws link | | |
| ☐ | E23 | A long list is links, not files | An investor with 4+ statements | 1. Send "List all my statements" | Short CapHive links, no PDFs; with 3 or fewer, the PDFs arrive | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Another fund manager's conversation | Meera's transcript URL copied | 1. Log in as Ravi 2. Paste the URL | Refused ("not authorised"); nothing shown | | |
| ☐ | X2 | Employee who is not company admin | — | 1. Log in as Alpha employee 2. Open the LP Assistant 3. Paste the tab URL | No *WhatsApp conversations* tab; URL refused | | |
| ☐ | X3 | Investor opens the screen | — | 1. Log in as login 1 2. Paste the conversations URL | Refused | | |
| ☐ | X4 | Alpha never sees what was asked of Beta | After E11 | 1. Meera opens Alpha's tab 2. Ask a developer for the Beta conversation's id; open it under Alpha's URL | Only the Alpha conversation is listed; its menu shows only Alpha Capital; the Beta id gives "not found" | | |
| ☐ | X5 | Access revoked mid-conversation | Login 1 only, chatting with Alpha | 1. Alpha revokes login 1's investor access 2. Send a question | "Sorry, no assistant is available for your account on WhatsApp yet. Please contact your fund manager." | | |
| ☐ | X6 | Another firm's document is never sent | — (Cucumber only: needs the model to link a document the investor may not open) | — | Covered by whatsapp_assistant_trust.feature | | |

---

## UI Journeys

Journey 1 — the WhatsApp conversations tab (design.md › *What users see*).

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Support Agents › Alpha Capital LP Assistant | Click *WhatsApp conversations* ① | The list loads inside the tab (no full page reload); title ⓘ explains it; cards: Conversations, Messages, Investors | | |
| ☐ | J1.2 | Same tab | Type "Kumar" in search ② | Only Kumar Family Office rows; cards match the rows shown | | |
| ☐ | J1.3 | Same tab | Change the period ③ to "Last 7 days" | List refreshes in place | | |
| ☐ | J1.4 | Same tab | Click a row ④ | The transcript page; breadcrumbs "Support Agents › … › WhatsApp conversations › Kumar Family Office"; no buttons that change anything | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Meera (Alpha company admin) | Alpha employee | Login 1 (investor) | Ravi (Beta admin) |
|---|---|---|---|---|---|
| R1 | See the *WhatsApp conversations* tab | | | | |
| R2 | Open the list URL directly | | | | |
| R3 | Open a transcript URL directly | | | | |

Expected: ✓ for Meera in every row; ✗ for everyone else.

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — this feature sends no email | | |
| ☐ | C2 | Dates on the new screens | List and transcript times follow the user's locale format (e.g. `06/12/2026` for en) | | |
| ☐ | C3 | Narrow / mobile width | List and transcript: no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Ravi cannot see or reach any Alpha conversation, even with a direct URL (X1) | | |
| ☐ | C5 | Regression on modified screens | LP Assistant page's other tabs still work; the web LP Assistant chat still answers and keeps its history; a capital call notice still arrives on WhatsApp for a user with both WhatsApp settings on | | |
| ☐ | C6 | Empty states | An agent with no WhatsApp conversations shows "No WhatsApp conversations in this period" | | |
| ☐ | C7 | Looks like the rest of CapHive | List matches the capital calls list; transcript matches a capital call page (breadcrumbs, full width) | | |
| ☐ | C8 | Direct link without the role | X2 and X3 refused by URL, not only hidden | | |
| ☐ | C9 | Support signed in as a client | N/A — read-only screens; support sees what the client may | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout details | | |
| ☐ | C11 | Names with HTML | Send `<b>Test</b>` on WhatsApp; the transcript shows the tags as text | | |
| ☐ | C12 | Security events | N/A — no credential or role change | | |
| ☐ | C13 | No full page reloads for small actions | Tab loads lazily; search and period refresh in place | | |
| ☐ | C14 | Explains itself | Title ⓘ on both pages; tooltips on Investor, Started, Msgs, the masked number and the menu row | | |
| ☐ | C15 | Speed on a large entity | The list opens in under ~2 s on the largest staging fund manager | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
