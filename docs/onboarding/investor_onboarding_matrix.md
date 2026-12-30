# Onboarding investors: funds, opportunities, deals and sales

How a new investor, their KYC and their commitment or interest are created, who can do each step, and which policy checks it.

> **Status, 30 December 2026.** Funds work this way on `main`. An advisor onboarding into an opportunity, deal or sale, and the "Ask for KYC" setting, are on the branch `onboarding_io_deals_sales` and not merged. 🟡 marks what that branch adds. The guides for users start at [Onboarding Investors](../user_guides/onboarding_user_guide.md).

## Terms

| Term | Meaning |
|---|---|
| Firm | The company that owns the fund, opportunity, deal or sale |
| Investor | In the matrix: an existing investor's own user, acting without an advisor |
| Advisor | A person at another company who acts for investors |
| Onboard | A permission the firm gives an advisor on **one** fund, opportunity, deal or sale. It lets them add new investors there |
| Ask for KYC | A setting on an opportunity, deal or sale. Off by default. Funds have no such setting: they always create a KYC |
| Commitment | An investor's agreed amount in a fund |
| Interest | A request to invest, which the firm then decides on. In a deal it is the Deal Investor; in a sale, a buyer's interest |

## The matrix

🔒 rows are the checks in the code. For opportunities, deals and sales, the KYC steps apply only when Ask for KYC is on.

| Step | Fund: Advisor | Fund: Investor | Opportunity: Advisor | Opportunity: Investor | Deal: Advisor | Deal: Investor | Sale: Advisor | Sale: Investor |
|---|---|---|---|---|---|---|---|---|
| **1. Get access** | Firm gives Onboard on the fund | Firm gives access to the fund | Firm gives Onboard on the opportunity | Firm gives access to the opportunity | Firm gives Onboard on the deal | Firm gives access to the deal | Firm gives Onboard on the sale | Firm gives access as a buyer |
| 🔒 Policy check | `OnboardingAuthority.allowed?` | `permissioned_investor?` | `OnboardingAuthority.allowed?` | `permissioned_investor?` | `OnboardingAuthority.allowed?` | `permissioned_investor?` | `OnboardingAuthority.allowed?` | `permissioned_investor?(:buyer)` |
| **2. Start** | Onboard LPs page | Not possible: the firm adds the commitment | Onboard LPs page | Express interest, on the opportunity | Onboard LPs page | Not possible: the firm adds them | Onboard LPs page | New Interest, on the sale |
| 🔒 Policy check | `InvestorOnboardingPolicy#new?` | `CapitalCommitmentPolicy#create?` refuses | `InvestorOnboardingPolicy#new?` | `ExpressionOfInterestPolicy#create?` | `InvestorOnboardingPolicy#new?` | `DealInvestorPolicy#create?` refuses | `InvestorOnboardingPolicy#new?` | `InterestInvestorPolicy#create?` |
| **3. Fill in the form** | New investor, login, KYC type, commitment | - | New investor, login, amount | Amount and KYC | New investor, login, amount | - | New investor, login, shares and price | Shares and price |
| **4. Save** | Investor, KYC and **commitment** | - | Investor and interest. KYC if Ask for KYC is on | Interest. 🟡 If Ask for KYC is on: a KYC too | Investor and Deal Investor. KYC if Ask for KYC is on | - | Investor and buyer interest. KYC if Ask for KYC is on | Buyer interest. 🟡 If Ask for KYC is on: a KYC too |
| 🔒 Policy check | `InvestorOnboard#delegated_authority_held?` asks for Onboard again | - | `InvestorOnboard#delegated_authority_held?` asks for Onboard again | `ExpressionOfInterestPolicy#own_links?`: only their own investor and KYC | `InvestorOnboard#delegated_authority_held?` asks for Onboard again | - | `InvestorOnboard#delegated_authority_held?` asks for Onboard again | `InterestInvestorPolicy#create?` |
| **5. Open the KYC** | Yes, straight after Onboard | Yes, the KYC the firm made | 🟡 Yes, straight after Onboard | 🟡 Yes, straight after Save | 🟡 Yes, straight after Onboard | Yes, the KYC the firm made | 🟡 Yes, straight after Onboard | 🟡 Yes, straight after Save |
| 🔒 Policy check | `InvestorKycPolicy#show?`: KYC → commitment → fund they have access to | `InvestorKycPolicy#show?`: their own KYC | `InvestorKycPolicy#show?` 🟡 new route: KYC → interest → opportunity | `InvestorKycPolicy#show?`: their own KYC | `InvestorKycPolicy#show?` 🟡 new route: KYC → Deal Investor → deal | `InvestorKycPolicy#show?`: their own KYC | `InvestorKycPolicy#show?` 🟡 new route: KYC → buyer interest → sale | `InvestorKycPolicy#show?`: their own KYC |
| **6. Submit the KYC** | Yes | Yes | 🟡 Yes | Yes | 🟡 Yes | Yes | 🟡 Yes | Yes |
| 🔒 Policy check | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` | `InvestorKycPolicy#update?` |
| **7. Firm is told of the new investor or interest** | No | - | Email and alert: IO tag | Email and alert: IO tag | Email and alert: Deal tag | - | Email and alert: Secondary tag | The sale's own interest email |
| **8. Firm goes ahead** | No approval: the commitment is live. **Its documents are blocked until the KYC is verified** | Same | Approves the interest | Approves the interest | Moves the Deal Investor to the next status or step | Same | Short-lists the interest | Short-lists the interest |
| 🔒 Policy check (firm) | `CapitalCommitmentPolicy#generate_documentation?`: KYC linked and verified | `CapitalCommitmentPolicy#generate_documentation?`: KYC linked and verified | `ExpressionOfInterestPolicy#approve?` 🟡 moving forward refused until the KYC is verified | `ExpressionOfInterestPolicy#approve?` 🟡 moving forward refused until the KYC is verified | `DealInvestorPolicy#update?` 🟡 moving forward refused until the KYC is verified | `DealInvestorPolicy#update?` 🟡 moving forward refused until the KYC is verified | `InterestPolicy#short_list?` 🟡 moving forward refused until the KYC is verified | `InterestPolicy#short_list?` 🟡 moving forward refused until the KYC is verified |
| **9. Follow it afterwards** | Yes, after switching to the investor | Yes | Yes, after switching to the investor | Yes | Yes, after switching to the investor | Yes | Yes, after switching to the investor | Yes |
| 🔒 Policy check | `CapitalCommitmentPolicy#show?` | `CapitalCommitmentPolicy#show?` | `ExpressionOfInterestPolicy#show?` | `ExpressionOfInterestPolicy#show?` | `DealInvestorPolicy#show?` | `DealInvestorPolicy#show?` | `InterestInvestorPolicy#show?` | `InterestInvestorPolicy#show?` |

**Notes**

- **Step 5, advisor, all four:** if the advisor is still in their own firm, they first see "Access Denied" with a button that switches them to the investor and opens the KYC.
- **Step 6:** either the advisor or the investor can fill in the KYC. Nobody has to do it straight after Onboard.
- **Step 8, sale:** `short_list?` also lets a buyer in, but only to withdraw. `InterestShortList` lets only the sale's owner short-list.
- **Step 8, fund:** the commitment is saved without a verified KYC, but its agreement, statements, call notices and distribution notices are not generated until the KYC is linked and verified. The one exception: a firm can turn off "Generate only when KYC is verified" on a template (`Document#require_kyc_verified`). Even then a KYC must be linked.
- **Step 9, deal and sale:** 🟡 a new investor brought in by an advisor is given access to the deal, or to the sale as a buyer, so their own login can follow it. Funds and opportunities already do this.

## Why an advisor can open the KYC in a fund but not elsewhere

```mermaid
flowchart LR
  K["KYC"] --> C["Commitment"] --> F["Fund the advisor<br/>has access to"] --> Y["KYC opens"]
  K2["KYC"] --> I["Interest"] --> O["Opportunity the advisor<br/>has access to"] --> N["Refused today<br/>opens after the change"]
```

- The rule is `InvestorKyc.for_investor_advisor`. It finds a KYC only through a commitment in a fund the advisor has access to.
- Fund onboarding creates the commitment together with the KYC, so the rule is met at once.
- An opportunity, deal or sale creates an interest instead, so the rule finds nothing.

## Decisions

**All four follow the fund flow, and funds do not change.** Agreed 30 December 2026.

### One KYC link on every model

| Model | `investor_id` | `investor_kyc_id` |
|---|---|---|
| `CapitalCommitment` | Yes | Yes |
| `ExpressionOfInterest` | Yes | Yes |
| `DealInvestor` | Yes | Yes, optional |
| `Interest` (sale) | Yes | Yes, optional |

Existing rows stay blank. The KYC must belong to the same investor and the same firm.

### Same flow as funds, when Ask for KYC is on

| Step | Fund today | 🟡 Opportunity, deal, sale |
|---|---|---|
| Onboard saves | Investor, blank KYC, commitment linked to it | Investor, blank KYC, record linked to it |
| KYC email, a switch on the form | Link to the investor's login and the advisor | The same |
| Who fills in the KYC | Either of them | The same |
| Page after Onboard | The KYC page. If refused, a button switches the advisor to the investor | The same. With Ask for KYC off: the Onboard LPs list, as there is no KYC |

An investor acting alone picks one of their KYCs. If they have none, Save creates a blank one, opens the KYC page and emails them the link too.

### Access to the KYC

| Who | Where in the code | 🟡 Change |
|---|---|---|
| Advisor: open, list, get the email | `InvestorKyc.for_investor_advisor` | Also a KYC linked to an opportunity, deal or sale they were given access to for that investor. Their `InvestorAccess` for that investor must be approved |
| Advisor: edit | `InvestorKycPolicy#investor_owns_kyc?` | Today any KYC with no commitment can be edited. Once linked to a record, access to that record is needed |
| Firm's staff: open | `InvestorKycPolicy.staff_visible_kycs` | Also KYCs linked to an opportunity, deal or sale they have access to. Verifying still needs KYC Approve |
| Investor | `InvestorKycPolicy#show?` | None |

### Rules agreed

| # | Rule | Why |
|---|---|---|
| 1 | Ask for KYC is offered only when the firm has KYCs enabled | Otherwise its employees could not see or verify one |
| 2 | Only **forward** moves are blocked. Declining, rejecting, withdrawing and going back stay allowed | Waiting for a KYC should not trap anyone |
| 3 | On a deal, everyone waits at their current step, even the first, once the setting is on | The firm can leave it off early on and turn it on when the KYC matters. The setting's help text says so |
| 4 | Screens say **KYC verified** | An interest has its own separate "Verified" mark |

### Which KYC form

An advisor or investor may not know which of the firm's KYC forms to use, so the firm can set it once.

| Rule | Detail |
|---|---|
| Where it is set | Fund, opportunity, deal and sale: one optional setting for individuals, one for non individuals |
| Left blank | Any of the firm's KYC forms, as before |
| Set | A new KYC is made on that form. A KYC on another form cannot be linked |
| KYC dropdowns | Form set: only the investor's KYCs on that form. Not set: all of them. A KYC already linked stays listed on its own record |
| Ask for KYC turned off | The form chosen on an opportunity, deal or sale stops applying. Funds have no such switch |
| Funds | Chosen on **New Fund** only. An existing fund has none, takes any form, and cannot get one later |
| Commitments already there | Not checked again. The rule applies when a KYC is linked or changed |
| A KYC's form | Fixed once created. An investor whose only KYC is on another form needs a second KYC |

The Kanban board is left as it is: it is being dropped.

**For later, not now:** copying PAN, bank details and address from a verified KYC to a buyer's interest.

### Two places in deals that need care

| # | What the code does today | Decided |
|---|---|---|
| A | Changing the status of several Deal Investors at once (`bulk_update_status`) writes straight to the database, with no checks | Check each one's KYC there too. The others go through, and the firm is told who is waiting |
| B | Moving a Deal Investor on marks the current step complete before the move (`PerformActivityAction`, `CompleteDealActivity`) | Check the KYC first. If it is not verified, nothing changes |

## Flow when Ask for KYC is on

```mermaid
flowchart TB
  A["Advisor<br/>onboards a new investor"] --> S["Investor, interest and<br/>blank KYC are saved"]
  B["Investor acting alone<br/>sends an interest"] --> Q{"Has a KYC?"}
  Q -->|yes, must choose one| P{"Firm has verified<br/>the KYC?"}
  Q -->|no| S
  S --> K["KYC page opens.<br/>Link emailed"]
  K --> D["The advisor or the investor<br/>fills it in and submits"]
  D --> P
  P -->|no| W["Blocked<br/>Waiting for KYC"]
  P -->|yes| R["Firm can approve,<br/>short-list or move on"]
```

## Requirement: a required KYC must be verified first

**If Ask for KYC is on for an opportunity, deal or sale, an investor there cannot move forward until their KYC is linked and verified by the firm.** Submitted is not enough. This follows funds, where documents wait for a verified KYC.

| | Opportunity | Deal | Sale |
|---|---|---|---|
| Which KYC | The one linked to the interest | The one linked to the Deal Investor | The one linked to the buyer interest |
| **Blocked until verified** | Approving the interest, and so allocating it and turning it into an SPV commitment | Moving the Deal Investor to Active or to a later step | Short-listing the buyer interest, and so allocating it |
| **Still allowed** | Changing the amount, withdrawing | Declining, moving back, editing other details, notes and documents | Rejecting, withdrawing |
| What the firm sees | "Waiting for KYC" and a greyed-out button | The same | The same |

| Rule | Detail |
|---|---|
| Who it covers | Every investor on that record, whether an advisor, the investor or the firm's own staff added them |
| Every way in | Buttons, bulk actions, imports, automatic steps and the API. It is checked when the record is saved, not only on the button |
| Ask for KYC turned on later | Anyone already approved, short-listed or moved on stays where they are. The rule applies to their next move |
| KYC un-verified later | The same: nothing is undone, the next move is blocked |
| Ask for KYC off | No check. Everything works as today |
| Funds | Not changed |

**Examples.** Lotus Growth Round, Ask for KYC on.

| # | Situation | Result |
|---|---|---|
| 1 | Dune Family has a blank KYC, and the firm clicks Approve | Refused: waiting for KYC |
| 2 | Dune Family has submitted it, the firm has not verified it | Still refused |
| 3 | The firm verifies the KYC, then clicks Approve | Approved |
| 4 | The firm bulk-approves five interests, two without a verified KYC | Three approved, two refused with the reason |
| 5 | A Deal Investor with no verified KYC is moved to Active | Refused |
| 6 | The same Deal Investor is declined | Allowed |
| 7 | Ask for KYC is off, and there is no KYC | Allowed, as today |

## Who gets the emails

| Email | Goes to |
|---|---|
| KYC link, fund | The investor's login and the advisor, if switched on in the form |
| KYC link, opportunity, deal or sale | Today only the investor's login, if one was created and the email is switched on. 🟡 With the new access the advisor gets it too, as the form already says |
| New investor from an advisor, opportunity | The firm's staff tagged `IO`, or all employees if nobody is tagged |
| New investor from an advisor, deal | The same, with the tag `Deal` |
| New investor from an advisor, sale | The same, with the tag `Secondary` |
| New commitment from an advisor, fund | Nobody |

## Where the code is

| What | File |
|---|---|
| Onboarding form and saving | `app/packs/funds/investor_onboardings/` |
| The Onboard permission | `services/onboarding_authority.rb` in that folder |
| Asking for a KYC, waiting for it, and the KYC form | `app/packs/core/investor_kycs/models/concerns/`: `asks_for_kyc.rb`, `waits_for_kyc.rb`, `kyc_form_settings.rb`, `kyc_form_required.rb` |
| Investor acting alone | `app/packs/core/investor_kycs/services/own_interest_with_kyc.rb` |
| KYC access | `app/packs/core/investor_kycs/policies/investor_kyc_policy.rb` and `models/investor_kyc.rb` |
| Interests in opportunities | `app/packs/funds/investment_opportunities/policies/expression_of_interest_policy.rb` |
| Deal Investors | `app/packs/startups/deals/policies/deal_investor_policy.rb` |
| Buyer interests in sales | `app/packs/secondaries/interests/policies/` |
