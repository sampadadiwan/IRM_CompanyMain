# Funds and KYC: what we found, what we plan to do, and what changes

**Status:** proposal, 2026-12-29. No app code or data has been changed. Each step needs its own approval.

| Read this for | Document |
|---|---|
| The plan (this page) | What to fix, in what order, and the result |
| The evidence | [Funds and KYC checks](funds_and_kyc_checks.md): every check, query, file and line. IDs such as C1 and D1 come from there. |
| Background | [TLA+ and policy testing](../../security/tla_and_policy_verification.md) |

## 1. Short answer

- **One real data problem:** four funds still count units from calls and distributions that were deleted.
- **Six code gaps worth acting on.** They were found by reading the code; none has been reproduced yet.
- **First fix:** record a notice as "sent" only when there was somebody to send it to.
- **Decided for that fix:** the journey step stays open until everyone has been sent their notice (§4.3).

## 2. Key concepts

| Term | Meaning here |
|---|---|
| **Contact** | A person at the investor who is approved, and subscribed to that kind of email |
| **Sent flag** | The yes/no on a remittance or payment that says its notice went out |
| **Journey** | The step bar on a call or distribution that shows what is still to be done |
| **Leftover units** | Live units whose call or distribution payment was deleted |
| **Dry run** | A run that lists what would change and changes nothing |
| **Two-at-once test** | Two database connections do the same action together, to see if it happens twice |

## 3. What we found

Checked on a local copy of production (data to 15 Dec 2026), and in the code. Loans, evergreen dealing, the ledger,
payout files, CKYC, compliance and derivatives have no rows in that copy, so for those we have only the code.

| Finding | How sure |
|---|---|
| **Leftover units** (D1, D2): Funds 22, 27 and 117, about ₹153 cr. Fund 177 has 7 leftover redemptions. | Confirmed in the data. The app now refuses the deletes that caused it. |
| **Fund 370** (D4): one folio has about 10 times too many units | Confirmed in the data; cause unknown |
| **Six code gaps** (C1–C6): notices, KYC Verify, Allocate Units, sale matching, stock splits, units import | Read in the code, not reproduced |
| **Nine smaller gaps** (C7–C15) | Read in the code, not reproduced |
| **Fund 157 over-issued** | False alarm: no folio holds more than its money |
| **Data leak between firms** | None found. Side letters, reports and dashboards were not re-read in depth. |

## 4. What we plan to do

```mermaid
flowchart LR
  S1["1. Honest 'sent'"] --> S2["2. Remove<br/>leftover units"] --> S3["3. KYC Verify<br/>checks the bank details"] --> S4["4. Two-at-once<br/>tests"] --> S5["5. Stock split mark,<br/>import warning"]
  F["The funds confirm<br/>the leftover rows"] -.-> S2
  D["Decided: step stays open"] -.-> S1
```

The steps don't depend on each other. If the funds take time to confirm step 2, step 3 can go first.

### 4.1 The steps

| Step | Work | Outcome | Needs |
|---|---|---|---|
| **1** | C1: set "sent" only if there was at least one contact | The fund can see who was not told, and a later send can still reach them | Approval |
| **2** | D1, D2: a rake task removes the leftover units, dry run first | Unit totals in the four funds stop counting deleted calls and distributions | The funds' confirmation, then approval |
| **3** | C2: Verify is refused if the bank details changed after the page was opened | Nobody confirms an account they never saw | Approval |
| **4** | C3, C4: run Allocate Units and sale matching twice at once on a scratch MySQL database; fix what fails | We know whether these two gaps are real | Approval |
| **5** | C5: a stock split remembers it was applied. C6: the units import warns when units exceed the money collected | A retry can't split twice, and wrong files are noticed | Approval |

### 4.2 Step 1: the "sent" fix

**Example.** Meera's firm has no contact subscribed to call notices. The fund presses **Send Notification**.

| Moment | Today | After the fix |
|---|---|---|
| Send is pressed | Nobody is emailed; the notice is marked **sent** | Nobody is emailed; the notice stays **not sent** |
| A contact is added next week | No change | No change |
| Send is pressed again | Meera is **skipped**, because it says sent | Meera's contact is **emailed** |

**Where**

| Message | File | What changes |
|---|---|---|
| Capital call notice | `capital_remittance.rb` `send_notification` | Mark sent only if there were contacts |
| Payment received | `capital_remittance_payment.rb` `notify_capital_remittance_payment` | Same. This email has no Send button; it goes out when a remittance is verified. |
| Distribution notice | `capital_distribution_payment.rb` `send_notification` | Same, and the result message says nobody was emailed |
| KYC form link and reminder | `investor_kyc.rb` `send_kyc_form` | "Link sent" and "reminder sent" only if there were contacts |
| Derivative expiry reminder | `derivative_expiry_job.rb` | Mark reminded only if somebody was; the next run tries again |

**What stays the same**

- The emails, their wording and the mailers.
- Who counts as a contact.
- A notice already marked sent stays sent, even if a resend finds nobody.

### 4.3 Decided: the journey step stays open (option A, 2026-12-29)

The journey steps **Send notices** (calls) and **Email investors** (distributions) turn green only when *every* flag
says sent. Today an investor with no contact is wrongly marked sent, so the step passes. After the fix it would not.

| Option | What the fund sees | Trade-off |
|---|---|---|
| **A. Leave the step open** (**chosen**) | "1 notice not yet sent" until a contact is added and the notice is sent | Honest, but the step stays open if the fund tells that investor another way |
| **B. Don't count investors with no contact** | The step turns green, with a line such as "1 investor has no contact" | Nothing is held up, but the gap is easier to miss |

**Why A:** the notice is the formal demand for the money, so a green step should mean everyone was told.

### 4.4 Step 2: removing the leftover units

1. The dry run lists each row: fund, folio, units, value, and the deleted call or payment.
2. Each fund confirms its own list.
3. The real run removes only the confirmed rows, as soft deletes, so they can be restored.
4. Unit totals are worked out again, and compared before and after.

**Expected in Fund 177:** six of its seven negative folios are among these rows, so count them again afterwards. Folio 7660 needs a
separate look: it has a redemption but no units issued.

### 4.5 Steps 3 to 5: points to settle in their own plans

| Step | Point to settle |
|---|---|
| **3** | Bulk Verify shows no bank details at all. It could skip any KYC with a bank change waiting, and say why. |
| **3** | Verify must not gain new completeness checks. That was already decided. |
| **4** | Cucumber runs on SQLite, which has no row locks, so it can't show these two problems. |
| **5** | Splits already applied must be marked as applied when the mark is added, or a re-run could apply them again. |
| **5** | Warn, don't block: Fund 108 appears to issue units on the full commitment on purpose. |

## 5. What this will not fix

| Not covered | Why |
|---|---|
| Notices already wrongly marked sent | Step 1 changes new sends only. 11 likely cases on 6 calls (D9) can be checked with the funds. |
| Fund 370's units | Only the fund knows the right number |
| The nine smaller gaps | They stay listed in the [checks document](funds_and_kyc_checks.md#smaller-gaps) for later |
| TLA+ | Not needed for these fixes. Worth another look before building a new flow with many steps and people. |

## 6. How we will know it worked

| Step | Proof |
|---|---|
| **1** | On screen: send to an investor with no contact → still "not sent". Add a contact and send again → emailed once, now "sent". |
| **2** | The D1 and D2 queries return no rows, and only the listed folios' totals change |
| **3** | Two browsers: one opens the KYC, the other changes the bank details, the first presses Verify → refused, with the reason |
| **4** | Each test fails without its fix and passes with it |
| **5** | Running the same split twice changes the quantity once. Importing units above the money shows a warning. |

## 7. FAQ

**Has any investor missed a notice because of this?**
Probably. 11 remittances are marked sent for investors who never had a contact. The fund may have told them another way.

**Will step 1 send a burst of old emails?**
No. It doesn't change old flags, and nothing is sent unless somebody presses Send or an existing send runs.

**Can units be left behind again?**
Not by deleting through the app. It now refuses to delete a call, remittance, distribution or payment that has units.

**Why test Allocate Units before fixing it?**
We have no sign that it ever issued units twice. The test tells us whether a fix is needed.
