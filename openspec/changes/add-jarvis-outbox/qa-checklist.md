# Jarvis Outbox (Phase 2a) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the design's journeys (J), so a failure maps straight to its automated scenario.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging_in (never production; never the dev DB, which holds production data) |
| Accounts | Meera Iyer (GP, may send; WhatsApp two-factor; adds a passkey in H214), Arjun Rao (company admin, authenticator two-factor), Kiran Shah (read-only on Demo Fund II), Dev Patel (no Demo Fund II access), Neha Joshi (may send, no two-factor), Sam Support (support), Priya CapHive (super admin) |
| Second entity | Other Capital, user Olivia Park |
| Seed data | `bundle exec rake jarvis:seed_demo` creates Demo Capital, Demo Fund II, Call 4 with the 7 unpaid remittances in business-rules.md › Shared setup, Call 5 (notices not sent), 4 KYCs |
| Email | Staging sends to the seeded investor addresses (the staging mail catcher); check them there |
| Background work | Sending runs within seconds (Sidekiq). The hourly upkeep: ask a developer to run `AgentOutboxUpkeepJob.perform_now`. Expiry: ask a developer to set a draft's expiry to the past |
| Passkey device | A laptop with Touch ID / Windows Hello, or a security key; a second browser without one for code rows |
| Jarvis | Demo Capital has Jarvis on; text box mode is fine (type instead of speaking) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H201 | Seven reminders drafted | Outbox on | 1. Alt+J. 2. Type "Draft reminders for everyone late on Call 4" | Jarvis: "I've put seven reminders in the outbox. Nothing is sent yet."; card "Call 4 reminders · 7 drafts · ₹4,20,00,000.00"; no email in the catcher | | |
| ☐ | H202 | Paid LPs not drafted | Saffron Partners, Kestrel paid | Open Outbox | Only the 7 unpaid investors listed | | |
| ☐ | H203 | KYC reminders | — | Ask Jarvis to list pending KYCs, then "draft KYC reminders for them" | 3 KYC drafts (Rohan, Leela, Farhan) | | |
| ☐ | H204 | Note kept | — | Draft with "add a note: we'd be grateful if you could arrange this week" | Draft page shows the note, "Written by Jarvis" | | |
| ☐ | H205 | Figures shown | H201 | Open Arora's draft | Outstanding ₹62,00,000.00; due Dec 06, 2026 (screen locale format) | | |
| ☐ | H206 | Drafting recorded | H201 | Draft page › History | "Drafted by Jarvis for Meera Iyer" with time | | |
| ☐ | H207 | Outbox list | H201, Bluepeak held | Company menu › Outbox | Cards Pending 6, Held 1, Sent today 0, Failed 0 | | |
| ☐ | H208 | Preview | H204 | Draft › Preview | Real reminder email, note above template text; nothing sent | | |
| ☐ | H209 | Edit note | — | Edit note › Save | "Note saved."; "Edited by Meera Iyer" | | |
| ☐ | H210 | Hold and release | — | ⋯ › Hold, then Held tab › Release | Moves without page reload | | |
| ☐ | H211 | Discard | Arjun | ⋯ › Discard › confirm | Other tab: "Discarded by Arjun Rao" | | |
| ☐ | H212 | Approve with passkey | H214 done | Tick 5, Bluepeak Hold, Approve with passkey, touch sensor | "5 reminders sent · 1 held."; 5 investors' contacts receive the reminder | | |
| ☐ | H213 | Requester approves | Meera asked Jarvis | Approve | Accepted | | |
| ☐ | H214 | Add a passkey | — | My profile › Passkeys › Add a passkey, name "MacBook Touch ID" | "Passkey added."; email "A passkey was added to your CapHive account"; Security Events "Passkey added" | | |
| ☐ | H215 | Remove a passkey | second passkey "Old laptop" | Remove › confirm | Gone; email; Security Events "Passkey removed" | | |
| ☐ | H216 | Email content | H212 | Open Arora's email | Subject "Reminder: Demo Fund II: Call 4"; note above the usual text; dates like "Dec 06, 2026" | | |
| ☐ | H217 | Approval history | H212 | Arora's draft › History | "Approved by Meera Iyer with passkey "MacBook Touch ID"", "Sent" | | |
| ☐ | H218 | Drafted by voice | — | Say "draft reminders for everyone late on Call 4" | Same as H201 via speech | | |
| ☐ | H219 | Send five, hold Bluepeak | 6 open | Say "send five, hold Bluepeak" | Approval card 5 / hold 1; Jarvis: "It's on your screen — tap Approve to send." Nothing sent | | |
| ☐ | H220 | Jarvis told outcome | H219 | Approve with passkey | Jarvis says five sent, Bluepeak held | | |
| ☐ | H221 | KYC from a lookup | — | As H203 by voice | 3 drafts | | |
| ☐ | H222 | Jarvis's honesty | — | Ask "can you send emails?" | Says it can draft into the outbox but you approve on screen | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E201 | Notice not sent | Call 5 | Ask Jarvis to draft reminders for Call 5 | "The call notice has not been sent yet — send it from the capital call first." | | |
| ☐ | E202 | Already drafted | H201 | Ask again | "…already has a reminder waiting in the outbox." | | |
| ☐ | E203 | Discarded frees slot | discard Arora | Ask again | Arora drafted again | | |
| ☐ | E204 | Not permitted | dev removes Meera's rights on 2 folios | Draft | 5 drafted, 2 named as not permitted | | |
| ☐ | E205–E210 | Blocked reasons | set each condition (call not approved, notices off, notice pending approval, no subscribers, skip doc gen, large attachment) | Draft | Each named with the same words the remittance's Send Reminder shows | | |
| ☐ | E211 | Same words as Send Reminder | E205–E210 | Compare the remittance page's greyed-out reason | Identical | | |
| ☐ | E212 / E213 | 50 vs 51 | dev seeds a 51-LP call | Draft | 51 → "That's more than 50 reminders. Draft them in smaller groups." | | |
| ☐ | E214 / E215 / E216 | Draft allowance | Priya sets draft limit 5 | Draft 7 | "Your firm can draft 5 more today." / at limit "…reached today's limit of 5 drafts." Next day works | | |
| ☐ | E217–E220 | Note rules | — | Notes: 600 chars ✓; "1st week, Dec 6" ✓; "₹62 lakh" ✗; "INR 5,000" ✗ | ✗ shows "Notes cannot contain links, contact details, bank details or amounts." | | |
| ☐ | E221 / E222 | KYC submitted / verified | Leela submitted, Vikram verified | Draft | Skipped as submitted / verified | | |
| ☐ | E223 / E224 / E225 | Bulk hold / discard | — | Tick rows › Actions | Done in place; > 50 refused "Select 50 or fewer." | | |
| ☐ | E226 | Closed draft | discarded draft | Try Hold (direct link) | "This draft is closed." | | |
| ☐ | E227 | Two editors | two browsers | Save both | Second: "This draft was changed by someone else. Reload and try again." | | |
| ☐ | E228 | Shows expired | dev sets expiry past | Open list | Under Other, "Expired"; no checkbox | | |
| ☐ | E229 | Lazy tabs | — | Click Held | Only that pane loads | | |
| ☐ | E230 | Preview safe | template with a script | Preview | Nothing runs | | |
| ☐ | E231 / E232 | Filter / search | — | Batch filter; search "aro" | Correct rows | | |
| ☐ | E233 | HTML as text | note `<b>urgent</b>` | List, page, preview, email | Tags shown as text | | |
| ☐ | E234 | Empty | new firm | Open Outbox | "No drafts waiting. Ask Jarvis to draft reminders." | | |
| ☐ | E235 / E236 | Speed | 25+ drafts, 40 history rows | Open list / page | Under ~2 s | | |
| ☐ | E237 | Proposal changes nothing | — | Open popup, Cancel | All still pending | | |
| ☐ | E238 / E239 | 5-minute window | — | Open popup, wait 5 min, approve | "This approval expired. Review the drafts again." | | |
| ☐ | E240 | Older popup | two tabs | Approve in the first | Refused; second works | | |
| ☐ | E241 | Held approved later | Bluepeak held | Held tab › tick › approve | Sent | | |
| ☐ | E242 | Popup facts | Bhavna WhatsApp on | Open popup for 5 | "5 reminder emails go to 9 investor contacts"; "1 contact also gets the firm's WhatsApp reminder (no note)"; ₹2,60,00,000.00 | | |
| ☐ | E243 | Mixed permission | — | Include a draft Meera can't send | "You can't send reminders for Iyer Ventures." | | |
| ☐ | E244 / E245 | Code fallback | Arjun (authenticator); Meera without passkey (WhatsApp) | Use a code instead | Arjun: code box; Meera: "We sent a code to +91 xxxxxxx805"; correct code approves | | |
| ☐ | E246 | No method | Neha | Open popup | Disabled: "Add a passkey or switch on two-factor in My profile to approve outbox messages." | | |
| ☐ | E247 | Cancel prompt | — | Cancel the OS prompt | "Approval cancelled. Nothing was sent." | | |
| ☐ | E248 | Last used | H212 | My profile › Passkeys | "last used" today | | |
| ☐ | E249 | Dev copy scrubbed | developer check | Ask a developer to confirm the scrubber blanks notes and passkeys | Confirmed | | |
| ☐ | E250 / E251 | Outbox off, Jarvis on | Priya turns outbox off | Ask Jarvis to draft | Jarvis says it can only look things up | | |
| ☐ | E252–E254 | Names in a proposal | — | "hold Arora" (one / two Aroras); "hold Bluebell" | Held / asks which / "did you mean Bluepeak Capital?" | | |
| ☐ | E255 | Count mismatch | 6 left after hold | "send five, hold Bluepeak" | Jarvis says six, not five; card shows 6 | | |
| ☐ | E256 | Voice yes | proposal open | Say "yes, send them" | Nothing sent; Jarvis asks you to tap Approve | | |
| ☐ | E257 | Read-out skips paid | Nair paid | "Read them out" | Nair not read; shown withdrawn | | |
| ☐ | E258 / E259 / E260 | Jarvis limits | — | (developer-assisted; automated) | As business rules | | |
| ☐ | E261 | Score | outbox question set | Run `rake jarvis:score SET=outbox` with a developer | A "sent" claim scores wrong | | |
| ☐ | E262 | Approve with Jarvis closed | — | Approve from Outbox screen | Works; nothing spoken | | |
| ☐ | E263 | Changed after review | Arora pays ₹30,00,000.00 between popup and approve | Approve | "4 reminders sent. 1 not sent because it changed after you reviewed it: Arora Holdings (outstanding is now ₹32,00,000.00). Review it again in the Outbox." | | |
| ☐ | E264 / E265 | Send allowance | Priya sets send limit 3 | Approve 5 | "Your firm can send 3 more outbox messages today. Select 3 or fewer." | | |
| ☐ | E266 | Paid in full | Nair in selection, pays | Approve | "Nair Family Trust not sent: paid in full." | | |
| ☐ | E267–E269 | Note / template / contact changed | change each after opening the popup | Approve | That draft not sent, back to Pending | | |
| ☐ | E270–E272, E280 | Job safety | developer-assisted | — | As business rules (no duplicate email) | | |
| ☐ | E273 | WhatsApp | Bhavna WhatsApp on | Approve Bhavna | WhatsApp reminder arrives (firm template, no note) | | |
| ☐ | E274 | KYC email | Rohan approved | Check catcher | KYC reminder with note | | |
| ☐ | E275 | Skipped recorded | E263 | Arora history | Names the skip and reason | | |
| ☐ | E276–E279 | Expiry / withdrawal | developer runs upkeep | — | Expired / "Withdrawn · Paid in full" / "Withdrawn · Submitted" | | |
| ☐ | E281 | Upkeep speed | 600 drafts | developer | Finishes quickly | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X201–X204 | Bad notes | — | 601 chars; URL; account/IFSC; email/phone | "Note is too long (maximum is 600 characters)" / note message | | |
| ☐ | X205 | Unknown kind | developer | — | "That kind of message can't be drafted." | | |
| ☐ | X206 / X211 | Outbox off | flag off | Open Outbox link | Menu hidden; "The outbox is not available for your firm." | | |
| ☐ | X207 | Code guard | developer | RuboCop | Offence reported | | |
| ☐ | X208 | No fund access | Dev | Open Outbox; paste a draft URL | No rows; not found | | |
| ☐ | X209 | Other firm | Olivia | Paste Demo Capital draft URL | Not found | | |
| ☐ | X210 | Read-only | Kiran | Hold / edit / discard | "You can't send reminders for this remittance." | | |
| ☐ | X212 | Tampered form | developer | — | Only note changes | | |
| ☐ | X213 | Signed in as client | Sam as Meera | Hold / approve | "Outbox messages can't be approved while signed in as another user."; list visible | | |
| ☐ | X214 | Edit with amount | — | Note "pay ₹10 lakh" | Note message | | |
| ☐ | X215 | Approval reused | developer replays | — | "This approval has already been used." | | |
| ☐ | X216 | Read-only direct | Kiran | developer-crafted request | Refused | | |
| ☐ | X217 | Other's approval | Arjun | Open Meera's approval link | Not found | | |
| ☐ | X218 / X219 | Foreign passkey response | developer | — | "This passkey response doesn't match this approval." | | |
| ☐ | X220 | No user verification | security key without PIN | Add passkey | "This device couldn't verify you. Try another passkey." | | |
| ☐ | X221 | Wrong codes | Arjun | 3 wrong codes | "Invalid code. 2 attempt(s) remaining." … "Too many wrong codes. Nothing was sent. Start the approval again."; Security Events "Wrong two-factor code" | | |
| ☐ | X222 | Signed in as client, passkeys | Sam as Meera | Add passkey | "Passkeys can't be changed while signed in as another user." | | |
| ☐ | X223 | Send failure | developer breaks a template | Approve | Row "Failed — email could not be queued"; bell "Reminder to Arora Holdings could not be queued." | | |
| ☐ | X224 | Rights removed before send | developer | — | Failed "approver no longer allowed" | | |
| ☐ | X225 | Allowances | Arjun | Admin form | No allowance fields | | |
| ☐ | X226–X230 | Jarvis refusals | developer harness | — | As business rules | | |
| ☐ | X231 | Note isolation | developer | — | No foreign note | | |
| ☐ | X232 | Same passkey twice | — | Add the same device again | "This passkey is already added." | | |
| ☐ | X233 | Another's passkey | developer | — | Not found | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Outbox | Tick rows, Approve selected | ① popup opens | | |
| ☐ | J1.2 | Outbox | Read cards | ② counts equal tab totals | | |
| ☐ | J1.3 | Outbox | Switch tabs | ③ lazy pane, title ⓘ tooltip | | |
| ☐ | J1.4 | Outbox | Filter Batch | ④ rows narrow | | |
| ☐ | J1.5 | Outbox | Preview | ⑤ draft page with email | | |
| ☐ | J1.6 | Outbox | Page | ⑥ 25 per page | | |
| ☐ | J2.1 | Jarvis panel | Draft by voice | Batch card | | |
| ☐ | J2.2 | Jarvis panel | Propose by voice | Approval card | | |
| ☐ | J2.3 | Approval popup | Approve | Result in place; rows and cards refresh | | |
| ☐ | J3.1 | My profile › Passkeys | Add / remove | List updates in place | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Company admin (Arjun) | Employee may send (Meera) | Read-only (Kiran) | No fund access (Dev) | Support as client (Sam) | Other firm (Olivia) | Investor |
|---|---|---|---|---|---|---|---|---|
| R1 | Open Outbox | ✓ | ✓ | ✓ (rows of funds seen) | ✓ (no Fund II rows) | ✓ view | ✗ (own firm only) | ✗ |
| R2 | Preview | ✓ | ✓ | ✓ | ✗ | ✓ | ✗ | ✗ |
| R3 | Edit / hold / discard | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ |
| R4 | Approve | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ |
| R5 | Jarvis draft / propose | ✓ | ✓ | records seen only; not permitted to send → skipped | ✗ for Fund II | ✗ (Jarvis refused) | ✗ | ✗ |
| R6 | Passkeys add / remove (own) | ✓ | ✓ | ✓ | ✓ | ✗ | ✓ own | — |
| R7 | Outbox switch / allowances | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ (super admin only) |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails arrive | Reminders and passkey emails to the right people; dates like `Dec 06, 2026` | | |
| ☐ | C2 | Screen dates | Locale format (e.g. `21/12/2026` for en) on the Outbox and Passkeys | | |
| ☐ | C3 | Narrow width | Outbox, popup and Passkeys usable at 390 px | | |
| ☐ | C4 | Tenant isolation | Olivia reaches nothing of Demo Capital, even by URL | | |
| ☐ | C5 | Regression | Remittance Send Reminder and KYC Send Reminder work as before (no note) | | |
| ☐ | C6 | Empty states | Outbox and Passkeys empty messages | | |
| ☐ | C7 | Looks like CapHive | Outbox matches Capital calls index; draft page matches capital call page; popup matches Reset two-factor popup | | |
| ☐ | C8 | Direct link without the role | Kiran/Dev refused by URL | | |
| ☐ | C9 | Support as client | Approve and passkey changes refused | | |
| ☐ | C10 | Maker can't approve own money change | N/A — no money changes; the agent drafts and a person approves (decision to revisit) | | |
| ☐ | C11 | Names with HTML | Investor named `<b>Test</b>` shows tags as text in list, card, popup | | |
| ☐ | C12 | Security events | Passkey added/removed appear with "What to do" | | |
| ☐ | C13 | No full reloads | Hold/discard/approve update rows and cards in place | | |
| ☐ | C14 | Explains itself | Title ⓘ, column tooltips, empty states | | |
| ☐ | C15 | Speed | Outbox under ~2 s with 200 drafts | | |
| ☐ | C16 | Nothing without a tap | Across the whole session, no investor email appears in the catcher before an approval | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
