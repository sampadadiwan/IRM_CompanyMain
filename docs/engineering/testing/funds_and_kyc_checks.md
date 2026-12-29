# Funds and KYC: what to check, area by area, and how

Written 2026-12-29. Data results come from the local copy of production (data to 15 Dec 2026). Code results come from
reading the working tree on the same day. Nothing in the app or the data was changed.

**What we plan to do about it:** [the fix plan](funds_and_kyc_fix_plan.md).

Companion note: [TLA+ and policy testing](../../security/tla_and_policy_verification.md).

## 1. Short answer

| Question | Answer |
|---|---|
| Is anything wrong in the data today? | **Yes.** Old units were left behind by deleted calls and distributions in four funds, and a few folios hold more units than their money explains (§4). |
| Is anything wrong in the code? | **Six gaps worth fixing or testing** (§5). None has been reproduced yet; they come from reading the code. |
| Is Fund 157 over-issued? | **No.** It looked so per call. Per folio, none of its 130 folios holds units worth more than the money collected. |
| Did we find a leak between firms? | **No.** The four data checks on firm links came back clean or harmless (§6.10). |
| Do we need TLA+ for this? | **No.** Data queries, two-at-once tests and Cucumber cover all of it. |

**Do first:** C1 (notices marked "sent" when nobody was emailed), then the leftover units D1.

## 2. Key concepts

| Term | Meaning here |
|---|---|
| **Rule** | A sentence that must always be true, e.g. "a deleted call has no live units". |
| **Data check** | A read-only query that counts rows breaking a rule. Zero is good, *if* the feature is used. |
| **Code check** | Reading the code to ask: can this rule be broken by a retry, two people at once, or an old screen? |
| **Two-at-once test** | Two database connections do the same action together. It needs MySQL: Cucumber runs on SQLite, which has no row locks. |
| **Folio** | One investor's commitment in one fund. |
| **Lock** | Makes the second person wait. It does not tell them that their screen is now out of date. |
| **Leftover row** | A live row whose parent was deleted. |

## 3. Which kind of check fits which area

Many features have no users yet. **For those, a clean data check proves nothing**, so the code is what we check.

```mermaid
flowchart TD
  A[Pick an area] --> B{Does it have real rows?}
  B -- Yes --> C[Run the data checks]
  B -- No --> D[Read the code]
  C --> D
  D --> E{Could two actions collide?}
  E -- Yes --> F[Two-at-once test on MySQL]
  E -- No --> G[Cucumber scenario]
  F --> H[Record the result here]
  G --> H
```

| Rows in the copy | Areas | What we rely on |
|---|---|---|
| **Many** | Remittances 93,778 · call payments 65,985 · sale matches 65,103 · distribution payments 61,498 · KYCs 8,363 · calls 2,037 · distributions 1,573 | Data **and** code |
| **A few** | Approval makers 40 · expressions of interest 24 · unit transfers 14 · portfolio scenarios 13 · stock adjustments 5 · bank changes 3 · side letters 1 | Mostly code |
| **None** | Evergreen dealing · loans · fund ledger journals · financial statements · payout files · CKYC submissions · compliance register · derivatives · corporate actions · formula operations | Code only |
| **No table in the copy** | SPV conversions | Code only |

Maker–checker is switched on for no firm in the copy, so it is code-only too.

## 4. What the data shows

### 4.1 Needs action

| ID | Finding | Size | Cause | What to do |
|---|---|---|---|---|
| **D1** | Live units on **deleted capital calls** | Fund 22: 142 rows, ₹130.06 cr · Fund 27: 51 rows, ₹22.81 cr · Fund 117: 1 row, ₹0.04 cr | Deleted Oct 2023 – 5 Jan 2024. The rule that removes a remittance's units was added on 9 Jan 2024 (`0d0c1352bc`). | Confirm with each fund, then remove the rows. Folio unit totals include them today. |
| **D2** | Live redemptions on **deleted distribution payments** | Fund 177: 7 rows on 7 folios | Deleted 26 Apr 2024; the matching rule was added that same day (`a21fdfba19`). | Same clean-up. |
| **D3** | **Negative unit balance** | Fund 177: 7 folios | Six of the seven also carry a D2 row. Folio 7660 has a redemption but no units issued. | Fix D2, count again, then look at 7660. |
| **D4** | A folio whose units are far above its money | Fund 370, commitment 15721: units ₹28.77 cr, collected ₹2.93 cr, committed ₹4.33 cr | Not known. The folio is in USD, and every imported row is about 10 times too high. | Ask the fund for the right units. |
| **D5** | The same payment recorded more than once | Fund 248, remittance 48336: 3 equal payments in 2 minutes, no reference number | Probably repeated entry | Ask the fund. Collected is only 2% over the call, so they may be genuine. |

**Can D1 happen again?** No. Deleting a call, remittance, distribution or payment is now refused while it has units
(`app/packs/funds/funds/models/concerns/blocks_destroy_with_fund_units.rb`, tested by
`features/funds/fund_units_delete_guard.feature`). Only the old rows remain.

### 4.2 Worth a question to the fund

| ID | Finding | Size |
|---|---|---|
| **D6** | Unit value above money collected, after leaving out D1 | 166 folios in 16 funds. 119 are in Fund 108, where units equal the full **commitment**, so probably deliberate. Fund 255 (16 folios) looks the same. Next: Fund 346 (14), Fund 136 (3). |
| **D7** | Collected more than called (over 1%) | 2,877 remittances, 132 funds, ₹23.97 cr. Only 9 are over by more than half. Only 3 are from 2026. |
| **D8** | Commitments pointing at a **deleted KYC** | 37 commitments, 5 firms; latest 14 Dec 2026 |
| **D9** | Marked "notice sent", but the investor never had a contact | 11 remittances on 6 calls (see C1) |
| **D10** | Sale with no purchase matched | 2 of 1,273. One is a pro-forma row; the other is investment 183 in Fund 66. |

### 4.3 Looked wrong, but is explained

| What it looked like | Why it is fine |
|---|---|
| Fund 157: 199 remittances over-issued | Units were allotted by deal date, not by call. Per folio, 0 of 130 are over the money collected. One is ₹44,520 over once fees are taken off. |
| 5,490 verified KYCs not marked `verified` in `submission_status` | The column came later and old KYCs were not backfilled. Decided: leave as is, and read the `verified` flag first. |
| 27,572 verified remittances on unapproved calls; 20,920 completed payments on unapproved distributions | Mostly imported or older history. The rule for new ones is a question in §9. |
| 19 folios with two remittances for one call; 10 with two payments for one distribution | All are on folios that received a unit transfer. |
| 11,689 distribution payments "sent" to investors with no contact | A migration marked all old completed payments as sent. |

## 5. What the code shows

All six are **read from code, not reproduced**. Fix order is top to bottom.

| ID | Gap | What could happen | Where | How to prove it |
|---|---|---|---|---|
| **C1** | "Sent" is recorded even when there is nobody to send to | The fund sees "sent"; the investor was never told, and later runs skip them | Five places, listed below | Cucumber: investor with no contact → press send → must **not** say sent |
| **C2** | KYC **Verify** accepts whatever bank details are latest | Priya reads account A. The investor changes it to B. Priya presses Verify, and B is confirmed unseen. | `investor_kycs_controller.rb` `toggle_verified`; bulk Verify in `investor_kycs_bulk_action_job.rb` | Cucumber with two sessions; no MySQL needed |
| **C3** | **Allocate Units** reads what is pending, then issues, with no lock or unique rule | Two runs together issue the units twice | `default_unit_allocation_engine.rb:46` `allocate_remittance` | Two-at-once test |
| **C4** | Sale matching checks "already matched?" before it takes its locks | Two runs match one sale twice, if enough stock is left | `attribution_service.rb:26` and `:65` | Two-at-once test |
| **C5** | A **stock split** has no "already applied" mark | If the job fails after saving (e.g. while queueing the search update), its retry splits again | `stock_adjustment_job.rb` | Run the job twice for one adjustment; the quantity must change once |
| **C6** | The units **import** never compares units with money | A wrong file goes in silently, as in D4 | `import_fund_unit.rb:41` | Cucumber: import units above the money → expect a warning |

**C1, the five places**

| Message | File and line |
|---|---|
| Capital call notice | `capital_remittance.rb:292–299` |
| Payment received | `capital_remittance_payment.rb:66–72` |
| Distribution notice | `capital_distribution_payment.rb:207–219` |
| KYC form link and reminder | `investor_kyc.rb:351–372` (bulk send does check first) |
| Derivative expiry reminder | `derivative_expiry_job.rb:13–14` |

**Did C3 or C4 ever happen?** There is no sign of it. One app-made pair of equal unit rows exists (Fund 260, 186 seconds
apart) and it is not over-issued. No sale is matched to more than it sold, and no purchase is sold beyond what was bought.

### Smaller gaps

| ID | Gap | Where |
|---|---|---|
| **C7** | A journal approval locks the journal; closing the period locks the statement. The two don't wait for each other, so a journal could be approved into a period as it is being locked. | `fund_ledger_journal_action.rb`, `financial_statement_lock.rb:13` |
| **C8** | SPV undo looks for money a second time inside the same transaction. MySQL shows it the same snapshot, so a payment saved in between stays unseen. | `spv_conversion_undo.rb:36` (on the `spv_phase0` branch, not on main yet) |
| **C9** | Payout file: approval is checked before the lock and not again after it. | `payout_batch_create.rb:34` |
| **C10** | Two overlapping bulk "Verify" runs on remittances: the action is a toggle, so the second can undo the first. | `capital_remittance_verify.rb:34` |
| **C11** | The PAN check saves its answer without checking that the KYC is unchanged. The bank check does this properly. | `verify_pan_job.rb:24` |
| **C12** | Two derivative contracts on the same share lock separately, so both could pass "does the fund hold enough?". | `derivative_exerciser.rb:23` |
| **C13** | An explanation can be sent for a breach that closed a moment ago. | `compliance_request_submit.rb:28` |
| **C14** | Approving two expressions of interest for one new investor at once could create the investor twice. | `eoi_approve.rb:19` |
| **C15** | Two AML runs at once can create two reports for one person. | `generate_aml_report_job.rb:26`, `:54` |

## 6. Area by area

**How** column: **Data** = query in §8 · **Two-at-once** = §7.2 · **Cucumber** = §7.3 · **Code** = read it.

### 6.1 KYC

| Rule | How | Today |
|---|---|---|
| Verify confirms only the bank details the verifier saw | Cucumber, two sessions | **Gap C2** |
| A bank or PAN answer applies only to the details it checked | Code; Cucumber that edits mid-check | Bank: protected. PAN: C11 |
| The person who changed the bank details can't verify them, unless they are the only approver | Cucumber `features/security/bank_detail_change_second_person.feature` | Covered |
| No verified KYC has an unconfirmed bank change | Data | 0. Only 3 changes exist, so this is weak proof. |
| "Link sent" means somebody was emailed | Data + Cucumber | 1 of 61 has no approved contact now; **C1** |
| "Bank verified" has an account number | Data | 47 do not: review |
| A verified KYC is in date | Data | 5 have expired: review |
| A CKYC registration is sent once | Code | Protected: row lock on submit, and "already in process" counts as sent |

### 6.2 Commitments and unit transfers

| Rule | How | Today |
|---|---|---|
| The commitment's KYC belongs to the same investor | Data | 1 exception, from 2022 |
| The commitment's KYC still exists | Data | **D8**: 37 |
| Stored unit total = sum of the unit rows | Data | 1 commitment differs |
| The receiving folio also stays right when two transfers land together | Two-at-once | Only the sending folio is locked: test it |

### 6.3 Capital calls and remittances

| Rule | How | Today |
|---|---|---|
| Collected = sum of payments | Data | 0 differences |
| One remittance per folio per call | Data | 19, all from transfers |
| A payment reference is used once per fund | Data; no unique rule in the database | 3 repeats |
| A notice goes only for an approved call, once, to a real person | Cucumber + Two-at-once | **C1**. Two runs at once can also send twice. |
| Bulk verify never un-verifies | Two-at-once | C10 |

### 6.4 Fund units

| Rule | How | Today |
|---|---|---|
| Units belong to a live call or distribution | Data | **D1, D2** |
| No folio is below zero | Data | **D3** |
| Unit value is no more than money collected, **per folio** | Data | **D4, D6** |
| Units are issued once | Two-at-once | **C3** |

### 6.5 Distributions and payout files

| Rule | How | Today |
|---|---|---|
| One redemption per payment | Data | 0 broken |
| One payment per folio per distribution | Data | 10, all from transfers |
| A payment is never in two open payout files | Two-at-once | Protected: the distribution is locked |
| Only an approved distribution can be paid by file | Two-at-once: withdraw approval during a download | C9 |

### 6.6 Portfolio, scenarios and market data

| Rule | How | Today |
|---|---|---|
| A sale is matched to exactly what was sold | Data + Two-at-once | Data clean; **C4** |
| A purchase is never sold beyond what was bought | Data | 0 broken |
| A split is applied once | Run the job twice | **C5** |
| A suggested corporate action is confirmed once | Code | Protected: locked, and refused once resolved |

### 6.7 Evergreen dealing (no users yet)

| Rule | How | Today |
|---|---|---|
| Confirm and undo of a dealing date can't overlap | Two-at-once | Protected by locks in the code |
| Units are issued or cancelled once per order | Code | Protected: the fill is locked and remembers its unit row |
| Money out, units cancelled and NAV agree after settlement | Data, once there are users | 34 feature files today |

### 6.8 Debt and derivatives (no users yet)

| Rule | How | Today |
|---|---|---|
| A receipt is recorded once | Two-at-once | Protected: a unique token and locks |
| Closing a loan period and changing a loan can't overlap | Two-at-once | Protected: fixed lock order |
| A derivative event is recorded once | Code | Protected, when the screen sends its key |
| Can't deliver more shares than the fund holds | Two-at-once, two contracts | C12 |

### 6.9 Ledger, statements, compliance, SPV and maker–checker (no real use yet)

| Rule | How | Today |
|---|---|---|
| Nothing is approved into a locked period | Two-at-once | C7 |
| One allocation run per fund | `features/funds/ledger/one_allocation_run_per_fund.feature` | Protected by a named MySQL lock |
| One open item per breach | Code | Protected by a unique rule |
| A compliance request is decided once, by someone else | Code | Protected, with an exception for a sole approver |
| An SPV with money can't be undone | Two-at-once | C8 |
| Whoever changed the figures can't approve them | `features/funds/maker_checker/` | Covered. Check it on data once a firm switches it on. |

### 6.10 Who can see what

| Rule | How | Today |
|---|---|---|
| Remittances sit in their fund's firm | Data | 0 broken |
| Commitments use that firm's own investors | Data | 0 broken |
| Access grants name that firm's own investors | Data | 0 broken |
| An investor's contact belongs to the investor's firm | Data | 6 old links point to people who have since moved firm. The policies compare firms, so these should give no access; add a test for it. |
| List and page give the same answer | Small-world policy check (companion note, part on policy testing) | No reachable difference found |

### 6.11 Expressions of interest, onboarding, side letters, reports and dashboards

| Rule | How | Today |
|---|---|---|
| Approving an interest creates one investor | Two-at-once | C14 |
| Onboarding makes the investor, user, KYC and commitment together or not at all | Code | Protected: one transaction |
| Side letters, reports and dashboards show only the user's own firm | `features/security/` | Not re-read in depth for this note |

## 7. How to run each kind

### 7.1 Data check

1. Start the local copy: `docker start mysql-restored`. It listens on port 33066.
2. Open a **read-only** session first: `SET SESSION transaction_read_only = 1, max_execution_time = 120000;`
3. Run the query from §8.
4. Trace every non-zero count to a cause before calling it a bug. §4.3 shows why.
5. Stop the copy: `docker stop mysql-restored`.

### 7.2 Two-at-once test

Use a scratch MySQL database, never the production copy or the development database.

```mermaid
sequenceDiagram
  participant A as Run A
  participant DB as MySQL
  participant B as Run B
  A->>DB: What is pending? 100 units
  B->>DB: What is pending? 100 units
  A->>DB: Issue 100
  B->>DB: Issue 100
  Note over DB: 200 issued, 100 paid for
```

1. Make one remittance with 100 units pending.
2. Start two threads, each with its own connection.
3. Hold both just after they read "pending", then release them together.
4. Count the units: 100 is a pass, 200 is a fail.
5. Prove the test works: with the fix taken out, it must fail.

### 7.3 Cucumber scenario

Use this when order matters but timing doesn't: old screens (C2), nobody to email (C1), wrong files (C6).
Drive the real screen, with two browser sessions for C2. See the [Cucumber guide](cucumber_guide.md).

### 7.4 Worked example: why Fund 157 was a false alarm

One folio, price ₹100 per unit:

| Call | Money collected | Unit value | Per call |
|---|---|---|---|
| 1061 | ₹5,00,000 | ₹4,02,300 | under |
| 1276 | ₹5,30,000 | ₹3,85,900 | under |
| 1301 | ₹3,30,000 | ₹3,50,000 | **over** |
| 1382 | ₹5,50,000 | ₹4,92,500 | under |
| 1792 | ₹3,68,500 | ₹3,82,000 | **over** |
| **These five** | **₹22,78,500** | **₹20,12,700** | **under: fine** |

The fund uses money left from earlier calls for later deals. So check units **per folio**, not per call.

## 8. The queries

**Units left on deleted calls (D1).** For D2, use `capital_distribution_payments` and `'CapitalDistributionPayment'`.

```sql
SELECT u.fund_id, COUNT(*) unit_rows, ROUND(SUM(u.quantity * u.price_cents) / 100) value
FROM fund_units u JOIN capital_remittances r ON r.id = u.owner_id
WHERE u.owner_type = 'CapitalRemittance' AND u.deleted_at IS NULL AND r.deleted_at IS NOT NULL
GROUP BY u.fund_id;
```

**Folios below zero (D3)**

```sql
SELECT fund_id, capital_commitment_id, SUM(quantity) balance
FROM fund_units WHERE deleted_at IS NULL
GROUP BY 1, 2 HAVING balance < -0.01;
```

**Unit value above money, per folio (D4, D6).** Leaves out D1 rows and folios with unit transfers.

```sql
SELECT u.fund_id, u.cid, ROUND(u.v / 100) unit_value, ROUND(m.coll / 100) collected
FROM (SELECT fu.fund_id, fu.capital_commitment_id cid, SUM(fu.transfer IS NOT NULL) moved,
             SUM(fu.quantity * (fu.price_cents + fu.premium_cents)) v
      FROM fund_units fu
      LEFT JOIN capital_remittances r ON r.id = fu.owner_id AND fu.owner_type = 'CapitalRemittance'
      WHERE fu.deleted_at IS NULL AND fu.quantity > 0 AND r.deleted_at IS NULL GROUP BY 1, 2) u
JOIN (SELECT capital_commitment_id cid, SUM(collected_amount_cents) coll
      FROM capital_remittances WHERE deleted_at IS NULL GROUP BY 1) m ON m.cid = u.cid
WHERE u.moved = 0 AND u.v > m.coll * 1.01 + 10000;
```

**Marked sent, but the investor never had a contact (D9)**

```sql
SELECT r.capital_call_id, COUNT(*) FROM capital_remittances r
WHERE r.deleted_at IS NULL AND r.notification_sent = 1
  AND NOT EXISTS (SELECT 1 FROM investor_accesses a WHERE a.investor_id = r.investor_id)
GROUP BY 1;
```

**Collected differs from payments (expect 0)**

```sql
SELECT r.id FROM capital_remittances r
LEFT JOIN (SELECT capital_remittance_id i, SUM(amount_cents) s FROM capital_remittance_payments
           WHERE deleted_at IS NULL GROUP BY 1) p ON p.i = r.id
WHERE r.deleted_at IS NULL AND ABS(r.collected_amount_cents - COALESCE(p.s, 0)) > 100;
```

**Sale matched to more than was sold (expect 0).** Use `bought_pi_id` for purchases.

```sql
SELECT a.sold_pi_id FROM portfolio_attributions a JOIN portfolio_investments p ON p.id = a.sold_pi_id
WHERE a.deleted_at IS NULL AND p.deleted_at IS NULL
GROUP BY a.sold_pi_id, p.quantity HAVING ABS(SUM(a.quantity)) > ABS(p.quantity) + 0.01;
```

**Commitment on a deleted KYC (D8), and links across firms (expect 0)**

```sql
SELECT c.entity_id, COUNT(*) FROM capital_commitments c JOIN investor_kycs k ON k.id = c.investor_kyc_id
WHERE c.deleted_at IS NULL AND k.deleted_at IS NOT NULL GROUP BY 1;

SELECT COUNT(*) FROM capital_commitments c JOIN investors i ON i.id = c.investor_id
WHERE c.deleted_at IS NULL AND i.entity_id <> c.entity_id;
```

## 9. Plan and open questions

| Step | Work | Needs |
|---|---|---|
| 1 | Fix C1 in its five places, with one scenario each | Approval |
| 2 | Clean up D1 and D2 with a dry-run rake task | The funds' confirmation |
| 3 | Fix C2: Verify sends the bank change it showed, and is refused if that has changed | Approval |
| 4 | Build one two-at-once test on MySQL and use it for C3, C4 and C7–C10 | A scratch MySQL database |
| 5 | Add the C5 "applied" mark and the C6 import warning | Approval |
| 6 | Run the §8 queries nightly and report new rows only | A decision |

**Open questions**

- May a distribution payment be marked complete while its distribution is unapproved? It still happens: 17 distributions
  created in 2026 without an import have such payments.
- Should units above the money collected be **blocked** at import, or only **warned** about? Fund 108 suggests warning.

## 10. FAQ

**Why isn't "zero rows broken" enough?**
Because the feature may have no rows at all. Loans show zero problems and also zero loans.

**Why not run everything in Cucumber?**
It runs on SQLite, which doesn't lock rows the way MySQL does. A two-at-once bug would pass there.

**Does adding a lock fix C2?**
No. A lock makes the second person wait, then lets them confirm details they never saw. The screen must say which details it showed.

**When would TLA+ help?**
Before building a new flow with many steps and people, such as a new approval chain. For code that exists, these checks are cheaper.

**How sure are we about C1–C15?**
The code reads that way. Until a test reproduces one, treat it as likely, not proven.
