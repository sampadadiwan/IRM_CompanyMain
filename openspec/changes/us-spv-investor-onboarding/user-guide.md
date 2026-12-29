# US investor eligibility and tax forms

How a firm on the US site checks that each investor may join a US SPV, collects W-9 and W-8 forms, and sees how close the SPV is to its investor limits.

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

## What each status means

| Status | Meaning | What to do |
|---|---|---|
| Eligible | Documents can be sent to sign | Nothing |
| Needs review | A declaration or AML result is waiting for the fund | Open the KYC and decide |
| Blocked | No valid declaration, or it does not qualify | Ask for a new declaration |

## FAQ

**Why can't I send this document for e-signature?**
Its investor is not Eligible for the SPV. The page names the reason. Open the KYC from there to fix it.

**How long does an accepted declaration last?**
12 months, through the last day shown. It covers every US SPV that KYC invests in.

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
