# Can Jarvis answer investment questions out loud?

**Checked:** 21 December 2026, on the local development copy, as a Demo Capital 1 admin.

**Answer:** in one run of 40 spoken questions, **25 were right, 6 partly right and 9 wrong.** Four of the 9 wrong answers have one cause: "Fund One" was taken for the wrong fund. The lookups themselves returned the right figures: the faults were in which fund or lookup was chosen, and in what was said.

**This is one pass.** A question answered right here worked once. It does not show that it always will. The fixes in section 5 came after the run and **have not been asked again by voice.**

The check of the lookups on their own is in [100 investment questions](jarvis_100_investment_questions.md).

## 1. Key concepts

| Term | Meaning here |
|---|---|
| Sitting | One conversation with Jarvis. Later questions lean on earlier ones ("it", "that") |
| Right | The figure or fact asked for, and correct |
| Partly | Nothing wrong was said, but part of the answer is missing or beside the point |
| Wrong | Another question was answered, or none |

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
| Runs | A trial of 12 questions, fixes and reviews, then this one full run |
| Code | The same from start to finish: compared before and after |

## 3. Result

```mermaid
pie showData
    title 40 spoken questions
    "Right" : 25
    "Partly" : 6
    "Wrong" : 9
```

| Person | Questions | Right | Partly | Wrong |
|---|---|---|---|---|
| Investment officer | 12 | 9 | 2 | 1 |
| Fund manager | 13 | 5 | 3 | 5 |
| CFO | 15 | 11 | 1 | 3 |

No wrong amount was heard in any answer. The danger is the other kind of mistake: a true figure about the wrong fund.

## 4. Every question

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

## 5. Why they went wrong, and what was done

| No. | Cause | Questions | What was done | Asked again? |
|---|---|---|---|---|
| 1 | **"Fund One" found the Open-ended Fund.** The firm's name, Demo Capital 1, holds a 1, and that was matched | D1, D2, G1, G3 | Being fixed in the KPI work, which owns the fund search. **Not fixed yet** | No |
| 2 | **An open question went to KPIs or warnings, not to the investment** | A1, C1 | The instructions now say these start with our investment: cost, value, multiple | No |
| 3 | **The share of value was looked up but not said, or the wrong lookup was used** | C3, C4, C5 | The instructions name the lookup and ask for the percentage. For a "top three", the last row now says what they are together | No |
| 4 | **Jarvis did not look up why two multiples differ** | G2 | The reason is in the lookup's note. The instructions now point to it | No |
| 5 | **"Valuation" was read as the value of our stake** | A3 | The instructions now say it is the price of a share over time | No |
| 6 | **The answer left something out** | B6, C7, F2 | Nothing. The lookup returns what was missing | – |
| 7 | **The question was unclear** | C6 | Nothing. "Them" followed a question on sectors | – |

## 6. What this run does not show

| Point | Detail |
|---|---|
| Cap table, income, planned deals, scenarios | Demo Capital 1 has none, so by voice only "not recorded" was tested. The lookups were checked on other firms |
| The fixes above | They need cause 1 fixed first, then the 15 questions that were not right asked again |
| Other voices and accents | One generated voice was used |

## FAQ

**Which failure matters most?** Cause 1. The figures sound right and belong to another fund. Until it is fixed, say the fund's full name.

**Why not run all 40 again now?** The fund search and other shared Jarvis code are about to change. A run before that would have to be done again.

**Were the failures in the lookups?** No. The right figure was available from a lookup every time.
