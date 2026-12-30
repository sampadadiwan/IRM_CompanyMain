# US investor eligibility and tax forms

How a firm with the SPV feature, on any site, checks that each investor may join a US SPV, collects W-9 and W-8 forms, and sees how close the SPV is to its investor limits.

> **Not published yet.** This guide is kept with the change so that firms outside the US do not see it.

> **Where to find it:** a KYC's page, card **Eligibility and tax**; and a US SPV's page, tab **Members eligibility**.

## The steps

```mermaid
flowchart LR
    A[Investor sends declaration] --> B[Fund accepts or rejects]
    B --> C[Member is Eligible]
    C --> D[Documents can be sent to sign]
```

| Step | Who | Where |
|---|---|---|
| Send a declaration | Investor, or the fund for them | KYC page, **Complete declaration** |
| Accept or reject it | A KYC approver of the fund | KYC page, **Accept** / **Reject** |
| Add a W-9 or W-8 | Investor or fund | KYC page, **Add tax form** |
| See who is ready | Fund staff | SPV page, **Members eligibility** |

## Your own declaration

> **Where to find it:** SPV templates, **Declaration** on a template's row; or an SPV's page: open the fund details panel, then **SPV details**, **Edit declaration**. Company admins only.

```mermaid
flowchart LR
    A[Template settings] -->|copied| B[New SPV]
    B --> C[Edit for this SPV]
    C --> D[Investor reads and answers]
```

| Setting | What it does | If you change nothing |
|---|---|---|
| Statement | Text the investor agrees to, above the questions | No statement |
| Questions and choices | Your words. The meaning beside each choice decides | CapHive's words: have your lawyer review them |
| Statements to tick | Asked once for each SPV. Required ones hold signing and calls | None |
| Months it lasts | 1 to 60, from the day it is accepted | 12 |
| Take one already on file | Counts here if the wording is identical | On |

## What each status means

| Status | Meaning | What to do |
|---|---|---|
| Eligible | Documents can be sent to sign | Nothing |
| Needs review | A declaration or AML result is waiting for the fund | Open the KYC and decide |
| Blocked | No valid declaration, it does not qualify, or a required statement is not ticked | The tab says which |

## FAQ

**Why can't I send this document for e-signature?**
Its investor is not Eligible for the SPV. The page names the reason. Open the KYC from there to fix it.

**How long does an accepted declaration last?**
12 months unless the SPV says otherwise, through the last day shown. It also counts in every other US SPV with identical wording that takes a declaration already on file.

**What happens if I change the wording of an SPV that has members?**
They are Blocked until they answer the new words and you accept. The popup says how many. Their old answers stay, with the old words. Putting the old words back makes the old answers count again.

**Why must every choice have a meaning?**
CapHive decides from the meaning, not your words. "None of these" always blocks and cannot be hidden.

**Can I tick a statement for an investor?**
No. Only the investor can, from their own login. Make it optional if you do not need it before signing.

**What did this investor agree to?**
On the KYC page, **View** beside the declaration shows the exact words. **View statements** shows each ticked statement, who ticked it and when.

**What happens to a document already out when a declaration expires?**
It stays out and can still be signed. New documents wait for a new declaration.

**What happens if I reject a newer declaration?**
The investor is Blocked, even if an older one was accepted.

**Can I change a decision?**
No. Record a new declaration and decide on that one.

**Does a missing tax form stop anything?**
No. It shows as a warning in Members eligibility.

**When does a W-8 expire?**
On 31 December of the third year after it was signed. A W-9 does not expire.

**Who can see the tax ID?**
It is shown in full only on the KYC itself. The tax form and the eligibility card show the last four digits.

**How are investors counted?**
Each investor once, however many commitments. A company counts as the number of owners on its declaration. Someone left out by the reviewer is not counted.

**What is the retirement-plan share?**
Retirement-plan commitments as a part of all commitments, leaving out the manager's own side. At 25% ERISA rules apply to the SPV.

**Who is told when something is about to run out?**
Staff tagged Compliance, in their notifications, once, 30 days before. Nobody is emailed.

**Can I delete a KYC that has a declaration or tax form?**
No. They are the evidence for the SPV's filings.
