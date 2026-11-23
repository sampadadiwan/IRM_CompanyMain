# Excluded Investors in a Capital Call — Staging Walkthrough

**For:** business, product and QA · **Environment:** staging (`https://dev.altconnects.com`) · **Company:** Demo Fund ·
**Prepared:** 24 Nov 2026

Capital calls can now leave chosen investors out, and nobody is ever called above what they still owe on their
commitment. This note explains the feature in business terms and links to ready-made calls on staging, one for each
scenario, so you can see every case without setting anything up.

Sign in to staging as a Demo Fund user who can see funds (for example the fund manager login `fm1@demofund.com`).

---

## 1. What the feature does

- **Excluded investors.** When creating a call, pick investors to leave out — for example an LP with excuse rights
  for a deal. They get no remittance, no notice and no reminder for that call.
- **"Other investors make up any shortfall".** One checkbox decides what happens to the money the call can't collect
  from someone:
  - **Ticked:** the other investors cover it, in proportion to their own share, so the call still collects its full
    amount.
  - **Not ticked:** everyone pays only their normal share, and the gap is reported as a **shortfall**.
  - It starts ticked for Investable Capital Percentage calls and unticked for Percentage of Commitment calls.
- **Cap at undrawn commitment.** No investor is ever called above their undrawn commitment (commitment minus what other
  calls have already called). If covering a gap would push someone over, they are **capped** and the excess passes to
  the investors who still have room — or becomes shortfall when the box is unticked. This applies to calls created
  from this release; older calls keep their amounts.
- **Exclusions are fixed** once the call is saved. The call page and the Edit form show them read-only.

---

## 2. The demo set-up

Every demo fund has the same four investors (folios `XD-A` to `XD-D`):

| Investor | Folio | Commitment | Close | Investable Capital % |
|---|---|---|---|---|
| Asha Investments (Excl Demo) | XD-A | ₹40 cr | First Close | 40% |
| Bharat Holdings (Excl Demo) | XD-B | ₹30 cr | First Close | 30% |
| Chitra Family Trust (Excl Demo) | XD-C | ₹20 cr | Second Close | 20% |
| Dev Ventures (Excl Demo) | XD-D | ₹10 cr | Second Close | 10% |

A call's amounts depend on what earlier calls in the same fund already drew, so each cap scenario has its own fund,
with an **"Earlier drawdown"** call that uses up part of some investors' commitments. None of the demo calls are
approved, so you can also try approval and sending notices on them.

---

## 3. The scenarios

Open a call and choose its **Allocation** tab (or the **See the Allocation tab** link above the tabs). Amounts are in
₹ crore.

### Excluding an investor — fund [Excl Demo · Exclusions](https://dev.altconnects.com/funds/373)

| # | What it shows | Call | Result |
|---|---|---|---|
| H1 | 10% of commitment, Chitra excluded, **box unticked** | [Call 1311](https://dev.altconnects.com/capital_calls/1311?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Dev 1.00. Chitra's ₹2.00 cr is a shortfall — the call collects ₹8.00 cr |
| H2 | 10% of commitment, Chitra excluded, **box ticked** | [Call 1312](https://dev.altconnects.com/capital_calls/1312?tab=allocation-tab#capital_call_tabs) | Asha 5.00, Bharat 3.75, Dev 1.25 — each pays 12.5% of their commitment; total stays ₹10.00 cr |
| H3 | Investable Capital ₹10 cr, Chitra excluded, **box ticked** | [Call 1313](https://dev.altconnects.com/capital_calls/1313?tab=allocation-tab#capital_call_tabs) | Asha 5.00, Bharat 3.75, Dev 1.25 — shares rescaled from 40/30/10 to 50/37.5/12.5 |
| H4 | Investable Capital ₹10 cr, Chitra excluded, **box unticked** | [Call 1314](https://dev.altconnects.com/capital_calls/1314?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Dev 1.00; ₹2.00 cr shortfall |
| E1 | First Close 10%, Second Close 5%, Dev excluded, box ticked | [Call 1315](https://dev.altconnects.com/capital_calls/1315?tab=allocation-tab#capital_call_tabs) | Asha 4.25, Bharat 3.1875, Chitra 1.0625 — everyone scaled by the same factor, so First Close still pays twice the rate of Second Close |
| E6 | Investable Capital ₹10 cr, **Second Close only**, Dev excluded, box ticked | [Call 1316](https://dev.altconnects.com/capital_calls/1316?tab=allocation-tab#capital_call_tabs) | Chitra 3.00 — the call only ever asked Second Close for ₹3.00 cr, and Chitra covers Dev's ₹1.00 cr |
| E4 | Ordinary 10% call, nobody excluded (for comparison) | [Call 1317](https://dev.altconnects.com/capital_calls/1317) | Asha 4, Bharat 3, Chitra 2, Dev 1 — exactly as before this feature; no Allocation tab and no breakdown |

### Capping at undrawn commitment — one fund per scenario

| # | What it shows | Fund | Call | Result |
|---|---|---|---|---|
| H5 | Chitra excluded; Dev has only ₹0.55 cr left; box ticked | [Fund 374](https://dev.altconnects.com/funds/374) | [Call 1319](https://dev.altconnects.com/capital_calls/1319?tab=allocation-tab#capital_call_tabs) | Asha 5.40, Bharat 4.05, Dev 0.55. Dev would have owed 1.25, so 0.70 is cut and passed to Asha and Bharat; total stays ₹10.00 cr |
| H6 | Same as H5, box unticked | [Fund 375](https://dev.altconnects.com/funds/375) | [Call 1321](https://dev.altconnects.com/capital_calls/1321?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Dev 0.55. Shortfall ₹2.45 cr: ₹2.00 excluded (Chitra) + ₹0.45 capped (Dev) |
| H7 | Investable Capital ₹10 cr, nobody excluded; Dev and Chitra nearly fully drawn; box ticked | [Fund 376](https://dev.altconnects.com/funds/376) | [Call 1323](https://dev.altconnects.com/capital_calls/1323?tab=allocation-tab#capital_call_tabs) | Asha 4.24, Bharat 3.18, Chitra 2.03, Dev 0.55. **Two rounds:** Dev's cut goes to Asha, Bharat and Chitra; that pushes Chitra over her limit, so her excess goes to Asha and Bharat |
| H8 | Same as H7, box unticked | [Fund 377](https://dev.altconnects.com/funds/377) | [Call 1325](https://dev.altconnects.com/capital_calls/1325?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Chitra 2.00, Dev 0.55; ₹0.45 cr shortfall (capped Dev) |
| E9 | Dev has drawn his full commitment; Investable Capital ₹9 cr; box ticked | [Fund 378](https://dev.altconnects.com/funds/378) | [Call 1327](https://dev.altconnects.com/capital_calls/1327?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Chitra 2.00, Dev 0.00 — Dev's ₹0.90 cr spread 40 : 30 : 20 |
| E10 | Chitra excluded; Asha, Bharat and Dev each have exactly their normal share left; box ticked | [Fund 379](https://dev.altconnects.com/funds/379) | [Call 1329](https://dev.altconnects.com/capital_calls/1329?tab=allocation-tab#capital_call_tabs) | Asha 4.00, Bharat 3.00, Dev 1.00. Nobody has room for Chitra's ₹2.00 cr, so it shows as "no investor has undrawn commitment left" |

---

## 4. The Allocation tab, explained

The **Allocation** tab appears on a call only when someone was excluded or capped (an ordinary call like E4 doesn't
have one). It shows the working that was saved when the remittances were generated — it never recalculates, so it
always matches what investors were actually asked for. Example to follow along:
[H5, call 1319](https://dev.altconnects.com/capital_calls/1319?tab=allocation-tab#capital_call_tabs).

### The cards at the top

| Card | What it means | In H5 |
|---|---|---|
| **To Be Called** | What the call asked for before anyone was excluded or capped | ₹10.00 cr |
| **Called** | What the remittances add up to, and how many there are | ₹10.00 cr, 3 remittances |
| **Excluded Investors** | How many were left out, their combined share and names | 1 — ₹2.00 cr share, Chitra |
| **Capped At Undrawn** | How many were cut to what they still owe, and by how much | 1 — ₹0.70 cr cut |
| **Not Called** | The part nobody could take (green when nothing was left uncalled) | ₹0.00 |

When something wasn't called (H1, H4, H6, H8, E10), a yellow line above the table says how much and why, for example
*"Total drops to ₹7,55,00,000.00. Shortfall ₹2,45,00,000.00: ₹2,00,00,000.00 excluded (Chitra Family Trust), ₹45,00,000.00
capped (Dev Ventures)"*.

### "How these amounts were worked out"

A short box in plain words, written for this call — only the steps that actually happened are listed:

- **Base** — what each investor would pay with nobody excluded or capped (here, 10% of commitment), and what that adds up to.
- **+ Excluded share** — who was excluded, and whether their share was spread over the others or not called.
- **− Cap cut** — who would have gone over their undrawn commitment, and how much was cut.
- **+ Capped share** — where that cut went (spread over investors with room, in one or more rounds), or that it was not called.
- **= Final** — the sum of the steps above, rounded to whole paise, and the total called.

### The table

One row per investor, the excluded ones included (marked **Excluded**). Columns appear only when they apply to the call:

| Column | Meaning |
|---|---|
| **Investor / Folio** | Who, and which folio |
| **Commitment** | The investor's commitment |
| **Undrawn** | What they still owe on their commitment before this call (shown for capped investors) |
| **Base** | What they'd pay with nobody excluded or capped |
| **+ Excluded share** | Their share of the excluded investors' amount (excluded investors show their own share as a minus) |
| **− Cap cut** | How much was cut because they'd have gone over their undrawn commitment |
| **+ Capped share** | Their share of other investors' cap cuts — one column per round when there were several (see H7) |
| **= Final** | What the remittance asks for (capital, before fees). Hover over ⓘ to see that investor's working in full |
| **Own %** | The final amount as a % of the investor's own commitment — e.g. 13.5% for Asha in H5, though the call is "10%" |

The totals row adds each column up; the excluded share and the cap cuts net to zero when the box is ticked, so Base
and Final match. Amounts are shown in crores; each remittance shows its exact figure. The table has a search box and
can be sorted by any column.

---

## 5. Elsewhere on the call

- **Above the tabs:** one line such as *"Excludes 1 investor: Chitra Family Trust (Excl Demo) – XD-C. Other investors make up
  the shortfall. See the Allocation tab"*.
- **On each remittance:** a **How this amount was worked out** card adds the lines up to the capital called. Examples:
  [Bharat in H5](https://dev.altconnects.com/capital_remittances/19517) (base + excluded share + capped share),
  [Dev in H5](https://dev.altconnects.com/capital_remittances/19518) (capped),
  [Asha in H7](https://dev.altconnects.com/capital_remittances/19527) (two rounds),
  [Dev in E9](https://dev.altconnects.com/capital_remittances/19541) (fully drawn, capped to zero).
  Investors looking at their own remittance see "other investors" instead of names.
- **Edit form:** step 1 says the call has excluded investors; step 3 shows them and the shortfall setting read-only.
- **Journey:** "Create remittances" doesn't wait for excluded investors.

---

## 6. Try it yourself

1. Open any demo fund (e.g. [Excl Demo · Exclusions](https://dev.altconnects.com/funds/373)) → **Calls** tab → **New Call**.
2. In step 3, choose a call basis and percentages, then pick investors in **Excluded investors**.
3. Watch the **Allocation preview** update, and tick or untick **Other investors make up any shortfall** to see the
   total change.
4. Save, then open the call's **Allocation** tab.

---

## 7. Good to know

- **Existing calls are unchanged.** Calls created before this release keep their amounts, even when recomputed.
- **Fees are not shared out.** Excluded investors pay no fees in that call; everyone else's fees are worked out as usual.
- **Recallable distributions** are not added back to "undrawn commitment" — CapHive doesn't store them as a figure.
- **An investor added to the fund later** gets their share in the call; the others change only when you click
  **Recompute Call**.
- More detail: the Capital Calls user guide (section "Excluding Investors From a Call") and
  [the design notes](capital_call_excluded_investors.md).
