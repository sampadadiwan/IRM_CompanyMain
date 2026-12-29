# 100 investment questions: can Jarvis's tools answer them?

**Checked:** 21 December 2026, on the local development copy, with today's changes (committed on local `main`, `384642c1ed`; not pushed or deployed). All 100 were run again on that code: no figure had changed.

**Answer:** 82 of 100 are fully answered by a lookup Jarvis has. 9 are partly answered, and 9 ask for something the firm has not recorded. 60 of the 100 rely on the new lookup, `compare_portfolio_holdings`.

This checks the **tools**. Whether Jarvis picks the right tool and says the answer well is a separate question, covered by the [spoken test](jarvis_investment_spoken_test.md). The same check for company KPIs is in [100 analyst questions](jarvis_100_analyst_questions.md).

## 1. Key concepts

| Term | Meaning here |
|---|---|
| Holding | What one fund has in one company. Kirana is two holdings: one in Fund I, one in Fund II |
| Invested | Everything put in, including the part since sold |
| Cost of what is held | The cost of the units still held. For Fund I: 145.33 invested, 122.98 still held |
| Value | What the units held are worth at the latest valuation |
| Multiple | Value plus sale proceeds, divided by invested |
| Mark | The price a holding is valued at. "At cost" means nobody has valued it since it was bought |
| Conversion | One instrument turned into another, such as a note into shares. Its cost moves and is counted **once** |
| Price and currency effect | How much of a gain came from the price, and how much from the exchange rate |

Amounts are in crore rupees unless stated. "Fund I" is Demo Capital 1 Fund I.

## 2. Result

```mermaid
pie showData
    title 100 questions
    "Answered" : 82
    "Partly" : 9
    "Not recorded" : 9
```

| Person | Questions | Answered | Partly | Gap | Not recorded |
|---|---|---|---|---|---|
| Investment officer | 35 | 30 | 2 | 0 | 3 |
| Fund manager | 35 | 29 | 3 | 0 | 3 |
| CFO | 30 | 23 | 4 | 0 | 3 |

**How it was checked**

| Check | Result |
|---|---|
| Truth worked out from raw purchases, sales, conversions, prices and rates, without the lookup | Done first |
| Truth against a stored ratio | 194.63 ÷ 122.98 = 1.5826, the stored "Portfolio Value to Cost" for 30 September |
| Lookup against the holding pages (Aster, Kirana, CareFirst) | Same cost, value and gain, to the rupee |
| Lookup for each question, as a Demo Capital 1 admin | Compared with the truth. Nothing was written |
| Queries per answer | 4 to 20, whatever the number of holdings |

## 3. The questions

### 3.1 Investment officer: one investment

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 1 | How are we doing on Kirana? | Answered | `compare_portfolio_holdings` | Two holdings: Fund I 34.45 in, 85.48 now, 2.48x; Fund II 7.78 in, 9.24 now, 1.19x |
| 2 | What's our IRR on it? | Answered | `compare_portfolio_holdings` | 45.51% in Fund I, 60.13% in Fund II, to 30 Sep; never averaged |
| 3 | How much did we put in, and when? | Answered | `list_portfolio_investments` | Three purchases: 9 Feb 2024, 30 Apr 2025, 20 May 2026; 42.24 in all |
| 4 | What price did we pay last time, and what's it worth now? | Answered | `compare_portfolio_holdings` | 129.74 in May 2026, 154.02 now |
| 5 | How has the Kirana valuation moved since we came in? | Answered | `list_valuations` | 56.42 to 154.02 across six valuations |
| 6 | How long have we held Aster? | Answered | `compare_portfolio_holdings` | Since 19 Nov 2024: 2.1 years |
| 7 | What have we got in CareFirst? | Answered | `compare_portfolio_holdings` | 18.86 paid (15.86 equity, 3.0 bridge note, converted); worth 32.64 |
| 8 | What happened to the CareFirst bridge note? | Answered | `list_stock_conversions` | 3.0 crore of cost, converted into 113,567 equity shares on 3 Sep 2026 |
| 9 | So did we put in twenty-one crore or eighteen? | Answered | `compare_portfolio_holdings` | 18.86; 21.86 counts the converted 3.0 twice |
| 10 | Is Tandoor worth what we paid? | Answered | `compare_portfolio_holdings` | No: 21.58 paid, 18.80 now, 0.87x |

### 3.2 Investment officer: valuations

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 11 | When did we last revalue Urban Loom? | Answered | `compare_portfolio_holdings` | 30 Sep 2025, 447 days ago |
| 12 | Which valuations are more than six months old? | Answered | `compare_portfolio_holdings` | Urban Loom and Meridian |
| 13 | Which companies are still sitting at cost? | Answered | `compare_portfolio_holdings` | Meridian: price source is cost, never valued |
| 14 | Who got marked down last quarter? | Answered | `compare_portfolio_holdings` | SkillSprout -3.38, Tandoor -0.93, Lotus -0.03 |
| 15 | Who got marked up the most? | Answered | `compare_portfolio_holdings` | Kirana Fund I, +13.48 |
| 16 | What's the whole company worth at our mark for Kirana? | Answered | `compare_portfolio_holdings` | 1,030.93 crore |
| 17 | What percentage of Kirana do we own? | Not recorded | `get_cap_table` | No cap table is recorded for this firm. In firms that have one, the lookup gives our share |
| 18 | What revenue multiple is Kirana valued at? | Answered | `compare_value_with_trading` | 2.84 times twelve months of revenue: 1,030.93 over 362.37. It was 2.38 a year before |
| 19 | How did we arrive at the SkillSprout valuation? | Partly | `list_valuations`, then `find_in_company_documents` | The price history comes back. The papers give the basis of the entry price only; nothing says how the nil value was set |
| 20 | How does Aster's price compare with the mark before? | Answered | `compare_portfolio_holdings` | 3.31 dollars against 2.49, up 32.9% |

### 3.3 Investment officer: exits and trouble

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 21 | What did we make on SwiftRoute? | Answered | `compare_portfolio_holdings` | 22.06 back on 14.60, gain 7.46, 1.51x |
| 22 | How much of Sahaay have we sold? | Partly | `list_portfolio_investments` | 8 lakh units sold of 20 lakh bought, as two rows. The 40% is left to the model |
| 23 | What multiple did we get on the part we sold? | Answered | `compare_portfolio_holdings` | 1.37x: 10.64 on 7.76 |
| 24 | What have we written off? | Answered | `compare_portfolio_holdings` | SkillSprout, 12.90 put in, now nil |
| 25 | Which ones are under water? | Answered | `compare_portfolio_holdings` | SkillSprout, Tandoor, Urban Loom, Lotus |
| 26 | When did SkillSprout go to zero? | Answered | `list_valuations` | 30 Sep 2026; 40.27 in March |
| 27 | Why did we write it down? | Not recorded | – | The write-down and its date come back, with a note that no reason is recorded |
| 28 | What have we sold this year? | Answered | `list_portfolio_investments` | SwiftRoute, 9 Feb 2026, 22.06 |

### 3.4 Investment officer: new money and follow-up

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 29 | What have we bought in the last six months? | Answered | `list_portfolio_investments` | CareFirst bridge note and the open-ended fund's purchases |
| 30 | What would Tandoor have to be worth for us to get two times? | Answered | `compare_portfolio_holdings` | 43.16 |
| 31 | Is Kirana's EBITDA growing as fast as its valuation? | Answered | `compare_value_with_trading` | Faster. The price rose 42.7% in a year; twelve-month EBITDA went from 8.83 to 17.76, about double |
| 32 | What did the investment committee note on CareFirst say? | Answered | `find_in_company_documents` | April 2025: 700,000 equity shares at 226.61 rupees, 15.86 crore, with the thesis. June 2026: a note for the bridge note, approved up to 3.3 crore |
| 33 | Have we invested in any EdTech? | Answered | `compare_portfolio_holdings` | SkillSprout, under the sector Education. Asking for "EdTech" is refused with the list of sectors |
| 34 | What's in the pipeline? | Answered | `list_deals` | Deals the firm records |
| 35 | What do we expect from Kirana next year? | Not recorded | – | No forecast of value is recorded |

### 3.5 Fund manager: the whole portfolio

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 36 | How's the portfolio looking? | Answered | `compare_portfolio_holdings` | 224.42 now against 150.77 cost of what is held; 1.49x on 173.12 put in |
| 37 | What are our top five holdings? | Answered | `compare_portfolio_holdings` | Kirana I, CareFirst, Aster, Tandoor, Sahaay |
| 38 | How much of Fund One is in Kirana? | Answered | `compare_portfolio_holdings` | 43.9% of value, 28.0% of cost, when the fund is named. For the company alone it gives 38.1%, its share of all three funds |
| 39 | And the top three together? | Answered | `compare_portfolio_holdings` | 76.8% of value |
| 40 | Rank them by multiple. | Answered | `compare_portfolio_holdings` | Kirana I 2.48, Aster 2.20, CareFirst 1.73 at the top |
| 41 | Rank them by IRR. | Answered | `compare_portfolio_holdings` | Kirana II 60.13, CareFirst 53.53, Aster 52.13 |
| 42 | Which sector are we most exposed to? | Answered | `compare_portfolio_holdings` | Retail, 42.2% of value |
| 43 | Are we too concentrated? | Partly | `compare_portfolio_holdings` | Kirana is 43.9% of value and 28.0% of cost. **The fund's own limit is missing:** Compliance records a breach, 14.54% of investable funds against 13%, and no lookup reads it |
| 44 | How many companies are we in? | Answered | `compare_portfolio_holdings` | 13: 12 held and SwiftRoute sold (Kirana is in two funds) |
| 45 | What's our worst investment? | Answered | `compare_portfolio_holdings` | SkillSprout, a loss of 12.90 |

### 3.6 Fund manager: performance and funds

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 46 | What multiple is Fund One at? | Answered | `compare_portfolio_holdings` | 1.57x: 194.78 plus 32.69, over 145.33 |
| 47 | What's Fund One's IRR? | Answered | `list_fund_ratios` | Gross 24.39%, net to investors 17.11%, to 30 Sep |
| 48 | Which fund is doing better, One or Two? | Answered | `compare_portfolio_holdings` | Fund I by multiple; Fund II is seven months old |
| 49 | Where are most of our gains coming from? | Answered | `compare_portfolio_holdings` | Kirana I: 51.03 of 84.00 |
| 50 | Without Kirana, how would Fund One look? | Answered | `compare_portfolio_holdings` | 109.30 now, 1.28x |
| 51 | Is the gain on Aster real or just the dollar? | Answered | `compare_portfolio_holdings` | 16.54 price, 0.59 currency |
| 52 | What did the portfolio do last quarter? | Answered | `compare_portfolio_holdings` | 188.43 to 221.56: 14.5 bought, 18.62 rise |
| 53 | What was Fund One worth in March? | Answered | `compare_portfolio_holdings` | 165.40 |
| 54 | Show me Fund One's value at each of the last four quarter ends. | Partly | `compare_portfolio_holdings` | Each date is right (165.40, 174.65, 194.63), but takes one lookup for each quarter end |
| 55 | What's our DPI on Fund One? | Answered | `list_fund_ratios` | The stored DPI, with its date |

### 3.7 Fund manager: what if and what next

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 56 | If Kirana halved, what would happen to Fund One? | Answered | `compare_portfolio_holdings` | Down 42.74, 21.9% of the fund's value |
| 57 | What if we sold Kirana at three times? | Answered | `compare_portfolio_holdings` | 126.71 across both funds, 31.99 more than now |
| 58 | What if everything fell twenty percent? | Answered | `compare_portfolio_holdings` | 224.42 falls to 179.54 |
| 59 | How much have we got left to invest in Fund Two? | Answered | `list_funds` by name | 184 crore uncalled of 200 |
| 60 | What should we sell first? | Partly | `compare_portfolio_holdings` | The figures come back. The choice is a judgement |
| 61 | Which ones have we held longest? | Answered | `compare_portfolio_holdings` | Kirana I, since Feb 2024, 2.9 years |
| 62 | What's coming up that I should worry about? | Answered | `list_fund_deadlines` | Recorded deadlines |

### 3.8 Fund manager: checks and wrong assumptions

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 63 | Kirana's our only winner, isn't it? | Answered | `compare_portfolio_holdings` | No: Aster 2.20x, CareFirst 1.73x, SwiftRoute 1.51x and others |
| 64 | We've lost money on Sahaay, right? | Answered | `compare_portfolio_holdings` | No: 1.44x, up 8.60 |
| 65 | Didn't we exit Aster last year? | Answered | `compare_portfolio_holdings` | No, it is still held |
| 66 | What changed in the portfolio this month? | Answered | `what_changed` | Investments and valuations recorded since a date are now counted and named |
| 67 | How do we compare with other funds of our vintage? | Not recorded | – | No benchmark is recorded |
| 68 | What are our reserves for follow-ons? | Not recorded | – | No reserve is recorded |
| 69 | Which of ours are due an exit? | Not recorded | – | No planned exit date is recorded |
| 70 | How's Lotus doing? | Answered | `compare_portfolio_holdings` | Just below cost: 2.94 on 3.00 |

### 3.9 CFO: cost, value and gains

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 71 | What's the total cost and value of our investments? | Answered | `compare_portfolio_holdings` | 150.77 held at cost, 224.42 value |
| 72 | Split that by fund. | Answered | `compare_portfolio_holdings` | Fund I 122.98 and 194.78; Fund II 13.78 and 15.24; open-ended 14.00 and 14.40 |
| 73 | What's our unrealised gain? | Answered | `compare_portfolio_holdings` | 73.66 |
| 74 | And realised, to date? | Answered | `compare_portfolio_holdings` | 10.34 |
| 75 | How much of that is currency? | Answered | `compare_portfolio_holdings` | 0.59 of the unrealised gain, all Aster; none of the realised |
| 76 | Total invested in Fund One, including what's been sold? | Answered | `compare_portfolio_holdings` | 145.33 |
| 77 | What did we receive from sales this financial year? | Answered | `list_portfolio_investments` | Nothing: both sales were before April 2026 |
| 78 | And last financial year? | Answered | `compare_portfolio_holdings` (exits) | 32.69: Sahaay 10.64 and SwiftRoute 22.06 |

### 3.10 CFO: quarter end and audit

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 79 | What was the portfolio worth at the end of September? | Answered | `compare_portfolio_holdings` | 221.56 |
| 80 | Walk me from June to September for Fund One. | Answered | `compare_portfolio_holdings` | 174.65, bought 3.0, up 16.98, closing 194.63 |
| 81 | Same thing by company. | Answered | `compare_portfolio_holdings` | CareFirst's note and equity in one row; closing 194.63 |
| 82 | Which valuations are only at cost and not signed off? | Partly | `compare_portfolio_holdings` | Meridian is at cost. Who signed off a valuation is not recorded |
| 83 | Which holdings have no valuation for this quarter? | Answered | `compare_portfolio_holdings` | Urban Loom, Meridian and Aster |
| 84 | What exchange rate did we use for Aster? | Answered | `list_exchange_rates` | 1 US dollar = 88.04 rupees, recorded 1 Dec 2026 |
| 85 | What's the dollar value of the Aster stake? | Answered | `compare_portfolio_holdings` (marks) | 3.57 million dollars. `list_portfolio_investments` gives only the cost in dollars, 1.70 million |
| 86 | Has anyone entered a valuation dated in the future? | Answered | `list_valuations` | None |
| 87 | Who approved the last Kirana valuation? | Not recorded | – | A valuation has no approver |

### 3.11 CFO: income, fees and cash

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 88 | What dividends have we had this year? | Not recorded | `list_portfolio_cashflows` | No income is recorded for this firm. In firms that have some, the lookup gives it by company and date |
| 89 | What did we distribute out of the SwiftRoute sale? | Answered | `list_capital_distributions` | Distribution 2, "SwiftRoute sale": 21.31 crore on 1 Mar 2026 |
| 90 | How much of Fund One's called money is actually invested? | Partly | `list_funds` | 145.33 invested and 185.45 called both come back, from two lookups. The 78% is left to the model |
| 91 | What transaction costs did we capitalise? | Answered | `list_portfolio_investments` | None entered: the amount and the amount before expenses are the same |
| 92 | What are the management fees on Fund One? | Answered | `list_fee_rates` | 2% on Class A, none on Class B |

### 3.12 CFO: reconciling and asking again

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 93 | Why does your one point five seven not match the ratio on the fund page? | Answered | `compare_portfolio_holdings` | The stored 1.53x counts the converted 3.0 twice |
| 94 | The Kirana page says a different value to you. Which is right? | Partly | `compare_portfolio_holdings` | 94.72 across the two funds. Jarvis cannot see which figure on the page is meant |
| 95 | Is the SwiftRoute gain before or after costs? | Answered | `list_portfolio_investments` | No costs were entered, so it is the same either way |
| 96 | Sorry, I meant Fund Two. | Answered | `compare_portfolio_holdings` | 13.78 cost, 15.24 value, 1.11x |
| 97 | Put that in a table. | Answered | `show_table` | The last answer is drawn |
| 98 | Can you chart value by company? | Answered | `show_chart` | Bars, without a bar for the total |
| 99 | Give me the numbers for the auditors by quarter for last year. | Partly | `compare_portfolio_holdings` | As question 54: one lookup for each quarter end |
| 100 | What would tax be on the SwiftRoute gain? | Not recorded | – | No tax is worked out |

## 4. What the gaps had in common

```mermaid
flowchart LR
    Q[Question] --> L{One lookup<br/>with the arithmetic done?}
    L -->|Before| M[Model adds, ranks and divides<br/>rows itself]
    M --> X[Wrong totals, or no answer]
    L -->|Now| C[compare_portfolio_holdings]
    C --> T[Ranked rows, shares,<br/>and a total row]
```

### 4.1 Fixed today

| No. | Cause | Questions | What was done |
|---|---|---|---|
| 1 | **No lookup ranked, totalled or compared investments** | 36 to 46, 48 to 50, 71 to 74, 76 | A new lookup, `compare_portfolio_holdings`: by holding, company, fund or sector, with shares and one total for each currency |
| 2 | **No past date, and no movement between dates** | 14, 15, 52, 53, 79 to 81 | The same lookup takes a date, or two. Opening + bought − sold + change = closing |
| 3 | **Marks only for one company at a time** | 4, 11 to 13, 16, 20, 83, 85, 86 | Price, date, source, age and change for every holding |
| 4 | **Exits not summed up** | 21, 23, 74, 77, 78 | Proceeds, cost, gain and multiple, part sales included, over any dates |
| 5 | **Price and currency not split** | 51, 73, 75 | Worked out from the instrument's own currency |
| 6 | **No what-if** | 30, 56 to 58 | A change in value, or a target multiple |
| 7 | **Converted cost counted twice** | 7, 9, 93 | Counted once in the new lookup. The company lookup now also gives `money_paid` |
| 8 | **0% IRR said for a total loss** | 24, 45 | No IRR is given, and the note says why |
| 9 | **Purchases not told apart from sales or conversions** | 3, 22, 28, 29 | Each row says which it is; the newest come first |
| 10 | **"What changed" left out investments** | 66 | Investments and valuations are counted |
| 11 | **Value and trading not set side by side** | 18, 31 | `compare_value_with_trading` (built with the KPI work) gives price, revenue and EBITDA over the same year, and the revenue multiple |
| 12 | **Uploaded cap tables came back empty** | 17 | `get_cap_table` now reads what the cap table screen shows, with our own share worked out |
| 13 | **Income left out without saying so** | 88 | Income received is shown beside the gain, with a total that includes it |
| 14 | **Planned (proforma) deals only listed** | None of the 100 | A `proforma` view: cost, value and share now, and if the planned deals went ahead |
| 15 | **Saved scenarios had no lookup** | None of the 100 | `list_fund_scenarios`, read only: assumptions, the fund's returns before and after, and whether the result is out of date |

### 4.2 Still open

| No. | Cause | Questions | What would fix it | Size |
|---|---|---|---|---|
| 1 | **Compliance limits have no lookup** | 43 | A read-only lookup of each fund's latest compliance results. The limit, the figure and the breach are already recorded | Small to medium |
| 2 | **Value at several dates in one answer** | 54, 99 | Let the new lookup take several dates and put them in columns | Small |
| 3 | **The basis of a valuation is not recorded** | 19 | A reason or method kept with each valuation. Papers can now be searched while talking, which answered question 32, but none explains the nil value | Small to medium |
| 4 | **Small sums left to the model** | 22, 90 | Return the share sold, and invested as a share of called | Small |

Questions 60 (a judgement), 82 (sign-off is not recorded) and 94 (Jarvis cannot see the figure the user means) are not fixed by a lookup alone.

**Suggested order:** 1, then 2 and 4.

### 4.3 The four additions, checked on firms that have such records

Demo Capital 1 has no cap table, income, planned deals or scenarios, so these were checked on other firms in the development copy.

| Lookup | How it was checked | Result |
|---|---|---|
| Cap table | All 22 companies with one, against the last column of the cap table screen | Units and our share agree. The totals agree for all but company 260, whose two uploads for one month are both counted, and the answer says so |
| Income | Firms 17 and 892, against the raw payments | 8.82 crore rupees and 50,000 dollars: the same |
| Planned deals | Raw records, and test purchases and sales that were rolled back | Cost, value and share agree, oldest units sold first |
| Scenarios | All 18 older ones in firms 157 and 892, and a Scenario Studio one made for the check and rolled back | The figures are those stored. Older ones keep no "before" figures, and the answer says so |

## 5. What Jarvis still cannot answer

| Person | Cannot answer |
|---|---|
| Investment officer | Why a company was marked down, what an investment note says |
| Fund manager | Whether the fund is over its own limits, benchmarks, follow-on reserves, planned exits |
| CFO | Who approved a valuation, tax on a gain, a table of values by quarter in one step |

## 6. Faults found outside Jarvis, not changed

These are in the app's own screens and records. They need the owner's decision.

| No. | Fault | Example |
|---|---|---|
| 1 | The holding page shows the whole gain on a foreign investment as "currency effect" | Aster: page says price 0, currency 17.14. It should be 16.54 and 0.59. Seen on the page |
| 2 | The stored multiple counts converted cost twice | Fund I stored 1.53x, should be 1.57x |
| 3 | The company's "invested" counts converted cost twice | CareFirst 21.86, when 18.86 was paid |
| 4 | A holding valued on a past date loses converted cost before the conversion date | CareFirst's bridge note, 1 August. Read in the code |
| 5 | A stored IRR of 0 for a total loss or a converted-out holding | SkillSprout |
| 6 | **Income payments are hidden from staff who are not company admins**, even with access to the fund. `PortfolioCashflow` is missing from the list in `for_investor.rb` | An employee of firm 17 sees none on a fund where an admin sees 32 lakh. Jarvis now says that some is hidden |
| 7 | A holding's stored income counts payments dated in the future | Firm 892: payments dated 2027 and 2028 |

## 7. Security

| Point | How it is handled |
|---|---|
| Access | Purchases, sales, valuations and ratios are read through each model's own permission rules |
| Investors | The new lookup is not offered to them, and refuses if called directly. Checked with an investor login |
| Changing data | All of it only reads. No lookup wrote anything in any check |
| A fault found and closed | `get_cap_table` passed its grouping word to a method call on each investment line, so a wrong word such as `touch` changed records. It now accepts three words only. **Production has the old code until this is deployed** |
| What goes to Gemini | Figures, names and dates. The investment lookups send no document or note text. **`find_in_company_documents`, added in the KPI work, does:** up to six short passages from one company's papers |

## FAQ

**Is this the same as the spoken test?** No. This asks "does the tool exist and return the right thing?" The spoken test asks "does Jarvis use it properly?"

**Why does Jarvis say 1.57x when the fund page says 1.53x?** CareFirst's 3.0 crore note became shares. The stored ratio counts that 3.0 twice in the cost; Jarvis counts it once.

**What does Jarvis do with a holding that has no valuation?** It says the holding is not valued. It is never called a loss, and the total says how many were left out.

**Do these results hold for other firms?** The tool gaps do. "Not recorded" depends on the firm.
