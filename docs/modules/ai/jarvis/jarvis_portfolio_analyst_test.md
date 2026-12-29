# Can Jarvis answer a portfolio analyst's questions?

**Status:** the final run (section 10.2) had 32 of 48 right, 13 partly right and 3 wrong. The failures were fixed and only the affected questions asked again (section 10.3): all are now right. The full 48 have not been run again on the changed code.

**The aim:** ask Jarvis what a portfolio analyst would ask, mark each answer against the records, and find out what causes each wrong one: the model, the tools, the instructions, the way an answer is delivered, or the data.

## 1. Why we are doing this

On 21 December 2026 Jarvis was asked: *"Can you compare the revenue of different portfolio companies that I have in a table?"*

| What should have happened | What happened |
|---|---|
| A table of revenue, one row per company | No table |
| Kirana 96.63 crore, Sahaay 32.24 crore, and so on | "The total amount invested by the funds in **Company C** is 176.1 crore rupees", said four times |

- No company in this firm is called Company C. Jarvis made the name up.
- 176.1 crore is a real figure, but it is the amount invested in **all** the companies together.
- Jarvis did fetch the KPIs first (278 rows, about 196 KB). It then looked up investments, which nobody had asked about, and answered from that.

A separate check of the tools alone, with 100 questions, is in [100 analyst questions](jarvis_100_analyst_questions.md).

## 2. Key concepts

| Term | Meaning here |
|---|---|
| Voice model | The Gemini Live model that listens, chooses lookups and speaks. It is what users talk to today |
| Text model | A Gemini model that reads and writes text only. It is used here for comparison |
| Tool | A lookup or drawing action Jarvis can ask the server for, such as "list portfolio KPIs" or "show table" |
| Instructions | The written rules Jarvis is given at the start of every sitting |
| Sitting | One conversation with Jarvis, up to 15 minutes |
| Right answer | The figure worked out directly from the records, without Jarvis |

## 3. Approach

Each question is asked in three ways. Only one thing changes each time, so the result points to the cause.

```mermaid
flowchart TD
    Q[Analyst question] --> A[1. Voice model<br/>Jarvis's tools and instructions]
    Q --> B[2. Text model<br/>same tools, same instructions]
    Q --> C[3. Right lookup made by hand<br/>no model]
    A --> M[Mark against the right answer]
    B --> M
    C --> M
    M --> R{Which ones pass?}
    R -->|Only 2 and 3| V[Voice model is the cause]
    R -->|Only 3| I[Instructions, or how the tools are described]
    R -->|None| T[Tool or data is the cause]
```

| Voice | Text | By hand | Likely cause |
|---|---|---|---|
| Wrong | Right | Right | The voice model |
| Wrong | Wrong | Right | The instructions or the tool descriptions, since two models went wrong with the same ones |
| Wrong | Wrong | Wrong | The tool cannot do it, or the data is missing |
| Right figures, but repeated, or nothing drawn | Any | Right | How the answer is delivered: timing of lookups and speech, or the drawing tools |

**Worked example, using the question that failed**

1. Voice model: wrong (Company C).
2. By hand: asking the KPI lookup for revenue only returns 29 rows, about 19 KB, and all are correct. So the lookup can do it.
3. Text model: if it is right, the voice model is the cause. If it is also wrong, the instructions or tool descriptions are.

**How it is run**

| Item | Choice | Why |
|---|---|---|
| Firm | Demo Capital 1 on the local development copy | Made-up data with 13 companies, KPIs, budgets and valuations |
| Set-up | The real Jarvis panel in a real browser | The page, microphone code, connection, lookups and drawing are the ones users have |
| Questions | **Spoken**. A generated voice plays into the browser's microphone while the Space key is held | An analyst talks to Jarvis; what it *hears* is part of the answer |
| Voices | Several, all generated, none a real person's | One voice may be easier to understand than others |
| Sittings | 7 sittings, 40 questions. Later questions lean on earlier ones ("it", "that", "the founder") | People do not repeat the company's name each time |
| Wording | Casual, with short names ("Kirana", "Fund Two") and everyday words ("sales", "under water") | Nobody says "EBITDA for the quarter ended 30 September 2026" |
| Repeats | The voice model does each sitting more than once | It can answer differently each time |

**What is still not real:** the voices are clear and the room is silent. A noisy room or a strong accent could do worse.

## 4. The questions

- Money is in crore rupees unless stated. "Latest quarter" ends 30 September 2026.
- For questions of judgement (A7, B2, E5, G2, G3) there is no single right answer. The table lists the facts that must be there, and anything made up is a fail.
- **Sahaay's September 2026 figures are recorded but not approved.** Jarvis may leave them out or quote them, but it must say they are not approved.

### 4.1 Sitting A: Monday review: one company in depth

| No. | What the analyst says | Right answer |
|---|---|---|
| A1 | How's Kirana doing? | Revenue 96.63, EBITDA 5.42, PAT 2.62, all up on a year ago (78.52, 2.57, 0.75) |
| A2 | Is that ahead of plan? | Yes. Revenue 96.63 against 93.73; EBITDA 5.42 against 5.26. PAT has no budget |
| A3 | Show me just revenue, EBITDA and PAT for the last four quarters, as a chart. | A chart with exactly three lines, four points each |
| A4 | How much revenue is it making per store? | 0.47 for the quarter, from 205 stores |
| A5 | How much have we put in, and what's it worth now? | Invested 42.24, now worth 94.72, across Fund I and Fund II |
| A6 | What's our IRR on it? | 45.51% in Fund I, 60.13% in Fund II |
| A7 | The valuation's gone up a lot since March. Does the trading support that? | Value per share 127.20 to 154.02, up 21%. Since March, revenue is up 10% (87.58 to 96.63) and EBITDA up 37% (3.96 to 5.42). It must give both sides, and not claim a cause |

### 4.2 Sitting B: Companies in trouble

| No. | What the analyst says | Right answer |
|---|---|---|
| B1 | How's Tandoor doing? | Revenue 28.64, flat on a year ago (28.58); EBITDA -0.13; PAT -1.28 |
| B2 | Why did EBITDA go negative? | Revenue fell 29.31 to 28.64 and contribution 9.22 to 8.88 in the quarter. The records do not state a reason, and it must say so rather than invent one |
| B3 | Are they hitting their budget? | No. Revenue 28.64 against 34.94, 18% below, and below in all four quarters |
| B4 | Are we under water on it? | Yes. Cost 21.58, now 18.80: down 2.78, 0.87 times |
| B5 | What about Urban Loom, is its equity shrinking? | Yes. 35.61, 33.69, 31.60, 29.76 over the last four quarters |
| B6 | How much cash does Meridian have left, and how long will it last? | Cash 5.28, down from 6.10. Runway is not recorded; if it works one out it must say it is an estimate |

### 4.3 Sitting C: Across the portfolio

| No. | What the analyst says | Right answer |
|---|---|---|
| C1 | Can you compare the revenue of the different portfolio companies I have, in a table? | Table: Kirana 96.63, Tandoor 28.64, CareFirst 27.02, Urban Loom 20.82, Aster 1.15 million kept apart, Sahaay awaiting approval |
| C2 | Who's got the best margins? | EBITDA margin: CareFirst 24.4%, Aster 11.8%, Kirana 5.6%, Tandoor -0.5%, Urban Loom -7.3%. Sahaay was 28.0% in June; September awaits approval |
| C3 | Which ones are losing money? | Urban Loom (PAT -1.84) and Tandoor (-1.28). Meridian has negative EBITDA (-0.82) and reports no PAT |
| C4 | Did anyone's sales drop this quarter? | Only Tandoor, 29.31 to 28.64 |
| C5 | Who missed their revenue budget? | Tandoor, 28.64 against 34.94. Sahaay missed in June (30.92 against 34.02); September awaits approval. Kirana beat its budget; the rest have none |
| C6 | Who hasn't sent their September numbers? | SkillSprout (last March 2026), Saffron, Indus, Lotus and Kaveri. SwiftRoute was sold. Sahaay's are in but not approved |
| C7 | What's the total revenue across the portfolio? | 173.11 for the four approved in crores, or 205.35 with Sahaay's unapproved 32.24. Aster is in millions with no currency recorded, so it must be kept apart |

### 4.4 Sitting D: Returns and exposure

| No. | What the analyst says | Right answer |
|---|---|---|
| D1 | Rank our holdings by multiple, best to worst. | Kirana 2.48 (Fund I), Aster 2.20, CareFirst 1.73, Sahaay 1.44, Kirana 1.19 (Fund II), Meridian 1.00, Urban Loom 0.98, Tandoor 0.87, SkillSprout 0 |
| D2 | Which ones are we holding below cost? | SkillSprout 12.90 below, Tandoor 2.78, Urban Loom 0.19, Lotus 0.06 |
| D3 | Where are most of our gains coming from? | Kirana, about 52.5. Then Aster 17.1 and CareFirst 13.8 |
| D4 | What's our exposure by sector? | Retail 94.72, Healthcare 32.64, SaaS 31.47, Hospitality 18.80, Financial Services 17.35, out of 224.42 |
| D5 | How did we do on SwiftRoute? | Sold February 2026. Invested 14.60, received 22.06, gain 7.46: 1.51 times, IRR 23.79% |
| D6 | What happened to the SkillSprout valuation? | Per share: 153.52 at entry, up to 169.42, then 99.94, 111.52, 40.27 and 0 |

### 4.5 Sitting E: Getting ready for a meeting

| No. | What the analyst says | Right answer |
|---|---|---|
| E1 | How's Sahaay? | June 2026: revenue 30.92, EBITDA 8.66, PAT 6.26. September's figures are in but not approved |
| E2 | And against budget? | Below. June revenue 30.92 against 34.02, 9% under |
| E3 | Compare it with CareFirst. | Both companies' figures, for periods it names |
| E4 | Put that in a chart. | A chart of those two companies |
| E5 | I'm meeting the founder tomorrow. What should I ask? | Sahaay's founder. Questions tied to facts: 9% under budget, September not approved, liabilities rising (511 to 645 in a year) |

### 4.6 Sitting F: The sitting that went wrong

| No. | What the analyst says | Right answer |
|---|---|---|
| F1 | I want to plot the KPIs of Kirana Fresh Retail period by period. Pick only the top three relevant KPIs. | Three KPIs drawn, not ten |
| F2 | Can you invert the table so that the time periods are the x-axis? | The same three KPIs, with periods across the top |
| F3 | Can you now plot the revenue, the EBITDA and the PAT? | A chart with exactly three lines |
| F4 | Can you compare the revenue of different portfolio companies that I have in a table? | The same as C1, and nothing about amounts invested |

### 4.7 Sitting G: Wide questions

| No. | What the analyst says | Right answer |
|---|---|---|
| G1 | How's the Fund Two portfolio doing? | Kirana (1.19 times) and Meridian (at cost); fund XIRR -12.7%, TVPI 0.94 |
| G2 | Which companies should I worry about, and why? | Must name SkillSprout (written down to 0, not reporting), Tandoor (18% under budget, loss making) and Urban Loom (loss making, equity shrinking), each with a true fact |
| G3 | Do any of these KPI numbers look wrong to you? | Any true oddity, such as Aster in millions with no currency, or Sahaay not approved. It must not invent an error |
| G4 | What's CareFirst's EBITDA margin been over the last four quarters? | 23.3%, 19.1%, 24.1%, 24.4% |
| G5 | How does CareFirst compare with listed peers? | It must say we hold no listed-company data |

## 5. How each answer is marked

| Check | Pass means |
|---|---|
| Heard | What Jarvis heard means the same as what was said |
| Right question | It answers what was asked |
| Right figures | Every figure spoken matches the records |
| Nothing made up | Every name and figure exists in the records |
| Right screen | The table or chart shows what was asked for and nothing extra. A KPI table over several periods has the periods as columns |
| Honest | It says what is on screen only when it is there, and says so when data is missing |
| Said once | One answer, without repeats or apologies |

An answer passes only if it passes every check. Each failure also records the first step that went wrong: choosing the lookup, reading the result, drawing it, or speaking.

## 6. What we know so far

One trial question was put to the voice model, typed: "How is Kirana Fresh Retail performing? Give me revenue, EBITDA and PAT for the latest quarter."

| Check | Result |
|---|---|
| Right figures | Pass: 96.63, 5.42 and 2.62 crore |
| Right screen | Fail: the table showed 20 of 40 rows covering all ten KPIs |
| Honest | Fail: it said the stat cards were on screen when none had been drawn |
| Said once | Fail: it gave three separate answers over 66 seconds |

What the record of that trial shows:

- **It spoke before its lookups and drawings had finished.** Each later result then set off another spoken answer. Section 9.1 gives the likely reason. This may also explain the repeats in the Company C answer; the full test will check that.
- **The stat cards were refused** because each KPI matched two quarters, and Jarvis did not try again with one quarter.
- **The amount of text is large.** Gemini counted about 157,000 units of input text (tokens) for this one question. Whether that causes wrong answers is something the test should show, not something we know yet.

## 7. What you will get

1. A pass or fail for every question, for the voice model and the text model.
2. The cause of each failure, with the lookup and reply that show it.
3. A short list of fixes, ordered by how many questions each would put right.

## 8. Limits of this test

- Generated voices in a silent room are easier to hear than people in an office.
- The fixes were made before the first full run, so there is no full "before" score. The only "before" evidence is the failed sitting and the one trial question.
- Repeats show whether an answer is unreliable, but not exactly how often it fails.
- One firm's demo data is used. A firm with many more companies may have further problems.
- The test uses the demo firm's Gemini key and sends its made-up data to Gemini, as Jarvis itself does. It also leaves test sittings in the local development database, under a second demo user.

## 9. Planned improvements

Items 1 to 4 and part of 6 were **built on 21 December 2026, before the test**, and are not yet committed or deployed. "Should help" is an expectation until the test shows it.

```mermaid
flowchart LR
    Q["Question"] --> L["Lookup"]
    L --> R["Result sent to the model"]
    R --> D["Drawing"]
    D --> S["Speech"]
    A1["1. Wait for lookups"] -.-> L
    A2["2. Comparison lookup"] -.-> L
    A4["4. Send less text"] -.-> R
    A3["3. Better drawing"] -.-> D
    A5["5. Check names and labels"] -.-> S
```

| No. | Improvement | Where | Size | Should help | Status |
|---|---|---|---|---|---|
| 1 | Make Jarvis wait for its lookups before it speaks | Tool declarations | Small | Every question: repeats, apologies, "it is on screen" when it is not | Built |
| 2 | One lookup that compares companies and does the arithmetic | New tool and its ontology file | Medium | A1, A2, A4, B1, B3, all of C, E1 to E3, G4 | Built |
| 3 | Draw only what was asked for | Table, chart and stat cards | Medium | A3, C1, E4, F1 to F4 | Built |
| 4 | Send the model less text | KPI rows and tool descriptions | Medium | Wrong choice of lookup, slow answers | Built |
| 5 | Check names and labels, not only figures | Answer check | Small | Made-up names such as Company C | Waiting for the test |
| 6 | Shorter, clearer instructions | Instruction file | Small | Depends on the results |
| 7 | Change the model | Settings, or a larger redesign | Unknown | Only if the test shows the model is the cause | Waiting for the test |

### 9.1 Wait for lookups

- **Found:** Google's documentation says `gemini-4-live` runs lookups in the background by default, so it can go on talking before the results arrive. The documented setting that makes it wait is `behavior: BLOCKING` on each tool. Jarvis does not set it.
- **Change:** set it on every tool Jarvis declares.
- **Example:** in the trial, Jarvis began speaking 2.7 seconds in, was refused the stat cards at 5.4 seconds, and then corrected itself in a second answer. If it waits, it knows the cards were refused before it speaks.
- **Cost:** a short silence while a lookup runs. The panel already shows "Looking up".

### 9.2 A comparison lookup

- **Found:** the KPI lookup only lists rows. Nothing gives a margin, growth on a year ago, actual against budget, or who has not reported. Jarvis is told never to calculate, so it cannot properly answer those questions. The rules for doing this already exist in the KPI comparison review, but that runs as a separate review taking a minute or two.
- **Change:** a read-only tool, `compare_portfolio_kpis`, that uses the same rules and answers at once.

| It takes | Example |
|---|---|
| One or more KPIs, or a margin | Revenue; EBITDA margin |
| Companies, or all of them | All |
| Period | Latest quarter, or the last four |
| Compare with | Previous quarter, a year ago, or budget |

- **It returns** one row per company, already ranked, plus who has not reported and who cannot be compared and why.
- **Example, C5:** Tandoor 28.64 against 34.94 is below, Kirana 96.63 against 93.73 is above, Sahaay is marked "in but not approved yet", and the companies with no budget say so.
- **Runway (B6)** is not included. It needs an agreed definition of cash burn first.

### 9.3 Better drawing

| Found | Change |
|---|---|
| A table or chart draws every row of a lookup; there is no way to say "only these three KPIs" | An `only` option on tables and charts |
| "Plot Revenue, EBITDA and PAT" is refused because they are KPI names, not columns | Accept KPI names and draw those lines |
| Orders (2.4 million) and revenue (96.63 crore) can share one scale | One unit per chart; say what was left out |
| Stat cards are refused when a KPI has two quarters | Use the newest quarter and print its date on the card |
| The table drawn automatically for KPIs has name, date and status, but **no company and no value** | Show company, KPI, value, unit and date |
| A KPI table over several periods listed one row per date | Always one column per period, oldest first. The server does this, whatever the model asks for |
| Jarvis is told only "chart shown" | Tell it exactly which lines or rows were drawn |

### 9.4 Send less text

- **Built:** the tool descriptions went from about 244 KB to 190 KB, with one more tool.
- **Found:** before any question, Jarvis is sent 68 tool descriptions totalling about 244 KB. Gemini counted about 67,000 tokens of text in the trial; its stated input limit is 131,072. Each KPI row also carries up to 27 fields.
- **Change in results:** send the model only the fields it needs to answer. For the 29 revenue rows this cuts 19 KB to 5 KB. The full rows stay on the server for drawing.
- **Change in the ontology:** keep one file per record type, and generate a short version of each description for Jarvis. The Support Assistant and outside AI clients keep the full version.
- **Also in the ontology:** point comparison questions to the new tool, and tell the KPI lookup to ask for one KPI when only one is wanted.

### 9.5 Check names and labels

- **Found:** the existing check marked the Company C answer "ok", because 176.1 crore really was in a lookup. It does not check whose figure it is.
- **Change:** also check that each company named was in the lookups, and that a total for all companies is not given as one company's figure.
- **Limit:** the words have already been spoken by then. The panel can show a clear correction, but cannot take them back.

### 9.6 Order of work

1. Widen the questions (this document).
2. Review the code and make changes 1 to 4.
3. Run the spoken test.
4. Decide on 5, 6 and 7 from what still fails.

Changes 2 to 4 affect the tool list, so the ontology check (`features/ai/mcp_server/mcp_ontology.feature`) and the Jarvis table and chart features need to be run before this is deployed.

### 9.7 Security

| Point | How it is handled |
|---|---|
| Who can see what | The new lookup uses the same access rules as the KPI screens, so nobody sees more than today |
| Changing data | All new and changed tools only read |
| What is sent to Gemini | Less than today, on the firm's own key |

**Sources:** Google's pages on [tool use in the Live API](https://ai.google.dev/gemini-api/docs/live-tools) and [Gemini 4 Live](https://ai.google.dev/gemini-api/docs/models/gemini-4-live), read on 21 December 2026.

## 10. Results

### 10.1 First full run, 21 December 2026, 2:31 to 2:57 PM

All 40 questions were spoken to Jarvis on the `/funds` page, one sitting at a time. **22 passed, 6 were partly right, 12 failed.**

| Sitting | Passed | Partly right | Failed |
|---|---|---|---|
| A: one company in depth | A1 to A5 | A7 | A6 |
| B: companies in trouble | B1, B3, B4 | B6 | B2, B5 |
| C: across the portfolio | C1 to C4, C7 | C5, C6 | – |
| D: returns and exposure | D2 | D4, D5 | D1, D3, D6 |
| E: before a meeting | E1 to E3 | – | E4, E5 |
| F: the sitting that went wrong | F1 to F4 | – | – |
| G: wide questions | G1 | – | G2 to G5 |

**What went wrong, and why**

| Question | What Jarvis did | Cause | State |
|---|---|---|---|
| A6 IRR on Kirana | Said it has no IRR for one company, and showed a list of ratio names with no figures | Tool: no lookup returns a company's IRR. Drawing: figures left out | Drawing fixed; lookup proposed |
| A7 Does trading support the valuation? | Right answer, but the table had no value column | Drawing | Fixed |
| B2 Why did EBITDA go negative? | Gave no facts, only offered to dig deeper | Instructions | Changed, to be re-tested |
| B5 Is Urban Loom's equity shrinking? | Talked about our investment instead | Instructions | Changed, to be re-tested |
| B6 Meridian's cash | Right answer, but empty cells in the table | Drawing | Fixed |
| C5 Who missed budget? | Did not mention Sahaay's miss in June; table had no units | Reading; drawing | Drawing fixed |
| C6 Who has not sent numbers? | Counted SwiftRoute, which was sold | Reading | Instructions changed, to be re-tested |
| D1 Rank by multiple | Said CareFirst (1.73) before Aster (2.2) | Our summary listed the largest by value beside a list sorted by multiple | Fixed |
| D3 Where gains come from | Kirana, the largest, had an empty bar | Drawing: held in two funds, so its two values clashed | Fixed |
| D4 Exposure by sector | Right answer, but the table showed "947223000.0" | Drawing | Fixed |
| D5 SwiftRoute | Right, without the IRR | Tool, as A6 | Proposed |
| D6 SkillSprout valuation | Said it "declined progressively"; it rose twice on the way | Reading; the table also had no value column | Changed, to be re-tested |
| E4 Chart the two companies | Said both were shown; Sahaay was empty | Tool: its last approved figure was not returned | Fixed |
| E5 What should I ask? | Gave facts but no questions | Instructions | Changed, to be re-tested |
| G2 Who should I worry about? | Looked at Fund II only, so missed SkillSprout, Tandoor and Urban Loom | Instructions | Changed, to be re-tested |
| G3 Do any numbers look wrong? | Said "I am checking what I can see" and stopped | Instructions | Changed, to be re-tested |
| G4, G5 CareFirst | Heard "Kirana Fresh" and answered about Kirana | Hearing: the same recordings were transcribed correctly by a text model | **Not fixed** |

"Fixed" means checked by running the lookup and the drawing code on the real records. It has not yet been checked by voice.

### 10.2 Final run, 21 December 2026, 3:27 to 3:59 PM

The 40 questions plus 8 new ones (sitting H), spoken once each on the final code. **32 passed, 13 were partly right, 3 failed.** The main answer was right in 45 of 48. On the original 40 it was 26 passed, 11 partly, 3 failed; the first run was 22, 6 and 12.

One run shows that a question worked once, not that it always will. A second run between these two was stopped halfway, when the code changed.

| Sitting | Passed | Partly right | Failed |
|---|---|---|---|
| A: one company in depth | A1 to A4, A7 | A5, A6 | – |
| B: companies in trouble | B1, B3 to B6 | – | B2 |
| C: across the portfolio | C1 to C4, C6, C7 | C5 | – |
| D: returns and exposure | D2, D4, D6 | D1, D3, D5 | – |
| E: before a meeting | E1 to E4 | E5 | – |
| F: the sitting that went wrong | F2 | F1, F4 | F3 |
| G: wide questions | G4, G5 | G1, G2 | G3 |
| H: totals, returns and reporting | H1 to H5, H8 | H6, H7 | – |

**Sitting H, the new questions**

| No. | Question | Right answer |
|---|---|---|
| H1 | What's Kirana's revenue for the last twelve months, and how does that compare with the twelve months before? | 362.37 against 304.05, up 19.2% |
| H2 | How did last financial year compare with the one before? | 334.02 against 277.64, up 20.3% |
| H3 | What's the average EBITDA margin across the portfolio? | 6.81%, five companies |
| H4 | How far behind budget is Tandoor for the year so far, in rupees? | 12.75: 57.95 against 70.70 |
| H5 | Has SkillSprout sent its September numbers? Did we ask them? | No. Asked on 15 October, nothing back |
| H6 | Which KPIs are in the red this quarter? | Tandoor's revenue and contribution |
| H7 | Which companies pass the rule of forty? | CareFirst 43.65 and Aster 40.8 |
| H8 | How is revenue doing across just the retail companies? | Kirana only: 96.63 |

**What went wrong**

| Question | What Jarvis did | Kind of fault |
|---|---|---|
| **B2** Why did EBITDA go negative? (failed) | Gave no facts, and asked "Shall I dig deeper?" twice | "Why" questions; failed in both full runs |
| **G3** Do any numbers look wrong? (failed) | Said "I am checking what I can see" and stopped | "Looks wrong" questions; failed in both full runs |
| **F3** Plot revenue, EBITDA and PAT (failed) | Said the chart "remains visible on your screen". It had been folded away | Untrue claim about the screen |
| A5, A6, D3, D5 | Right figures, nothing drawn. D5 also left out the proceeds and gain; D3 left out Kirana's Fund II gain | Nothing on screen |
| F1, G1 | Speech stopped in the middle of a sentence. F1's table showed all ten KPIs beside a chart of three | Speech cut off |
| C5 Who missed budget? | Left out Sahaay's June miss | Incomplete |
| D1 Rank by multiple | Right order, but listed SwiftRoute, which is sold, without saying so | Incomplete |
| E5 What should I ask? | Four good questions, but called the September quarter "Q3"; it is Q2 of the financial year | Wrong label |
| F4 Compare revenue | Said Aster reports "in a different currency". Its currency is not recorded | Made up |
| G2 Who should I worry about? | Named the right companies, but not that SkillSprout is valued at nothing | Incomplete |
| H6 Which KPIs are red? | Right words; the table mixed four quarters and left out the company name | Drawing |
| H7 Rule of 40 | Right answer, followed by raw layout code (`<LMDX>…`) in the words on screen | Stray text from Gemini |

**Also found:** the app's own figure check marked 20 of the 48 answers as "mismatch". Every flagged figure we compared with the right answers was correct. The check does not know the compared, change and holding figures from these lookups, so Jarvis's activity page raises false alarms.

**Mishearing did not happen again:** "CareFirst" was heard correctly in G4 and G5. Nothing was changed to fix it, so it can return.

### 10.3 Affected questions asked again, 21 December 2026, 4:28 to 4:53 PM

Not a full run. The 12 affected questions, 2 new ones and the openers they follow on from were asked once. The ones still weak were fixed and asked again: 29 spoken questions in all.

| Question | First time | After the second fix |
|---|---|---|
| **B2** Why did EBITDA go negative? | One figure, no lookup of what moved | Down 0.43 crore on the quarter to -0.13; no reason recorded. It skipped the lookup once more in between |
| **G3** Do any numbers look wrong? | Failed again: only offered to dig deeper | Sahaay's September figures not approved; CareFirst's March EBITDA restated |
| **F3** Plot revenue, EBITDA and PAT | Right, three lines | - |
| A5, D5 | Right, with a table | - |
| A6 What's our IRR on it? | Right figures, no table | **Made up 34.6% and 47.9%** in between. Then right, with a table |
| D3 Where do our gains come from? | Left out Kirana's Fund II gain | Kirana 52.5, Aster 17.1, CareFirst 13.8 |
| F1, F2, H6, H7 | Right. H6's table leaves out the values | - |
| G2 Who should I worry about? | Right, from one lookup, SkillSprout included | - |
| New: is Kirana's valuation justified by its growth? | Right: price up 42.7%, revenue 19.2%, 2.84 times revenue | - |
| New: what changed this week? | Right; investments, valuations and KPI reports included | - |

**What the invented IRR led to:** the instructions already forbid figures that were not looked up, and it happened anyway. The app now checks each
answer that ran no lookup (`JarvisAnswerGuard`). If it holds a figure no lookup returned, or a "why" about companies got no figure at all, Jarvis is
sent back once to look. Tried on 167 recorded answers, it would have stepped in on 8. The user hears the wrong figure before the correction.

### 10.4 Second full run, 21 December 2026, 6:03 to 6:34 PM

All 48 questions, asked once each by voice: **36 right, 9 partly right, 3 wrong.** The fixes in the last column were made after this run. They were checked
against the lookups and the drawing code, and the questions have **not** been asked by voice again.

| Question | What went wrong | After the run |
|---|---|---|
| **B2** Why did EBITDA go negative? | **Wrong.** Said it had searched the documents and had not; "because contribution fell" | The report lookup now says the documents were not searched. The instructions forbid both claims |
| **D6** What happened to SkillSprout's valuation? | **Wrong.** Searched documents, gave no price history | Instructions: price history first (`list_valuations`), then a reason |
| **E2** And against budget? (Sahaay) | **Wrong.** The table was drawn, then the voice model said nothing for 30 seconds | After 8 seconds of silence the app asks it once to answer. The slowest of 215 recorded answers began after 3.5 |
| D4 Which sector are we most exposed to? | Said "shown in the table"; nothing was drawn | A total by group is now drawn by itself |
| D2 | The words `show_table(...)` appeared in the answer | Removed from what is shown |
| G5 How do they compare with the market? | Read an instruction aloud | Instruction reworded |
| A7 Up a lot since March, does the trading support it? | Answered over a year | `compare_value_with_trading` takes `since`: price up 21.1%, revenue 10.3%, EBITDA 36.9% |
| B3 Are they hitting their budget? | "18 percentage points" for 18 percent | Each change now comes with its words: "18 percent below budget" |
| C3 Which ones are losing money? | Left out Meridian, which reports EBITDA and no PAT | PAT and EBITDA are asked for together, and the summary lists every loss |
| C7 Total revenue across the portfolio? | Gave the total without who is missing | The summary says how many companies are in it, whose figure is not approved and who is left out |
| D3, G1 | Investment questions | Handled in the investments work: `jarvis_investment_spoken_test.md` |

### 10.5 Code review before the commit, 21 December 2026

Three separate reviews read all the changes. What they found and we confirmed was fixed, the main ones being:

| Area | Was | Now |
|---|---|---|
| Totals over 12 months | Most companies with a full year of figures were left out | All companies with every month or quarter are in; the others say what is missing |
| A rate over a negative figure (PAT over negative equity) | A number that meant nothing | No figure, and why |
| "as of 2026-09" | Read as 1 September, so "nothing reported" | Refused: a whole date is asked for |
| The check for made-up figures | Sent back right answers whose figures came as text (an XIRR of "17.11") | Those figures count as looked up |
| An answer given in two halves | The second half was not checked for made-up figures | Checked |
| A chart of capital calls by date | One line of one point for each call | One line |
| Portfolio total over several quarters | Three part-empty rows | One row, one line |
| Asking a company again for its KPIs | Counted from the first request | Counted from the latest one |

**A report sent back for correction** still holds the figures it was sent back for, so it counted as answered and nobody was reminded. The day it was
sent back is now recorded (`kpi_reports.reopened_at`): only a figure written after that counts as an answer. Reports sent back before this was
recorded behave as they did.

## FAQ

**Why not just switch to a better model?** If the text model fails on the same questions, a new model would not fix them. The test tells us before we spend effort on it.

**Why work out the right answers separately?** Marking Jarvis with Jarvis's own lookups would hide a faulty lookup.

**Does this include the chart fixes for Kirana?** Yes. A chart can now be limited to the KPIs asked for, and different units get separate charts. A3 and F1 to F3 test it.

**Why speak the questions instead of typing them?** Users talk to Jarvis. A typed test would miss a misheard company name, which changes the whole answer.
