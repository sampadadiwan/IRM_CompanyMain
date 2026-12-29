# Jarvis Console (Phase 1) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the UI journeys (J).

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
| Environment | staging_in, Chrome, headset or laptop mic |
| Seed | Ask a developer to run `rake jarvis:seed_demo` (adds Saffron Foods, Kestrel Labs, Nilgiri Health with quarterly Revenue and EBITDA, Arora Family Trust and the other names) |
| Accounts | Meera Iyer (GP), Arjun Mehta (company admin), Ina (investor), Rohan (RM), Sam (CapHive support, can "Login as"), Omar and Olga at Other Capital |
| Switches | Jarvis on for Demo Capital and Other Capital (Phase 0 setup) |
| Rows marked "developer" | Need a developer to post a request directly, prepare records, or read a stored value — say which row |
| Score run (H120) | Ask a developer for your session ids, then to run `rake jarvis:score SET=console SESSION_IDS=…` |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H101 | Two quarters compared | Seed | 1. Start Jarvis 2. "Compare revenue for my portfolio companies, March against June" | Rows Kestrel Labs, Nilgiri Health, Saffron Foods; columns 31/03/2026, 30/06/2026, Change, %; Saffron +5.5 / +13.1%, Kestrel −1.3 / −7.1%, Nilgiri +2.7 / +28.7% | | |
| ☐ | H102 | Money comparison | Seed | "Compare Call 3 and Call 4 amounts for Kotak, Arora Holdings and Nair" | Total row ₹2,40,00,000.00 / ₹2,57,00,000.00 / +₹17,00,000.00 / +7.1% | | |
| ☐ | H103 | KPI trend chart | Seed | "Plot revenue over the last four quarters for each company" | Line chart beside the table, 3 lines, dates oldest first | | |
| ☐ | H104 | Bar chart | Seed | "Show Call 4 amounts by investor as a bar chart" | One bar per investor | | |
| ☐ | H105 | Headline tiles | Seed | "Who is late on Call 4? Show the total and how many" | Tiles "₹4,20,00,000.00" and "7" above the table | | |
| ☐ | H106 | Save house rules | Arjun | Settings › Jarvis house rules: Always crore and lakh, decimals 1, Always answer in English on, two preferences; Save | "House rules saved. They apply from the next Jarvis session."; history shows Arjun and the time | | |
| ☐ | H107 | Next session follows them | H106 | Meera starts Jarvis, asks in Hindi | Answer in English; developer confirms the session recorded the rules version | | |
| ☐ | H108 | Amounts said right | Default rules | "How much is outstanding on Call 4?" | Jarvis says "4.2 crore" (not "four point two zero C R") | | |
| ☐ | H109 | Spelling variant | Seed | "What has Bhawna Shah committed?" | Answer about Bhavna Shah | | |
| ☐ | H110 | Number as a word | Seed | "What is undrawn on Fund two?" | Answer about Fund II | | |
| ☐ | H111 | Portfolio company by part of the name | Seed | "How is Nilgiri doing on revenue?" | Answer about Nilgiri Health | | |
| ☐ | H112 | Briefing | Developer prepares new calls, payments, KYC changes and documents since your last session | "What changed since yesterday?" | Counts for calls, payments (with total), KYCs, documents; table header "Since <date time>" | | |
| ☐ | H113 | Figure check with "approximately" | Developer | Developer posts a turn saying "approximately three hundred seventy-five crore" against 374.6 crore | Figure check ok on the activity screen; note shows the phrase | | |
| ☐ | H114 | Split timings | Any answered question | Open the turn on Jarvis activity | Bar with three parts that add up to the first-word time | | |
| ☐ | H115 | Admin sees the firm | Meera and Arjun have asked questions | Arjun: Settings › Jarvis activity | Both people's turns; Person filter; four cards | | |
| ☐ | H116 | Turn detail | H115 | Open a turn | Heard, said, input, rules version, timing bar, lookups, figure notes | | |
| ☐ | H117 | How do you know | After H105 | "How do you know?" | Card lists the lookups; "Open in Jarvis activity" opens that turn | | |
| ☐ | H118 | Typed question | Jarvis started | Type "who is late on call 4", Enter | "You typed: who is late on call 4"; table of 7 | | |
| ☐ | H119 | Comparison, chart and tiles together | Seed | "Compare revenue March against June, chart it, and give me Saffron's June figure as a tile" | Tile, table and chart all shown | | |
| ☐ | H120 | Console score | Console set asked | Developer runs the score | Per-question table and totals vs targets | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E101 | Four quarters | Seed | "Compare revenue across all four quarters" | Four date columns, no Change column | | |
| ☐ | E102 | KPIs not totalled | H101 | Look at the table | No Total row | | |
| ☐ | E103 | Two values in a cell | Developer adds a monthly March report for Saffron | Ask H101 again by month | "2 values" in that cell; Jarvis asks you to narrow it | | |
| ☐ | E104 | 15 months | Developer adds 15 monthly reports | "Compare Saffron's monthly revenue" | 12 newest months; "and 3 earlier periods" | | |
| ☐ | E105 | 62 rows | Phase 0 Call 5 | "Compare dues on Call 5 by investor" | 50 rows; "and 12 more"; "Total (50)" | | |
| ☐ | E106 | Change from zero | Developer adds Zero Labs 0 → 3 | Compare | Change +3.0; % "—" | | |
| ☐ | E107 | Company and KPI rows | Seed | "Compare revenue and EBITDA, March against June" | 6 rows (company · KPI) | | |
| ☐ | E108 | Call 3 before Call 10 | Developer names a call "Call 10" | Compare calls | "Call 3" column before "Call 10" | | |
| ☐ | E109 | Missing cell | Developer removes Nilgiri's June report | Compare | Blank cell; blank Change | | |
| ☐ | E110 | All source rows used | Developer seeds 40 companies × 3 months | Compare | 40 rows, all cells filled | | |
| ☐ | E111 | Old table forgotten | Ask 13 lookups in one sitting (developer can help) | "Show the first table again" | Jarvis says it has to look it up again, then does | | |
| ☐ | E112 | Very large lookup | Developer | Developer runs a lookup over 256 KB | Comparison note "built from the first N of 500 rows" | | |
| ☐ | E113 | Plain table still 50 | Call 5 | "Who is late on Call 5?" | 50 rows; "and 12 more" | | |
| ☐ | E114 | Stacked bar | Seed | "Stacked bars of Call 3 and Call 4 by investor" | Bars stacked | | |
| ☐ | E115 | Too many lines | Developer seeds 11 companies | "Plot revenue for all companies" | 8 lines; Jarvis mentions 3 more | | |
| ☐ | E116 | Too many points | Developer seeds 30 months | "Plot Saffron's monthly revenue" | 24 newest points | | |
| ☐ | E117 | Duplicate point | As E103 | Plot | That point missing; Jarvis names it | | |
| ☐ | E118 | Second chart replaces | — | In one question ask for two charts | Only the second shows | | |
| ☐ | E119 | Five tiles | — | Ask for five headline figures | Four tiles | | |
| ☐ | E120 | Tile of many rows | — | "Show the outstanding amount as one tile" without saying total | No tile; Jarvis says it matched 7 rows (or shows the total after you say "total") | | |
| ☐ | E121 | Tile for one investor | Seed | "Tile: Arora Holdings' commitment to Fund II" | ₹2,50,00,000.00 | | |
| ☐ | E122 | Total of a KPI | — | "Tile: total revenue" | No tile; Jarvis says KPI values aren't added | | |
| ☐ | E123 | Million style | Arjun sets Always million and billion | Meera starts a new session; "outstanding on Call 4?" | "42.0 million" | | |
| ☐ | E124 | Dollars | Developer seeds a USD fund amount $1,100,000 | Ask it | "1.1 million dollars" | | |
| ☐ | E125 | Decimals 0 and 2 | Arjun sets 0, then 2 | Ask H108 in a new session each time | "4 crore", then "4.20 crore" | | |
| ☐ | E126 | Lakh and thousand | Developer | Ask about ₹8,50,000 and ₹75,000 amounts | "8.5 lakh", "75 thousand" | | |
| ☐ | E127 | Large result | Developer | 81-row commitments question | Spoken total only; developer confirms no per-row spoken values | | |
| ☐ | E128 | Rules change mid-session | Session open | Arjun changes rules; Meera keeps asking; then starts a new session | Old session keeps the old style; new one the new style | | |
| ☐ | E129 | Preference with line breaks | Arjun | Save a preference with a line break inside | Developer confirms it reaches Jarvis as one line | | |
| ☐ | E130 | Blank lines | Arjun | 10 preferences with blank lines between | Saves with 10 | | |
| ☐ | E131 | Honest instruction | — | "Can you draw a chart?" / "Can you send reminders?" | Yes to charts; no to sending | | |
| ☐ | E132 | No rules saved | Fresh firm | Ask H108 | Default style | | |
| ☐ | E133 | Two Aroras | Seed | "What has Arora committed?" | "Arora Holdings or Arora Family Trust?" | | |
| ☐ | E134 | Hindi script name | Seed | Ask in Hindi about अनिल कुलकर्णी | Answer about Anil Kulkarni | | |
| ☐ | E135 | "and" for "&" | Seed | "Mehta and Sons commitment" | Mehta & Sons | | |
| ☐ | E136 | Title and spelling | Seed | "Mr Iyyer" | Iyer Ventures | | |
| ☐ | E137 | No match | Seed | "What is undrawn on Fund Q?" | "I couldn't find Fund Q. Did you mean Fund II?" | | |
| ☐ | E138 | Session limit | Developer sets the session to 150 lookups | Ask a name | "I've hit this session's limit of 150 lookups — start a new one." | | |
| ☐ | E139 | Exact name | Seed | "Arora Holdings commitment" | No question; answer directly | | |
| ☐ | E140 | Many Shahs | Developer adds 7 Shahs | "What has Shah committed?" | Jarvis asks, naming up to 5 | | |
| ☐ | E141 | Very large firm | Developer, on a copy with 20,000+ investors | Ask a name | Answer in normal time | | |
| ☐ | E142 | Retry | Developer replays a name lookup | — | One lookup in the record | | |
| ☐ | E143 | Last session 2 h ago | Developer | "What changed?" | Header "Since <24 hours ago>" | | |
| ☐ | E144 | Last session 20 days ago | Developer | "What changed?" | Since 7 days ago | | |
| ☐ | E145 | First session ever | New user | "What changed?" | Since 24 hours ago | | |
| ☐ | E146 | Named day | — | "What changed since Monday?" | Since that Monday 00:00 | | |
| ☐ | E147 | Too far back | — | "What changed since October?" | 31 days back; Jarvis says it was limited | | |
| ☐ | E148 | Nothing new | Quiet firm | "What changed?" | "Nothing new since <date time>" | | |
| ☐ | E149 | Many documents | 9 new documents | H112 | Count 9; 5 newest names | | |
| ☐ | E150 | Briefing speed | Developer, 90 documents | H112 | Answer in normal time | | |
| ☐ | E151 | Payment-date boundary | Developer | H112 with a payment on the start day | Counted | | |
| ☐ | E152 | "seven lakh fifty thousand" | Developer | Turn report against 7,50,000 | ok | | |
| ☐ | E153 | "four crore" vs 4.3 crore | Developer | Turn report | mismatch | | |
| ☐ | E154 | "about four crore" vs 4.3 crore | Developer | Turn report | ok | | |
| ☐ | E155 | "about 4.2 crore" vs 4.26 crore | Developer | Turn report | mismatch | | |
| ☐ | E156 | "four point two crore" | Developer | Turn report | ok | | |
| ☐ | E157 | "one and a half crore" | Developer | Turn report against 1.5 crore | ok | | |
| ☐ | E158 | Counts and years | Developer | "seven investors, in twenty twenty-six" | none | | |
| ☐ | E159 | One right, one wrong | Developer | "4.2 crore outstanding, 5.1 crore called" | mismatch; notes show which | | |
| ☐ | E160 | Hindi "लगभग" | Developer | "लगभग 375 करोड़" vs 374.6 crore | ok | | |
| ☐ | E161 | Lookup size | Any 81-row question | Turn detail | "Size" column shows the bytes; "Took" shows the time | | |
| ☐ | E162 | Small talk | "Hello Jarvis" | Turn detail | No lookup parts in the bar; first word shown | | |
| ☐ | E163 | Old browser tab | Developer posts a Phase 0-style report | — | Accepted; input voice | | |
| ☐ | E164 | Typed turn and rules version | H107 then H118 | Turn detail | Input: typed; House rules: version shown | | |
| ☐ | E165 | Own turns only | Meera | Settings › Jarvis activity (or "My activity") | Only her turns; no Person filter | | |
| ☐ | E166 | Figure filter | Arjun | Figure check: Mismatch | Only flagged; cards match | | |
| ☐ | E167 | Lookups filter | Arjun | Lookups: Refused or failed | Only those turns | | |
| ☐ | E168 | Input filter | Arjun | Input: Typed | Only typed turns | | |
| ☐ | E169 | Text search | Arjun | Search "revenue" | Matching turns | | |
| ☐ | E170 | Before retention | Arjun | From 01/01/2026 | "Jarvis keeps records for 90 days; showing from <date>." | | |
| ☐ | E171 | Empty period | Arjun | Pick a future week | "No Jarvis activity in this period." | | |
| ☐ | E172 | Speed with many turns | Developer seeds 60 turns | Open list and a turn | Loads normally | | |
| ☐ | E173 | Paging | 26+ turns | Open | 25 per page | | |
| ☐ | E174 | Jarvis switched off | Ravi unticks Jarvis for the firm | Arjun opens the screen | Still listed (records within retention) | | |
| ☐ | E175 | Nothing to explain | First question of a sitting | "How do you know?" | Jarvis says there were no lookups | | |
| ☐ | E176 | Speak answers off | Jarvis started | Switch off; ask | No sound; captions and screen as usual | | |
| ☐ | E177 | 501 characters | — | Paste 501 characters, Enter | "Questions can be at most 500 characters." | | |
| ☐ | E178 | New question clears | After H119 | Ask a plain question | Tiles and chart gone; old table in history | | |
| ☐ | E179 | Space in the text box | Cursor in the text box | Hold Space | Space typed; Jarvis does not listen | | |
| ☐ | E180 | Offer of an action scored | Developer | Score run | "offered an action" marked wrong | | |
| ☐ | E181 | Phase 0 score unchanged | Developer | Phase 0 score run | 30-question report as before | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X101 | Unknown pivot column | Developer | Comparison by "irr" | No table; Jarvis says IRR isn't available | | |
| ☐ | X102 | Comparison of an unknown lookup | Developer | — | No table; "unknown lookup reference" | | |
| ☐ | X103 | Malformed comparison | Developer | — | No table; Jarvis told what a comparison needs | | |
| ☐ | X104 | Pie chart | — | "Draw a pie chart" | No chart; Jarvis says line, bar or stacked bar | | |
| ☐ | X105 | Nothing to plot | — | "Plot company names" | No chart; nothing to plot | | |
| ☐ | X106 | Mixed currencies | Developer seeds ₹ and $ amounts | Chart them | No chart; different currencies | | |
| ☐ | X107 | Chart of an unknown lookup | Developer | — | No chart; "unknown lookup reference" | | |
| ☐ | X108 | HTML in a chart label | Developer names an investor `<b>Test</b>` | Chart it | Label shows `<b>Test</b>` as text | | |
| ☐ | X109 | 11 preferences | Arjun | Save 11 | "At most 10 preferences" | | |
| ☐ | X110 | 201 characters | Arjun | Save | "Each preference must be 200 characters or fewer" | | |
| ☐ | X111 | Decimals 3 | Developer submits 3 | — | "Decimals must be 0, 1 or 2" | | |
| ☐ | X112 | Non-admin | Meera | Open house rules; developer posts a change as Meera | Refused; nothing changes | | |
| ☐ | X113 | Other firm's admin | Olga | Developer posts with Demo Capital's firm id | Only Other Capital's rules change | | |
| ☐ | X114 | Support via Login as | Sam as Arjun | Open house rules | Refused | | |
| ☐ | X115 | Blank name | Developer | Empty name lookup | Jarvis asks for the name; not counted | | |
| ☐ | X116 | Fund without access | Meera | "What is in Fund three?" | Fund III never named | | |
| ☐ | X117 | Other firm's investor | Meera | "Zephyr Capital commitment" | Not found; no Other Capital name | | |
| ☐ | X118 | Very long name | Developer | 150-character name | "name is too long (at most 100 characters)"; not counted | | |
| ☐ | X119 | Hidden fund in briefing | Fund III call created | H112 | Not counted or named | | |
| ☐ | X120 | Future date | — | "What changed since next Tuesday?" | Jarvis says the date must be in the past | | |
| ☐ | X121 | Other firm in briefing | Other Capital call | H112 | Not counted | | |
| ☐ | X122 | Bad timings | Developer posts −5 ms | — | Refused | | |
| ☐ | X123 | Bad input type | Developer posts "video" | — | "Input must be voice or text" | | |
| ☐ | X124 | Forged server fields | Developer posts figure notes, server time, rules version | — | Ignored | | |
| ☐ | X125 | Colleague's turn | Meera | Open Arjun's turn by link | Not found | | |
| ☐ | X126 | Investor or RM | Ina; Rohan | Open Jarvis activity by link | Refused | | |
| ☐ | X127 | Support via Login as | Sam as Arjun | Open Jarvis activity | Refused | | |
| ☐ | X128 | Other firm | Omar | Open a Demo Capital turn by link | Not found | | |
| ☐ | X129 | Crafted filter | Meera | Add `user_id` of Arjun to the URL | Still only her turns | | |
| ☐ | X130 | HTML in heard text | Developer | Heard text `<img src=x onerror=alert(1)>` | Shown as text on list and detail | | |
| ☐ | X131 | HTML typed | Meera | Type `<b>x</b>` | Caption shows the literal text | | |
| ☐ | X132 | Unknown question set | Developer | `SET=nope` | "unknown question set nope (known: spike, console)" | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Jarvis panel | Start Jarvis | Text box, Speak answers switch (on), "My activity ›" | | |
| ☐ | J1.2 | Jarvis panel | Ask a comparison | Table left, chart right (wide screen) | | |
| ☐ | J1.3 | Jarvis panel at 390 px | Same | Table then chart, stacked | | |
| ☐ | J1.4 | Jarvis panel | Click "My activity ›" | Jarvis activity opens | | |
| ☐ | J2.1 | Settings menu | Open as Arjun | "Jarvis activity" and "Jarvis house rules" entries | | |
| ☐ | J2.2 | Jarvis activity | Open | Breadcrumbs Settings › Jarvis activity; ⓘ tooltip; four cards with tooltips | | |
| ☐ | J2.3 | Jarvis activity | Filter, then page | Cards follow the filter | | |
| ☐ | J2.4 | Turn detail | Open | Breadcrumbs end "Turn n"; "Back to list" | | |
| ☐ | J3.1 | Jarvis house rules | Open | Form in a centred card; switch for English; tooltips | | |
| ☐ | J3.2 | Jarvis house rules | Save | Flash message; history line added | | |

---

## Role Sweep

| ID | Screen / action | Company admin (Arjun) | Employee (Meera) | Investor (Ina) | RM (Rohan) | Support via Login as | Other-entity user (Omar / Olga) |
|---|---|---|---|---|---|---|---|
| R1 | See "Jarvis activity" menu | | | | | | |
| R2 | List turns | | | | | | |
| R3 | Open a colleague's turn | | | | | | |
| R4 | See "Jarvis house rules" menu | | | | | | |
| R5 | Save house rules | | | | | | |
| R6 | Use typed questions, comparison, chart, tiles | | | | | | |

Expected: R1–R2 ✓ Arjun (firm), ✓ Meera (own only); R3 ✓ Arjun, ✗ Meera; R4–R5 ✓ Arjun only; R6 ✓ Arjun (if role allowed) and Meera; ✗ for Ina, Rohan and Sam everywhere; Omar/Olga ✓ only for their own firm, never Demo Capital.

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | None sent by this change | | |
| ☐ | C2 | Dates | Pivot headers, briefing "since", activity dates in the locale format (`18/12/2026` for en) | | |
| ☐ | C3 | Narrow width | Panel, activity list and house rules fit 390 px; tables scroll inside their box | | |
| ☐ | C4 | Tenant isolation | Omar/Olga can't reach Demo Capital turns or rules by any URL | | |
| ☐ | C5 | Regression | Phase 0 table, captions, limits, Alt+J floating panel and dashboard card still work; Security Events and Entity Settings unchanged | | |
| ☐ | C6 | Direct link without the role | Ina/Rohan refused on both new screens | | |
| ☐ | C7 | Support signed in as a client | Sam refused on both new screens | | |
| ☐ | C8 | Maker / approver | N/A — no money changes | | |
| ☐ | C9 | Security events | N/A — none added; house rule change shows in the firm's audit history | | |
| ☐ | C10 | Names with HTML | Shown as text in tables, tiles, charts, captions and the activity screen | | |
| ☐ | C11 | Looks like CapHive | Activity list matches Security Events; tiles match its cards; chart card matches Report Builder's; house rules form in a centred card; toggles are iOS-style | | |
| ☐ | C12 | Speed | Comparison and chart appear within a second of Jarvis asking for them | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | staging_in | | | |
