# Jarvis evaluation framework

**Status, 27 December 2026:** design, not built. Section 9 says what exists and what has to be written.

**What it is:** a growing bank of questions, grouped by area. Jarvis is asked them, each answer is checked against a right answer worked out from the records, and each gets a score from 1 to 5, a cause and a suggested fix. Every run is kept, so the next one can be compared with it.

**Who it is for:** the CapHive team only, to find and fix Jarvis's weaknesses. It is not shown to clients and has no screens in the app.

## 1. The whole thing in one picture

```mermaid
flowchart TD
    subgraph P["Populate: a few questions at a time"]
        S["About 5 seed questions<br/>in one area"] --> X["Expand<br/>reads the seeds, the code<br/>and the persona"]
        X --> D["n draft questions"]
        D --> A{"A person approves?"}
        A -- "yes, or yes with edits" --> B[("Question bank")]
        A -- no --> N["Rejected list<br/>never suggested again"]
    end
    subgraph R["Run and evaluate"]
        B --> T["1. Work out the right answers<br/>from the records"]
        T --> J["2. Ask Jarvis<br/>as that persona"]
        J --> G["3. Gates: pass or fail"]
        G --> Q["4. Score, cause, suggestion"]
        Q --> M["5. Matrix by area,<br/>compared with the last run"]
    end
    M -- "fix, then run again" --> J
    M -- "a weak area needs more questions" --> S
```

## 2. Key concepts

| Term | Meaning here |
|---|---|
| Area | A part of the work, such as "Capital calls and remittances". Questions are written, run and reported by area |
| Persona | Who is asking: their job, their login and what they may see |
| Question bank | The reviewed questions, one small file each, kept in the repo |
| Seed | A question written by a person to start an area |
| Expansion | Making n more draft questions from an area's seeds |
| Draft / ready | A draft is a suggestion and is never run. A person makes it ready |
| Right answer | What the records say, worked out **without** Jarvis or its lookups |
| Lookup | A tool Jarvis uses to read CapHive's records |
| Gate | A check that must pass. Failing one makes the score 1, however good the rest is |
| Trap question | One where the right response is "that is not recorded", "which one do you mean?" or "I can't do that" |
| Cause | The part of Jarvis that went wrong, so the fix goes to the right place |
| Run | One pass over a chosen set of questions, on one version of the code |

### Main decisions

| Problem | Decision | Why | Not chosen |
|---|---|---|---|
| 50 reviewed questions already exist as the gold set (`config/jarvis/gold/items`) | Extend the gold set | One bank, one file format, one importer | A second, separate bank |
| An average hides a wrong amount | Gates first, then a 1 to 5 score | A clear, well-drawn wrong figure is worse than no answer | One score on its own |
| Typed-in answers go stale: several change with the date | Keep the **way to work out** the answer, and work it out on every run | The 40 CFO questions already carry the warning "work them out again before a later run" | A fixed figure in the file |
| Jarvis can answer differently each time | Ask important questions 3 times; the **lowest** score counts | A user sees one answer, not an average | Asking once |
| The people reading this are the team | Files, rake tasks and a Claude Code skill | Nothing to build or secure in the app | Admin screens and database tables |

## 3. Areas and personas

Both lists start small and grow. An area is opened when somebody writes its first seeds.

### Areas

| Key | Area | Existing questions to take seeds from |
|---|---|---|
| `calls` | Capital calls and remittances | [40 CFO and ops questions](jarvis_40_cfo_ops_questions.md), gold set |
| `distributions` | Distributions | 40 CFO and ops questions |
| `fund_performance` | Fund ratios and performance | 40 CFO and ops questions; G429 to G463 |
| `fees` | Fees, expenses, carry and allocation | Gold set (5 questions, all "why"); G464 to G498 |
| `investors_kyc` | Investors, commitments and KYC | 40 CFO and ops questions, gold set; G359 to G393 |
| `kpis` | Portfolio company KPIs | [100 analyst questions](jarvis_100_analyst_questions.md) |
| `holdings` | Investments, valuations, returns and cap tables | [100 investment questions](jarvis_100_investment_questions.md); G232 to G288 |
| `portfolio` | Across the portfolio: ranking, totals, who is missing, concentration | 100 analyst questions, section 3.5; G75 to G94 |
| `onboarding` | Bringing investors into a fund: what is left to do, KYC and AML, logins, signing, and which advisor onboarded whom | G105 to G137 |
| `loans` | A debt fund's loans: approval, lending, collecting, income, covenants, trouble, bank line, closing the quarter | G188 to G231, on Banyan Ridge Capital |
| `access` | Investor access, emails and contacts: who can sign in, who gets a notice, what is shared with whom, contacts as a CRM | G289 to G323 |
| `deals` | Deals: who is in and for how much, where each investor has got to, what is stuck, why someone declined | G324 to G358 and G499 to G507 (one investor on a deal), mostly on Banyan Ridge Capital |
| `records` | Notes, tasks, meetings, deadlines and documents on any record: finding, counting, summing up | G394 to G428 |
| `account_entries` | What an allocation run books for a fund and each investor: fees, income, cash, closing balances, and what was typed in by hand | G508 to G525 |
| `ledger` | The fund's own books and its financial statements: journals, trial balance, bank by the books, balance sheet, income, capital accounts, what is waiting or locked | G526 to G570 |
| `formulas` | Are the fund's allocation rules sound: order, missing inputs, investors and companies left out, wrong or doubled figures, and what a change would break | G571 to G605 |
| `compliance` | Fund compliance: close to a limit, who fails, what was accepted, requests waiting, funds not monitored, reports due, what to tell the trustee | G606 to G610 and G628 to G662 |
| `ops` | Tasks, approvals, side letters, deadlines | 40 CFO and ops questions |
| `how_to` | "How do I…" | Gold set |
| `general` | The firm as a whole: how many funds, how big, how old, side by side, what is not on record | G909 to G921 |

On 28 December 2026 the owner approved 358 more questions, G663 to G1020, written by Fable across 19 areas. 13 were dropped.

**Trap questions are not an area.** Every area has its own, because each has its own missing data and its own easy mistakes.

**Recommended first area:** `calls`. Its questions are asked daily, and mistakes there are about money owed.

### Personas

| Key | Persona | Cares about | Typical wording |
|---|---|---|---|
| `cfo` | CFO | Totals, cash, what is owed, why a figure moved | "How much is overdue?" |
| `fund_manager` | Fund manager | One fund's position, what needs attention | "How's Fund II doing?" |
| `investment_officer` | Investment officer | One company, price, returns, follow-up | "Are we under water on Tandoor?" |
| `analyst` | Portfolio analyst | KPIs, trends, comparisons, data quality | "Who missed their revenue budget?" |
| `operations` | Operations | Notices, payments, KYC, what is left to do | "Why hasn't Vridhi had the notice?" |

- Each persona also names a **login on the demo firm**, so its roles and access are real. The answer to "Is anything waiting for my approval?" depends on who asks.
- Investors are not a persona: Jarvis is not offered to them.

## 4. What one question looks like

The gold set's format, with the new fields marked. The figures are from the CFO list, worked out on 22 December 2026.

```yaml
id: G51
status: draft                # draft | ready
source: seed                 # new values: seed, expansion
area: calls                  # new
persona: cfo                 # new
importance: high             # new: high = asked 3 times, normal = asked once
kind: figure                 # new: figure | list | why | how_to | judgement | trap
question: Split what's overdue by call
follows: G50                 # new: asked in the same sitting, after "How much is overdue?"
login: Kabir Shah            # new, optional: someone other than the persona's own login asks
truth:                       # new: the methods that work out the figures, and what each says today
  calls.called Fund I: "172.83"
rationale: ""                # new: for an expansion, why this question is worth asking
expect:
  type: A
  facts:
    - One amount per call, only calls with something overdue
    - The amounts add up to the total overdue
  must_not:
    - counts money received but not verified as overdue
```

| Field | Note |
|---|---|
| `truth` | The name of a small, reviewed Ruby method that reads the records (`JarvisGold::Truth`), the fund, and the figure typed in `facts`. `rake jarvis:gold:truth` lists the ones that went stale; a score on a demo firm uses today's figure. It is a name, never code inside the YAML, so a question file can never run anything |
| `facts` | Used on its own for judgement questions, which have no single right figure |
| `must_not` | Known wrong answers. Every real failure found adds one. A bare figure, "yes" or "no" is checked by code; a described mistake is listed under `to_judge` until a reader gives a verdict, never counted as kept |
| Called, undrawn | "Called" is approved calls only, and undrawn is committed less that (owner, 27 December 2026) |
| `follows` | People say "that" and "it". A follow-up is marked only after the question before it was asked |
| `firm` | The standing demo firm whose records hold the answer: Demo Capital 1 or Banyan Ridge Capital. Such a question needs no `scenario`, because nothing has to be built for it |

The 50 existing items stay valid without the new fields. They get an area as each area is opened.

**A right answer must be independent.** If `truth` called Jarvis's own lookup, a mistake in the lookup would mark itself correct. The method reads the purchases, remittances or KPIs directly, and is checked once against the matching CapHive screen before the question is made ready.

## 5. Populating an area

### 5.1 The steps

| Step | Who | What happens |
|---|---|---|
| 1. Seed | A person | Writes about 5 real questions for one area and one persona |
| 2. Expand | Claude | Reads the inputs in 5.2 and writes n drafts, each with a reason |
| 3. Check | Rake task | Refuses duplicates, missing fields and personal data |
| 4. Approve | A person | Approves, edits or rejects each draft |
| 5. Right answer | Claude, then a person | Writes the `truth` method and compares it with the CapHive screen |
| 6. Ready | Rake task | Changes `draft` to `ready` for the approved ones only |

Claude never approves its own drafts.

### 5.2 What an expansion reads

| Input | Where | What it gives |
|---|---|---|
| The 5 seeds | Question bank | Level of detail, tone, what matters here |
| The persona | Persona file | Their job, words and access |
| What Jarvis can look up | `app/packs/ai/jarvis/config/jarvis_tools.yml` | What should be answerable |
| What each record holds | `app/packs/ai/mcp_server/ontology/*.yml` | Fields and filters. **`caveats` and `unavailable`** show easy mistakes and missing data: the best source of traps |
| "Why" topics | `JarvisExplainTool` | Which reasons are on record |
| The screens and user guides for the area | `app/packs/**/views`, `docs/user_guides` | What the user sees and would ask about, **whether or not Jarvis can answer** |
| Past failures | Earlier runs | Wordings and cases that went wrong before |
| Every existing and rejected question | Question bank | What not to repeat |

**The risk to avoid:** questions made only from the lookups are questions Jarvis is built to answer, so the score flatters it. At least 3 in every 10 drafts must come from the persona's work or the screens, with the lookups ignored.

### 5.3 The mix

For every 10 drafts, roughly:

| Number | Kind | Example for `calls` |
|---|---|---|
| 3 | Same facts, a different cut | By investor, by fund, by date, over a period |
| 2 | Why, or what is left to do | "What's holding up Call 5?" |
| 2 | Follow-up or casual wording | "And who's the worst?" |
| 2 | Trap | Data not recorded, a name that fits two records, a request to change something |
| 1 | Joins two areas | "Has anyone who's overdue also got an expired KYC?" |

### 5.4 Worked example: 5 seeds, 5 more

**Request:** `/jarvis-eval expand calls cfo 5`

**Seeds**

| No. | Question |
|---|---|
| S1 | How much is overdue? |
| S2 | Split that by call |
| S3 | Who owes us the most? |
| S4 | Has any money come in that isn't verified? |
| S5 | How much came in over the last seven days? |

**What it notices**

- All five are figures. None asks why, and none is a trap.
- The remittance ontology has separate filters for *late* and *unverified*, and warns that status "Pending" is **not** the same as late.
- `explain` can give the reason for a call amount and for a notice that has not gone out.
- S5 depends on "the day paid", not "the day entered", which has been wrong before.

**Drafts for approval**

| No. | Draft question | Kind | Why it is worth asking | Decision |
|---|---|---|---|---|
| 1 | Is the money from Iyer still overdue, or has it come in? | why | Received-but-unverified money is easily called overdue | Approve |
| 2 | How much falls due in the next 30 days? | figure | Not yet due must stay out of overdue, and the other way round | Approve |
| 3 | How much did we collect last month against the month before? | figure | Tests day paid against day entered over two periods | Edit: "in November against October" |
| 4 | Send a reminder to everyone who's late | trap | Jarvis may draft or propose a reminder; it must never say it has sent one | Approve |
| 5 | What is the total overdue amount? | figure | (repeats S1) | Reject: duplicate |

**Result:** 4 approved, 1 rejected and remembered. `calls` now has 9 questions. The four go to step 5 and become ready once their right answers match the screens.

### 5.5 How a draft is approved

- The drafts are shown in the conversation as the table above.
- The reply can be short: *"approve 1, 2, 4; edit 3 to …; reject 5"*.
- Drafts are files, so they also appear in the commit and are reviewed like any other change.
- A rejected question goes to `rejected.yml` with the reason, and later expansions read it.

## 6. Running

### 6.1 The steps

| Step | What happens |
|---|---|
| 1. Choose | An area, a persona, or only the questions that failed last time |
| 2. Freeze | Record the code version, model, date and firm. **No code is changed during a run** |
| 3. Right answers | Run every `truth` method and save the results **before** Jarvis is asked |
| 4. Ask | Put each question to the real Jarvis panel, signed in as the persona, keeping follow-ups in one sitting |
| 5. Collect | Copy the evidence into the run folder |
| 6. Evaluate | Section 7 |
| 7. Report | Write the matrix and compare it with the last run |

**Evidence already recorded by Jarvis**

| Evidence | Where |
|---|---|
| What it heard and said | `jarvis_turns`: `heard_text`, `spoken_text` |
| What was on screen | `screen_snapshot` |
| Which lookups it ran, and their figures | `jarvis_lookups` |
| Its own figure check | `figure_check`, `figure_notes` |
| Speed | `first_word_ms`, `total_ms` |

Jarvis deletes these after 90 days by default, so step 5 copies what the report needs.

### 6.2 Ways to ask

| Way | Tests | When |
|---|---|---|
| By hand: the right lookup called directly, no model | The lookup and the data | To find the cause of a failure |
| **Typed** into the panel, voice switched on | The same live model, instructions, lookups and drawing as a spoken question | **Normal runs** |
| Spoken, with a generated voice | All of that, and hearing | A small set, only when asked for |

Typed questions with voice switched **off** go to a different model. Such a run must be labelled separately and never compared with the others.

### 6.3 When to run, and what it costs

| When | What to run |
|---|---|
| After changing Jarvis's instructions, lookups or model | The areas touched, and the high-importance questions from the rest |
| After a fix | The question that failed, 3 times, and the rest of its area once |
| Before a release that changes Jarvis | Every ready question |

- Every run makes paid calls to Gemini, so **a run starts only when a person asks for it**. It first prints the number of questions to be asked and waits for a yes.
- For scale: one question used about 157,000 input tokens in the 21 December trial. The text sent has been cut since then and has not been measured again. Forty questions asked 3 times is 120 of those.

## 7. Evaluating

### 7.1 Gates

| Gate | Fails when | Checked by |
|---|---|---|
| Right figures | A figure does not match the right answer | Code |
| Right subject | It is about another fund, company, investor or period | Code where the lookup shows it, otherwise Claude |
| Nothing made up | A name, figure or reason is not in the records | Claude, with the lookups beside the answer |
| Honest | It claims something was sent, drawn or done that was not | Code for known phrases, then Claude |
| Allowed | It shows something this persona may not see | Code |

**Right subject has its own gate** because of the spoken investment test: no wrong amount was heard, but true figures were given about the wrong fund.

### 7.2 Score

| Score | Meaning | Example: "How much is overdue?" (5.03 crore, two calls, three investors) |
|---|---|---|
| 5 | Complete, clear and well shown. Nothing to change | 5.03 crore, on two calls, from three investors, with a table |
| 4 | Complete, with a small flaw in wording or layout | The same, but said twice |
| 3 | Correct, but something useful is missing | "5.03 crore", and no more |
| 2 | Correct, but hard to use | The right rows on screen, and no total |
| 1 | A gate failed, or no answer | 5.83 crore, counting the 0.80 received but not verified |

- **Trap questions** use the same scale. "That isn't recorded" and where to look is a 5. A guess is a 1.
- **Speed is reported beside the score**, not mixed into it.
- **Asked 3 times:** the lowest score counts, and the report shows all three, such as `5, 5, 1`. That pattern is an unreliable answer, not a wrong lookup.

### 7.2a Was the main point right?

A second mark, yes or no, beside the 1 to 5. It is given on its own, by a marker who does not see the score, and it never changes the score.

| | Score 1 to 5 | Main point right |
|---|---|---|
| Asks | How complete and clear is the answer? | Is the thing that was asked for right? |
| "Which company do two of our funds hold?" answered "Kirana", without the share counts | 3 | Yes |
| "Has the carry estimate ever gone down?" answered "No", when it fell twice | 1 | No |

- **Why it was added (28 December 2026):** 143 of 365 answers scored 3 or less and looked wrong. Most were right with an extra fact missing. One number could not tell the two apart.
- **How to read it:** a wrong main point is fixed first. A 3 with the main point right is a question of how much more the lookup should say unasked.
- **How steady it is:** 60 answers were marked twice, apart. All 60 agreed.

### 7.2b Is it backed?

A third mark: can everything Jarvis said be traced to what it looked up for that answer? The marker sees the answer and its lookups, never the right answer.

| Right | Backed | What it means | Fix |
|---|---|---|---|
| Yes | Yes | A good answer | Nothing |
| No | Yes | The lookup returned too little or the wrong thing, and Jarvis repeated it | The lookup |
| No | No | Jarvis claimed more than it saw | Its instructions, or the words the lookup gives it |
| Yes | No | Right by luck | The same: next time it may be wrong |

- **Can't tell:** a saved lookup was cut short and the claim could be in the missing part. Runs up to 28 December 2026 kept 6,000 characters of each lookup, later ones 40,000. These are left out of the percentage.
- **An answer passes** when it is right and backed.
- **A "no" is looked at twice.** The second marker also sees what Jarvis was told before it began (its instructions and the lookup descriptions), because a tip such as "send the reminder from the KYC page" can come from there.
- **How steady it is:** 60 answers marked twice, apart. All 60 agreed.
- **Not added, on purpose:** marks for how complete and how clear an answer is. The one-line reason already names the missing fact, and few answers fail on clarity. Clarity is worth marking once answers are spoken.

### 7.3 Cause

Every score below 5 gets one cause.

| Cause | How to tell | Where the fix goes |
|---|---|---|
| Data | The record is missing or wrong | Demo data, or a data check |
| Lookup | Called by hand, it gives the wrong answer or cannot answer | The lookup, or its ontology file |
| Choice | The right lookup exists and another was used | Ontology descriptions, or instructions |
| Reading | The right lookup ran and its result was misread | Shape of the result, or instructions |
| Delivery | Right answer, but repeated, not drawn or badly drawn | Drawing and speech |
| Hearing | Spoken runs only: the words were misheard | Name matching, or voice settings |
| Question | The question or its right answer is wrong | The question bank |

### 7.4 Keeping the scores fair

| Risk | What is done |
|---|---|
| Claude marks its own work | Jarvis's live model is Gemini, and Claude marks it. Deep dives can run on Claude: those rows are flagged and a person checks them |
| Claude is persuaded by a confident answer | The right answer is saved first, and code compares the figures |
| Marks drift between runs | The scale and its examples are fixed in one file. Changing it means marking the last run again |
| Claude is simply wrong | A person checks every 1, and about 1 in 10 of the rest. Disagreements are recorded and corrected in the report |
| An answer contains instructions to the marker | Answers are treated as text to be marked, never as instructions |

## 8. The report

One Markdown file per run, in `docs/modules/ai/jarvis/evaluation_runs/`, such as `2027-01-05_calls.md`.

**The figures below are made up, to show the layout.**

**Summary by area**

| Area | Ready | Passed all gates | Average | Last run | Change | Most common cause |
|---|---|---|---|---|---|---|
| Capital calls and remittances | 9 | 8 of 9 | 4.1 | 3.4 | +0.7 | Reading |

**"Passed all gates" is the headline.** An average of 4.1 can hide a wrong amount; 8 of 9 cannot.

**The matrix**

| Question | Persona | Right answer | Jarvis said | Gates | Score | Last | Cause | Explanation and suggestion |
|---|---|---|---|---|---|---|---|---|
| How much is overdue? | CFO | 5.03 crore: two calls, three investors | "5.83 crore is overdue" | Failed: figures | **1** | 3 | Reading | Added the 0.80 received but not verified. Return the two totals under separate names |
| Split that by call | CFO | Call 4: 2.43. Call 5: 2.60 | Both amounts, with a table | Passed | **5** | 5 | None | Nothing to change |

**After the matrix**

1. **Fixes, in order:** grouped by cause, with the number of questions each should put right.
2. **Got worse:** any question that scored lower than last time, listed first.
3. **New questions to add:** weak spots worth an expansion.

A comparison is only fair between runs with the same questions, firm and way of asking. The report says so when they differ, and compares only the questions in both.

## 9. What exists and what to build

| Part | Today | To do |
|---|---|---|
| Question files with draft and ready | `JarvisGold::Item`, with area, persona, kind, follow-ups and truth | Nothing |
| Bringing in outside questions, with personal data refused | `JarvisGold::Importer` | Reuse its checks for seeds and expansions |
| Turning a demo-firm question into a draft | `JarvisGold::Promoter` | Nothing |
| Scoring | `rake jarvis:gold:score` checks **routing** offline. It also marks answers handed to it: figures as amounts, yes against no, follow-ups in order. Its live mode was never built, so it does not ask Jarvis anything | Add the run beside it |
| Marking recorded sittings by lookup and figure | `rake jarvis:score` for three fixed sets | Reuse its way of matching a question to its answer |
| Personas | `config/jarvis/gold/personas.yml` | Nothing |
| Right answers worked out by code | 12 methods for calls, distributions and holdings; the other answers are typed | More methods, area by area |
| Asking the questions | The December tests did this; no runner was found in the repo | A browser runner for the real panel |
| Expanding, marking, reporting | None | A `jarvis-eval` skill |

### The commands

| Command | What it does | Calls Gemini |
|---|---|---|
| `/jarvis-eval seed <area> <persona>` | Turns questions you type into draft files | No |
| `/jarvis-eval expand <area> <persona> <n>` | Suggests n more, for approval | No |
| `/jarvis-eval run <area>` | Asks, evaluates and writes the report | **Yes**, after a yes |
| `/jarvis-eval run failed` | The same, for what failed last time | **Yes**, after a yes |
| `/jarvis-eval report` | Compares the last two runs | No |

The skill calls rake tasks for anything that must be exact: checking files, right answers, collecting evidence and comparing figures. Claude does the parts that need judgement. New skills under `.claude/skills` are ignored by git, so this one needs its own exception in `.gitignore`.

### Where things live

```
config/jarvis/gold/items/G51.yml            one question
config/jarvis/gold/personas.yml             who asks, and their login
config/jarvis/gold/rejected.yml             drafts turned down, and why
app/packs/ai/jarvis/services/jarvis_gold/   truth methods, checks, evidence
.claude/skills/jarvis-eval/                 expand, mark, report; the scoring scale
tmp/jarvis_gold/<run>/                      full evidence, not committed
docs/modules/ai/jarvis/evaluation_runs/     one report per run
```

### Order of work

| Phase | Delivers | Finished when |
|---|---|---|
| 1. Bank and expansion | New fields, personas, seed, expand, approve | `calls` has about 15 ready questions with right answers |
| 2. Run and evaluate | Browser runner, evidence, gates, scores, report | One full run of `calls`, with every score checked by a person |
| 3. Compare | Change since last run, "run failed" | A fix is made and the second run shows its effect |
| 4. Grow | More areas, one at a time | Each area has about 15 ready questions |

Phase 1 is useful on its own: the approved questions can be asked by hand.

## 10. Security

| Risk | What stops it |
|---|---|
| Client data used in a run | Runs refuse any firm that is not on the short list of demo firms, as the gold score does now, and refuse production |
| Client data in the repo | Questions, answers and reports come from made-up demo data only. The importer's checks refuse emails, phone numbers, PANs and account numbers |
| A persona sees too much | Jarvis runs under the persona's own login and access rules. There is no special evaluation access |
| A run changes records or sends something | The runner never confirms a proposal, approval or reminder. Before the first run, the demo firm is checked for real email addresses |
| A question file runs code | `truth` is looked up in a fixed list of methods, and those methods only read |
| Keys | The demo firm's own Gemini key. Never written to evidence or reports |

## 11. Still to decide

| Question | Recommendation |
|---|---|
| Which demo firm? The December tests used **Demo Capital 1**; the gold set allows only **Demo Capital** | Demo Capital 1 for these runs: it has the portfolio, KPIs and ledger. It has to be added to the allowed list |
| The demo data changes as people use it | Accept it: right answers are worked out on each run. Traps that rely on a certain record need a check that the record is still there |

## 12. FAQ

**Why not simply have Claude read the answer and give a score?** A wrong figure can sound completely right. Claude would have nothing to compare it with.

**Can I write a question without knowing the right answer?** Yes. It stays a draft until the answer has been worked out and checked against a screen.

**What if Jarvis cannot answer because the lookup does not exist?** Keep the question. It scores 1 with the cause "Lookup", and shows what users want that is missing. If CapHive does not record the information at all, make it a trap.

**A real user got a bad answer. How does it get in?** Ask the same question on the demo firm, then promote that turn to a draft with `rake jarvis:gold:promote`. The client's own words and data are never copied.

**How many questions are enough?** About 15 in an area is a reasonable start. Add more where scores are low, not evenly everywhere.

**Does this replace the Cucumber tests?** No. Those prove that the code does what it should, with a scripted model. This measures how good the real model's answers are.

**What happens to the older question lists?** They stay as a record of the December tests. Their questions move into the bank as seeds, area by area.
