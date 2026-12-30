# SPVs User Guide

An **SPV** (special purpose vehicle) is a small fund set up to invest in one company. In CapHive an SPV is a fund of type SPV: capital calls, documents, distributions and reports work as they do on any fund.

> **Where to find it:** Sidebar → **Funds → SPVs**. Your firm must have the SPV feature switched on (ask CapHive support). Company admins manage templates, create SPVs and undo a creation; employees see the SPVs they already have access to; investors see their SPV in their portal as any other fund.

## Key Terms

| Term | What it means |
|---|---|
| **SPV template** | Settings every new SPV starts with: legal structure, US exemptions, investor cap, unit class, fees, account number prefix and the fund whose document templates are copied |
| **Investor cap** | The most distinct investors allowed when an SPV is created from an opportunity. It counts investors, not look-through owners |
| **EIN** | The SPV's US tax id. Stored encrypted; only the last four digits are shown |
| **Frozen opportunity** | An opportunity with an SPV: its expressions of interest and allocations cannot change until the creation is undone |

## How it works

```mermaid
flowchart LR
    T[SPV template] --> P[Preview on the opportunity]
    IO[Allocated, locked opportunity] --> P
    P -->|no blockers, confirm| S[SPV with one commitment per allocation]
    S -->|nothing paid or signed| U[Undo]
    U --> IO
```

## Set up a template

1. Open **Funds → SPVs → Templates** and choose **New Template**.
2. Check **Market**. **US** turns on Form D filings and investor declarations. **None** is a plain SPV. It starts as US on the US site and None elsewhere.
3. Give it a name and unit class, and check the fees, investor cap and account number prefix.
4. Under **Copy document templates from**, pick a fund whose commitment, call, statement and distribution templates each new SPV should get.
5. **Save**. Changing a template later does not change SPVs already made from it.

## Create an SPV from an opportunity

1. On the opportunity, allocate, then choose **Allocation → Lock Allocations**.
2. Choose **Allocation → Create SPV**. The preview lists one commitment per approved, allocated expression of interest.
3. Fix anything shown as a blocker. Warnings (for example a missing KYC) do not stop creation.
4. Choose **Create SPV** and confirm. Each investor is told once, in the app and by email, what to do next.

You can also create an empty SPV with **Funds → SPVs → New SPV**.

## See and change the SPV's details

Open the SPV and expand the fund details panel: the **SPV details** card shows the target company, structure, exemptions, investor cap and masked EIN. To change them, a company admin chooses **Actions → Edit Fund** and goes to the **SPV Details** step. The structure cannot change. The cap cannot go below the investors already in the SPV; if it does, nothing is saved.

## Undo a creation

Open the SPV and choose **Actions → Undo SPV creation**. The SPV and the commitments made with it are removed; investors and KYCs are kept. Undo is refused once money has been received, anyone has signed a document of the SPV (even if others have not yet), or units, ledger entries, distributions or extra commitments exist.

## Frequently Asked Questions

### Why is the Create SPV button disabled?
The preview has a blocker, listed in red at the top: allocations not locked, nothing allocated, more investors than the cap, a name already used, or an investor record still to be created.

### Why can't I change an expression of interest?
The opportunity has an SPV. Open the SPV, choose **Actions → Undo SPV creation**, make the change, then create the SPV again.

### Why is Undo refused?
Money has been received, at least one person has signed a document, or records were added to the SPV after it was made. These are records of what happened and are not removed.

### Do investors get an email when the SPV is created?
Yes, one. It names the SPV, says what to do next and links to their KYC. A member added directly to an SPV gets it too; imported commitments do not.

### What happens if creation fails part way?
Nothing is saved. The status page says why and names the investor concerned. Fix it and create again.

## Related Guides

- [Investment Opportunities](investment_opportunity_user_guide.md)
- [Capital Commitments](capital_commitments_user_guide.md)
