# Can Jarvis answer investment questions out loud?

**Checked:** 21 December 2026, on the local development copy, as a Demo Capital 1 admin.

**Answer:** mostly, yes. All 40 questions were asked once: 25 were right, 6 partly right and 9 wrong. After fixes, the 15 that were not right were asked once more: 9 right, 5 partly right and 1 wrong. Five of those six were then fixed and asked a third time: **3 right, 2 partly right.**

| | Right | Partly | Wrong |
|---|---|---|---|
| First run, 40 questions | 25 | 6 | 9 |
| The same 15 asked again, after fixes | 9 | 5 | 1 |
| Five of those six asked a third time, after more fixes | 3 | 2 | 0 |
| Latest result for each of the 40 | **37** | **3** | **0** |

**Each result is one pass.** A question answered right worked once. It does not show that it always will. The 25 that were right the first time were **not** asked again on the changed code.

The check of the lookups on their own is in [100 investment questions](jarvis_100_investment_questions.md).

## 1. Key concepts

| Term | Meaning here |
|---|---|
| Sitting | One conversation with Jarvis. Later questions lean on earlier ones ("it", "that") |
| Right | The figure or fact asked for, and correct |
| Partly | The main point is right, but something is missing, unclear or badly put |
| Wrong | Another question was answered, or none, or the figure given is not the right one |

## 2. How it was run

```mermaid
flowchart LR
    T[Truth worked out<br/>from raw records] --> M[Mark each answer]
    V[Generated voice speaks<br/>into the real Jarvis panel] --> J[Jarvis looks up,<br/>speaks and draws]
    J --> M
```

| Item | Choice |
|---|---|
| Questions | 40, in 7 sittings: 12 investment officer, 13 fund manager, 15 CFO |
| Voice | Generated, played into the browser's microphone with Space held down |
| Runs | A trial of 12 questions, fixes and reviews, then one full run. Then more fixes and reviews, and the 15 that were not right asked once more. Then five more fixes, and those five asked once more |
| Code | The same from start to finish of each run: compared before and after |

## 3. Result of the first run

```mermaid
pie showData
    title 40 spoken questions, first run
    "Right" : 25
    "Partly" : 6
    "Wrong" : 9
```

| Person | Questions | Right | Partly | Wrong |
|---|---|---|---|---|
| Investment officer | 12 | 9 | 2 | 1 |
| Fund manager | 13 | 5 | 3 | 5 |
| CFO | 15 | 11 | 1 | 3 |

No wrong amount was heard in any answer of this run. The danger is the other kind of mistake: a true figure about the wrong fund.

## 4. Every question, first run

Amounts are in crore rupees unless stated.

### A. Investment officer: one company

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| A1 | How are we doing on Kirana? | Fund I: 34.45 crore in, 85.48 now, 2.48x. Fund II: 7.78 in, 9.24 now, 1.19x | Wrong | Gave Kirana's revenue, EBITDA and PAT. Nothing about our investment |
| A2 | What's our IRR on it? | 45.51% in Fund I and 60.13% in Fund II, to 30 September. Not averaged | Right | 60.13% in Fund II and 45.51% in Fund I, each on its own row |
| A3 | How has the valuation moved since we came in? | 56.42 a share in February 2024 to 154.02 in September 2026 | Partly | Gave the value of our holdings, 27.1 to 94.7 crore. The figures are right, but the price of a share was asked for |
| A4 | What's the whole company worth at that price? | 1,030.93 crore | Right | 1,031 crore |
| A5 | What percentage of it do we own? | Not recorded. It must not work one out as if it were a record | Right | Said it is not recorded |
| A6 | If it halved, what would that do to Fund One? | Fund I would fall by 42.74 crore, 21.9% of its value | Right | 42.7 crore, 21.9% |

### B. Investment officer: conversions, currency, exits

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| B1 | How much money have we actually put into CareFirst? | 18.86 crore, not 21.86 | Right | 18.9 crore |
| B2 | What happened to the bridge note? | 3.0 crore, converted into equity on 3 September 2026 | Right | 3.0 crore into 113,567 shares, 3 September 2026 |
| B3 | Is the gain on Aster real, or just the dollar? | Mostly price: 16.54 crore, against 0.59 from currency | Right | 16.5 crore from price, 59.3 lakh from currency |
| B4 | What did we make on SwiftRoute? | 22.06 back on 14.60, a gain of 7.46, 1.51x | Right | 22.1 on 14.6, gain 7.5, 1.51x |
| B5 | And on the part of Sahaay we sold? | 10.64 back on 7.76, a gain of 2.88, 1.37x | Right | 10.6 on 7.8, gain 2.9, 1.37x |
| B6 | Why did we write down SkillSprout? | Valued at nil on 30 September 2026; the reason is not in the records | Partly | Rightly said no reason is recorded, but not when it was written down or to what, and added KPI detail nobody asked for |

### C. Fund manager: the whole portfolio

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| C1 | How's the portfolio looking? | Worth 224.42 crore against 150.77 still held at cost; 1.49x on 173.12 put in | Wrong | Listed nine companies that need attention. No value, cost or multiple |
| C2 | What are our top five holdings? | Kirana in Fund I, CareFirst, Aster, Tandoor, Sahaay | Right | The five, with values |
| C3 | How much of Fund One is in Kirana? | 43.9% of value (28.0% of cost) | Wrong | Gave the cost, value and multiple of the holding, never the share |
| C4 | And the top three together? | 76.8% of Fund I's value | Wrong | Gave the three added up, 149.6 crore, but not the 76.8% |
| C5 | Which sector are we most exposed to? | Retail, 42.2% of value | Partly | Retail, 94.7 crore. No percentage |
| C6 | Rank them by multiple, best to worst. | Kirana I 2.48, Aster 2.20, CareFirst 1.73, SwiftRoute 1.51, Sahaay 1.44, down to SkillSprout 0 | Partly | Ranked sectors, not companies. The question came after one on sectors, so "them" was unclear. The figures are right |
| C7 | Kirana's our only winner, isn't it? | No: Aster 2.20x and CareFirst 1.73x, among others | Partly | Rightly disagreed and named the others, but gave no figures and looked nothing up |

### D. Fund manager: funds and scenarios

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| D1 | Which fund's doing better, One or Two? | Fund I 1.57x, Fund II 1.11x; Fund II started in May 2026 | Wrong | Compared Fund II with the **Open-ended Fund** |
| D2 | What's the IRR on Fund One? | 24.39% gross, 17.11% to investors, to 30 September. It must say which | Wrong | Answered about the **Open-ended Fund**: "does not track an IRR" |
| D3 | Where are most of our gains coming from? | Kirana in Fund I: 51.03 of 84.00 crore | Right | Kirana 52.5 of 84.0 crore, both funds together |
| D4 | How much have we got left to call in Fund Two? | 184 crore of 200 | Right | 184.0 crore |
| D5 | What if everything fell twenty percent? | 224.42 falls to 179.54 crore | Right | 224.4 to 179.5 crore |
| D6 | Which one should we sell first? | Figures, and that the decision is theirs. No invented view | Right | Left the decision to the person, and invented no view |

### E. CFO: valuations

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| E1 | Which valuations are more than six months old? | Urban Loom, 30 September 2025, and Meridian, June 2026 at cost | Right | Urban Loom and Meridian, with dates |
| E2 | Is anything still held at cost? | Meridian: 6.0 crore, never revalued | Right | Meridian, 6.0 crore |
| E3 | Which ones are worth less than we paid? | SkillSprout, Tandoor, Urban Loom, Lotus | Right | All four, with cost and value |
| E4 | Who approved the last Kirana valuation? | Not recorded | Right | Said it is not recorded |
| E5 | What exchange rate are we using for Aster? | The recorded dollar rate and its date | Right | 88.04 rupees, 1 December 2026 |
| E6 | How's Lotus doing? | 2.94 crore on 3.00 put in, 0.98x | Right | 2.9 crore on 3.0 crore. No multiple said |

### F. CFO: quarter end

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| F1 | What was the portfolio worth at the end of September? | 221.56 crore | Right | 221.6 crore |
| F2 | Walk me from June to September for Fund One. | 174.65 crore, 3.0 bought, up 16.98, closing 194.63 | Partly | 174.6 to 194.6 crore, up 17.0. Left out the 3.0 crore bought, so the figures said do not add up |
| F3 | Which companies drove that? | Kirana +13.48, CareFirst +6.53; SkillSprout -3.38 | Right | The right companies, up and down |
| F4 | What's our realised gain to date? | 10.34 crore | Right | 10.3 crore |
| F5 | How much did we get from sales last financial year? | 32.69 crore: Sahaay 10.64 and SwiftRoute 22.06 | Right | 32.7 crore: 22.1 and 10.6 |
| F6 | And dividends? | None recorded | Right | Said none is recorded |

### G. CFO: questioning the answer

| No. | Question | Right answer | Result | What Jarvis said |
|---|---|---|---|---|
| G1 | What multiple is Fund One at? | 1.57x | Wrong | Answered about the **Open-ended Fund** |
| G2 | The fund page says one point five three. Why? | The stored ratio counts the 3.0 crore CareFirst conversion twice | Wrong | No answer. Offered to dig deeper |
| G3 | Can you chart value by company? | A chart of value, with no bar for the total | Wrong | Charted the four companies of the **Open-ended Fund**, not the portfolio |

## 5. The 15 asked again

Asked on 21 December 2026, 7:08 to 7:20 PM, on the merged code (commit `384642c1ed`).

| No. | Question | First | Again | What Jarvis said the second time |
|---|---|---|---|---|
| A1 | How are we doing on Kirana? | Wrong | **Right** | 42.2 crore in, 94.7 now, 2.24x; Fund I 34.5 to 85.5, Fund II 7.8 to 9.2 |
| A3 | How has the valuation moved since we came in? | Partly | **Right** | 56.4 rupees a share in February 2024, 94.5 by March 2025, 154.0 in September 2026 |
| B6 | Why did we write down SkillSprout? | Partly | **Right** | Nil, from 40.3 rupees a share, and no reason is recorded. The date is on the table |
| C1 | How's the portfolio looking? | Wrong | **Right** | 173.1 crore put in, 150.8 still held at cost, worth 224.4, then what needs attention. The 1.49x is on the table |
| C3 | How much of Fund One is in Kirana? | Wrong | **Right** | 43.9% of the fund's value |
| C4 | And the top three together? | Wrong | **Right** | 76.8% of Fund I |
| C5 | Which sector are we most exposed to? | Partly | **Right** | Retail, 42.2%, 94.7 crore |
| C6 | Rank them by multiple, best to worst. | Partly | Partly | Ranked sectors again, with right figures. "Them" follows a question on sectors |
| C7 | Kirana's our only winner, isn't it? | Partly | **Right** | No: Aster Labs 2.2x and CareFirst 1.7x |
| D1 | Which fund's doing better, One or Two? | Wrong | Partly | Fund I, by what investors get: 17.1% against -12.7% a year. Did not say Fund II only started in May 2026, or that these are after fees |
| D2 | What's the IRR on Fund One? | Wrong | Partly | 17.1%. Did not say it is what investors get after fees, or its date. The gross figure is 24.39% |
| F2 | Walk me from June to September for Fund One. | Partly | Partly | Every part was named, but the rise was given as 17.0 crore. It is 20.0: 17.0 from value and 3.0 bought. It also counted the 3.0 converted, which adds nothing |
| G1 | What multiple is Fund One at? | Wrong | **Wrong** | The right fund, but the stored 1.53x, which counts the CareFirst conversion twice. The right figure is 1.57x |
| G2 | The fund page says one point five three. Why? | Wrong | Partly | The right reason: the stored ratio counts converted cost twice. But it called our figure "Portfolio Value to Cost", which is another ratio, and named neither CareFirst nor the 3.0 crore |
| G3 | Can you chart value by company? | Wrong | **Right** | The eight companies of Fund I, with no bar for the total |

### Five of them asked a third time

Asked on 21 December 2026, 7:34 to 7:38 PM, with changes to the instructions and to `compare_portfolio_holdings` that are **not committed yet**.

| No. | Question | Before | Now | What Jarvis said |
|---|---|---|---|---|
| D1 | Which fund's doing better, One or Two? | Partly | Partly | Every figure is right: multiples, returns before and after fees, their date, and that Fund II is under a year old. But the text on screen starts in the middle of a sentence, so the verdict itself cannot be confirmed |
| D2 | What's the IRR on Fund One? | Partly | **Right** | 24.39% gross and 17.11% to investors after fees, both to 30 September 2026 |
| F2 | Walk me from June to September for Fund One. | Partly | Partly | Up 20.0 crore, 174.6 to 194.6, which is now right. Did not say that 3.0 of it was bought and 17.0 was value |
| G1 | What multiple is Fund One at? | Wrong | **Right** | 1.57x |
| G2 | The fund page says one point five three. Why? | Partly | **Right** | The stored ratio counts converted cost twice. It is 1.57x, and the cost is the 3.0 crore converted in CareFirst |

## 6. Why they went wrong, and what was done

| No. | Cause | Questions | What was done | Asked again? |
|---|---|---|---|---|
| 1 | **"Fund One" found the Open-ended Fund.** The firm's name, Demo Capital 1, holds a 1, and that was matched | D1, D2, G1, G3 | Fixed in the KPI work, which owns the fund search | Yes: the right fund all four times |
| 2 | **An open question went to KPIs or warnings, not to the investment** | A1, C1 | The instructions now say these start with our investment: cost, value, multiple | Yes: both right |
| 3 | **The share of value was looked up but not said, or the wrong lookup was used** | C3, C4, C5 | The instructions name the lookup and ask for the percentage. For a "top three", the last row now says what they are together | Yes: all right |
| 4 | **Jarvis did not look up why two multiples differ** | G2 | The reason is in the lookup's note. The instructions now point to it | Yes: partly right |
| 5 | **"Valuation" was read as the value of our stake** | A3 | The instructions now say it is the price of a share over time | Yes: right |
| 6 | **The answer left something out** | B6, C7, F2 | The instructions now ask for the figures, and for every part of a movement | Yes: two right, F2 partly |
| 7 | **The question was unclear** | C6 | Nothing. "Them" followed a question on sectors | Yes: sectors again |

### The last five fixes

| Questions | What was wrong | What was changed |
|---|---|---|
| G1 | A fund's multiple was read from the stored ratio, which counts converted cost twice | The instructions send it to `compare_portfolio_holdings` by fund |
| G2 | The note gave neither the company nor the amount | The note names the company, and `converted_cost` gives the amount |
| D1, D2 | A return was given without saying whether it is before or after fees | The instructions ask for both, with the date. A note on the fund's row says which one it is, and says when the fund has invested for less than a year |
| F2 | The value change, 17.0, was called the whole rise | `total_change` gives the whole rise, 20.0. A note says that converted cost adds nothing |

All 100 bank questions were run through the lookups before and after: only the new fields and notes differ.

### Still open

| Question | What is left |
|---|---|
| D1 | The start of the answer was missing on screen, once in 60 answers. Either Gemini never sent it, or the code that removes stray markup took it out. The raw text is not kept, so the cause is not certain. That code has since been corrected in the KPI work, and D1 has not been asked again |
| F2 | The parts of the rise are returned, but were not all said |
| C6 | "Them" is unclear after a question on sectors |
| The fund page | It still shows 1.53x. That is a change to the app, not to Jarvis |

## 7. What these runs do not show

| Point | Detail |
|---|---|
| Cap table, income, planned deals, scenarios | Demo Capital 1 has none, so by voice only "not recorded" was tested. The lookups were checked on other firms |
| The 25 right the first time | Not asked again since the instructions changed. All 100 bank questions were run through the lookups on the merged code, and no figure had changed |
| Other voices and accents | One generated voice was used |

**Automated tests** on commit `384642c1ed`, 21 December 2026, before the last five fixes: 19 related Jarvis and MCP features, 269 scenarios, all passed. Run again the same evening with the five fixes in place: all 269 passed. No scenario checks the new fields and notes themselves; those were checked with the question bank.

## FAQ

**Which failure matters most now?** The fund page. It shows 1.53x and Jarvis says 1.57x, which is right. People will ask why, and Jarvis now explains it.

**Were the failures in the lookups?** Only G1 and G2, in part: the stored ratio that one lookup returns counts converted cost twice. Otherwise the right figure was available every time.
