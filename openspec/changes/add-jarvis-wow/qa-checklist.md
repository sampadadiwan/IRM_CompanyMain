# Jarvis Wow (Phase 3) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the UI journeys (J).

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

**ID legend:** H = happy path · E = edge case · X = error case · J = UI journey step · R = role sweep · C = cross-cutting.

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in |
| Accounts | Arjun Mehta (firm admin, Demo Capital); Meera Iyer (GP, Demo Capital, no Fund IX access); Priya (GP, Demo Capital); Ravi (CapHive super admin); Kabir Rao (company admin, Northwind Capital) |
| Second entity | Northwind Capital (Jarvis on, not allowed on stage) |
| Seed data | `rake jarvis:seed_demo` (Demo Capital, Fund II Call 4 due 17/12/2026 with 7 late investors, Fund IX, Bhavna Shah KYC expired) |
| Background work | The briefing check runs every 15 minutes; to run it now ask a developer: `JarvisBriefingSweepJob.perform_now` |
| Browser | Chrome, microphone allowed, speakers on; a second run with "reduce motion" on (OS setting) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H401 | Overdue call noted | Call 4 overdue | 1. Ask a developer to run the check 2. Open Jarvis as Meera | Card line "Call 4 · Fund II overdue…" | | |
| ☐ | H402 | Large payment noted | — | 1. As Arjun record Anil Kulkarni's ₹1,10,00,000 payment dated today 2. Run the check 3. Meera opens Jarvis | Card line "Anil Kulkarni paid ₹1,10,00,000…" | | |
| ☐ | H403 | Expired KYC noted | Bhavna KYC expired 17/12 | Run check; Meera opens Jarvis | KYC line on the card | | |
| ☐ | H404 | Documents grouped | Arjun switches documents on | Upload 9 files to Fund II within an hour; run check; Meera opens Jarvis | One line "9 documents on Fund II" | | |
| ☐ | H405 | Card waits silently | H401, H402 | Meera presses Alt+J | Card "2 things since …"; no sound | | |
| ☐ | H406 | Brief me | H405 | Click **Brief me** | Jarvis speaks the overdue call and payment; reopening the panel shows no card | | |
| ☐ | H407 | Dismiss | fresh events | Click **Dismiss** | Nothing spoken; card gone on reopen | | |
| ☐ | H408 | Briefing switches | Arjun | Settings › Jarvis house rules › Briefings: switch documents on, set 2,00,00,000, Save | "House rules saved. They apply from the next Jarvis session."; history shows the change | | |
| ☐ | H409 | Three slides | Meera asked three questions | Say "make three slides for IC" | Jarvis: ready to review; **Open deck** link; deck has 3 slides | | |
| ☐ | H410 | Review and download | H409 | Retitle slide 2; **Mark reviewed** (confirm); **Download PowerPoint** | "Reviewed by Meera Iyer · <time>"; a `.pptx` with 3 slides opens in PowerPoint | | |
| ☐ | H411 | Stage on demo firm | Priya | Open Jarvis › ⛶ Stage; press Start | Full screen, "Demo firm · Demo Capital"; briefing spoken at once | | |
| ☐ | H412 | Chart drawn with speech | — | Ask "called versus paid by call for Fund II as a bar chart" | Bars appear one by one as Jarvis names them | | |
| ☐ | H413 | Open Call 4 | Call 4 discussed | Alt+J panel: "open Call 4" | Call 4 page opens; panel still listening | | |
| ☐ | H414 | Ring the outstanding | on Call 4 page | "show me the outstanding" | Glow ring round Outstanding for ~4 s | | |
| ☐ | H415 | Link clicked mid-session | session on | Click Fund II in the menu; ask "how much is committed to this fund?" | Session continues; answer is about Fund II | | |

---

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E401 | No duplicates | H401 | Run the check twice more | Still one Call 4 line | | |
| ☐ | E402 | Payment exactly ₹1,00,00,000 | — | Record it; run check | Line shown | | |
| ☐ | E403 | ₹99,99,999 | — | Record it; run check | No line | | |
| ☐ | E404 | Backdated payments | — | Record two ₹2,00,00,000 payments dated 2 and 3 days ago; run check | Only the 2-days-ago one listed | | |
| ☐ | E405 | Generated documents | documents on | Generate Call 4 notices from a template; run check | No documents line | | |
| ☐ | E406 | Due today / paid up | — | Run check | No line for Call 5 (due today) or a fully paid call | | |
| ☐ | E407 | Kind off / Jarvis off | — | With documents off upload files; run check | No line | | |
| ☐ | E408 | Older than 7 days | call due 8+ days ago | Run check | No line | | |
| ☐ | E409 | 200 cap | developer imports 230 large payments | Run check | 200 noted; remaining next run | | |
| ☐ | E410 | 7-day retention | developer ages an event | Nightly job | Old event gone | | |
| ☐ | E411 | Nothing new | all heard | Open Jarvis; say "brief me" | No card; "Nothing new since …" | | |
| ☐ | E412 | 26 events | developer seeds | Open; Brief me | 20 lines, "and 6 more"; 5 spoken | | |
| ☐ | E413 | No-access record | Fund IX overdue | Meera opens Jarvis | Fund IX not listed | | |
| ☐ | E414 | Kind off later / deleted record | — | Arjun switches KYCs off; Meera opens | KYC line gone | | |
| ☐ | E415 | 7-day window | Meera last heard 10 days ago | Open | "since" date 7 days back | | |
| ☐ | E416 | Per user | Meera heard | Arjun opens Jarvis | Arjun still sees the lines | | |
| ☐ | E417 | Brief me twice | H406 | "brief me" again | "Nothing new since …" | | |
| ☐ | E418 | Five slides asked | five answers | "make five slides" | Three slides; Jarvis says three is the most | | |
| ☐ | E419 | Old answer gone | long session (13+ lookups) | Ask slides from the first answer | That slide left out; Jarvis says so | | |
| ☐ | E420 | Edit after review | H410 | Change a title | Draft again; downloads locked | | |
| ☐ | E421 | Figures fixed | H409 | Record Bhavna's payment; reopen deck | Slide unchanged; header shows original time | | |
| ☐ | E422 | Retention | developer ages a deck past 90 days | Nightly job | Deck gone | | |
| ☐ | E423 | Stage shows latest only | stage session | Ask two tables then a chart | Only the chart | | |
| ☐ | E424 | Stage switch is logged | Ravi | Admin › Entities › Northwind › Allowed on stage, save | Security Events shows "Jarvis stage allowed" | | |
| ☐ | E425 | No label spoken | — | Ask for a chart Jarvis describes generally | Chart complete within ~6 s | | |
| ☐ | E426 | Reduced motion / voice off | OS reduce motion on | Ask for a chart | Chart appears complete at once | | |
| ☐ | E427 | Full reload | session on | Press F5; click **Resume Jarvis** within 2 min | Mic released on reload; resumes; after 2 min no button | | |
| ☐ | E428 | Dashboard card | session from dashboard card | "open Call 4" | "Opening records works from the Alt+J panel." | | |
| ☐ | E429 | Key from another page | on Fund II page | "show me the outstanding" | "There's nothing called that I can point to on this page." | | |

---

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X401 | One firm failing | developer forces an error for Demo Capital | Run check | Northwind still noted; error report received by dev | | |
| ☐ | X402 | Zero amount | Arjun | Save large payment 0 | "Large payment must be more than 0" | | |
| ☐ | X403 | Dismiss other's session | developer gives Arjun's session id | Meera posts dismiss directly | Refused; Arjun's card unchanged | | |
| ☐ | X404 | Other firm | Northwind event | Meera and Kabir open Jarvis | Neither sees the other firm | | |
| ☐ | X405 | Slides first | new session | "three slides for IC" | "I make slides only from answers in this sitting — ask me the questions first." | | |
| ☐ | X406 | Title 81 chars / blank | deck | Save | "Slide titles can be at most 80 characters"; "Slide titles can't be blank" | | |
| ☐ | X407 | Someone else's deck | Meera's deck link | Arjun and Kabir open it | "You are not authorized to perform this action." | | |
| ☐ | X408 | Forged figures | developer | Post figures/status in an update | Only titles change | | |
| ☐ | X409 | Stage, real firm | Kabir | Open `/jarvis/stage` | "Stage mode is for firms CapHive has allowed on stage." | | |
| ☐ | X410 | Stage session posted directly | Kabir | developer posts surface stage | Same message; nothing counted | | |
| ☐ | X411 | No navigation on stage | stage | "open Call 4" | Nothing opens; Jarvis says opening records is off on stage | | |
| ☐ | X412 | Firm admin can't set stage | Arjun | Post the flag directly | Unchanged | | |
| ☐ | X413 | Record not discussed | — | "open Call 9" | "I can only open records from this conversation's answers." | | |
| ☐ | X414 | No access / wrong kind | access removed mid-session | "open Fund II"; "open that document" | "I can't open that for you."; "I can't open that kind of record." | | |
| ☐ | X415 | Made-up selector | — | developer sends highlight `#delete-button` | Nothing ringed | | |
| ☐ | X416 | Resume past the cap | reconnects used | Resume Jarvis | "Jarvis has reconnected too many times in this session — start a new one." | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Any page | Alt+J | ① briefing card above the talk button | | |
| ☐ | J1.2 | Panel | Brief me | ② spoken briefing, captions | | |
| ☐ | J1.3 | Panel | three questions | ③ tables, chart drawing as spoken | | |
| ☐ | J1.4 | Panel | "three slides for IC" | ④ Open deck link | | |
| ☐ | J2.1 | Deck page | open | Draft badge, 3 slide cards, downloads locked, ⓘ tooltip | | |
| ☐ | J2.2 | Deck page | edit a title | slide updates without reload | | |
| ☐ | J2.3 | Deck page | Mark reviewed | Immediate Actions modal: "Downloads unlock", "Changing a title later returns it to Draft"; confirm → Reviewed | | |
| ☐ | J2.4 | Deck page | Print / PDF | one slide per page | | |
| ☐ | J2.5 | Deck page | Actions ▾ Delete, confirm | back to dashboard | | |
| ☐ | J3.1 | Stage | open, ⛶ | full screen; label visible; Esc leaves full screen | | |
| ☐ | J3.2 | Stage | ⌨ | text box shown for quiet fallback | | |
| ☐ | J4.1 | House rules | Briefings section | four `.ios-toggle` switches, amount appears only with large payments on | | |

---

## Role Sweep

| ID | Screen / action | Firm admin (Arjun) | GP user (Meera) | Support "Login as" | Investor | Other-entity user (Kabir) | CapHive super admin (Ravi) |
|---|---|---|---|---|---|---|---|
| R1 | Briefing card | Own | Own | Refused | Refused | Own firm only | n/a |
| R2 | Briefing switches | Edit | Refused | Refused | Refused | Own firm only | n/a |
| R3 | Deck page | Own decks only | Own decks only | Refused | Refused | Refused | n/a |
| R4 | Stage page | Demo Capital: yes | Demo Capital: yes | Refused | Refused | Refused | n/a |
| R5 | Allowed-on-stage switch | Refused | Refused | Refused | Refused | Refused | Edit |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | None sent by this feature (no email, bell or WhatsApp for briefings or decks) | | |
| ☐ | C2 | Dates on screens | Card "since", deck reviewed time and slide headers in the locale format (e.g. `18/12/2026` for en) | | |
| ☐ | C3 | Narrow width (390 px) | Panel card and deck page usable, no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Kabir cannot reach any Demo Capital deck, briefing or stage page by URL | | |
| ☐ | C5 | Regression | Phase 0/1 panel: questions, tables, charts, tiles, house rules form, activity screen still work | | |
| ☐ | C6 | Empty states | No card when nothing new; deck page handles a 1-slide deck | | |
| ☐ | C7 | HTML in names | An investor named `<b>Test</b>` shows as text on the card and slides | | |
| ☐ | C8 | Direct link without the role | Deck and stage refused by URL for the wrong user/firm | | |
| ☐ | C9 | Support signed in as a client | Briefing, decks and stage refused | | |
| ☐ | C10 | No audio uninvited | Opening Jarvis with a waiting card makes no sound | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
