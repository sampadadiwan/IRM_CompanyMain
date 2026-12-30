# Onboarding Investors

How a new investor is brought into a fund, an investment opportunity, a deal or a secondary sale, by your team, an outside advisor or the investor.

> **Where to find it:** Your team: Sidebar → [**Funds → Onboard Stakeholder**](/investor_onboardings/new). An outside advisor: [**Onboard LPs**](/onboard_lps) in their own sidebar, once you give them **Onboard**. An investor: the opportunity or sale you gave them access to. Creating stakeholders needs the *Investor Create* permission or the company admin role.

## Pick your guide

| Onboarding into a | Guide | The investor gets |
|---|---|---|
| Fund | [Onboarding into a Fund](fund_onboarding_user_guide) | A commitment and a KYC |
| Investment opportunity | [Onboarding into an Opportunity](investment_opportunity_onboarding_user_guide) | An interest for you to approve |
| Deal | [Onboarding into a Deal](deal_onboarding_user_guide) | An entry in the deal, waiting for you to move it on |
| Secondary sale | [Onboarding into a Secondary Sale](secondary_sale_onboarding_user_guide) | A buyer's interest for you to short-list |

## Words used in these guides

| Word | Meaning |
|---|---|
| Stakeholder | An investor, on screen. Also called an LP |
| Advisor | A person at another firm who acts for investors |
| Prospect | An investor who is new to you, brought by an advisor |
| Onboard | A permission you give an advisor on **one** fund, opportunity, deal or sale, to add new investors there |
| KYC | The form with the investor's identity, address and bank details, which your firm verifies |
| Ask for KYC | A switch on an opportunity, deal or sale. Funds have no switch: onboarding into a fund always creates a KYC |

## The steps, for all four

```mermaid
flowchart LR
  A["Give access<br/>or Onboard"] --> B["Investor, and their<br/>commitment or interest,<br/>are saved"]
  B --> C["KYC is filled in"]
  C --> D["Your firm<br/>verifies the KYC"]
  D --> E["Investor<br/>moves forward"]
```

With **Ask for KYC** off on an opportunity, deal or sale, the two KYC steps are left out.

## Who can do what

| | Fund | Opportunity | Deal | Secondary sale |
|---|---|---|---|---|
| Your team onboards | **Onboard Stakeholder** wizard or Excel | **New interest** on the **Interests** tab | **New Deal Investor** | **New Interest** |
| An advisor onboards a new investor | Wizard or Excel | Wizard | Wizard | Wizard, as a buyer |
| The investor starts it alone | No | **Express interest** | No | **New Interest**, as a buyer |
| KYC | Always | Only with **Ask for KYC** on | Only with **Ask for KYC** on | Only with **Ask for KYC** on |
| Until the KYC is verified | The commitment is live, but its documents are not generated | You can't approve the interest | You can't move the investor to a later status or step | You can't short-list the buyer |

## Letting an advisor bring investors

1. Open **Onboarding Partners**. On a fund: **Actions → Stakeholders → Onboarding Partners**. On an opportunity or deal: **Manage → Access Rights**, the link at the top. On a sale: the same link on its **Access Rights** tab.
2. Enter the **Advisor's email** and click **Give Onboard**. They must already have an advisor login in their own firm.
3. The advisor opens **Onboard LPs** and clicks **Onboard one LP** (fund) or **Onboard one prospect** (the others).
4. They fill in the steps and click **Onboard**. They become that investor's advisor, and see only the investors they advise.

Onboard counts for that one record only. **Remove Onboard**, on the same page, stops new investors; those already onboarded stay with the advisor.

## Choosing the KYC form

If you have more than one KYC form for a type, such as Default and GIFT, you can say which one is used. Set **KYC form for individuals** and **KYC form for non individuals**.

| | A form is chosen | **Any form** |
|---|---|---|
| New KYCs | Use that form | Use the form picked in the wizard, or your Default |
| Lists to choose a KYC from | Show only the investor's KYCs on that form | Show all of the investor's KYCs |
| Where you set it | Fund: on **New Fund** only. Opportunity, deal, sale: on the form, under **Ask for KYC** | The same places |

## Frequently Asked Questions

### Navigation and getting there

**Where do I onboard a new investor?**
Your team uses Sidebar → [**Funds → Onboard Stakeholder**](/investor_onboardings/new) for a fund. For an investment opportunity, deal or secondary sale, add the investor on that record, or let an advisor do it from **Onboard LPs**.

**Where does an outside advisor onboard investors?**
In [**Onboard LPs**](/onboard_lps) in their own sidebar. It lists the funds, opportunities, deals and secondary sales that gave them **Onboard**, and appears once at least one has.

**Why can't the advisor see Onboard LPs in their sidebar?**
Nobody has given them **Onboard** yet. Adding them as an investor advisor or granting access does not give it. Open **Onboarding Partners** on the fund, opportunity, deal or sale and click **Give Onboard**.

### Creating, updating and managing onboarding

**How do I let an advisor onboard investors?**
Open **Onboarding Partners** on the fund, opportunity, deal or secondary sale, enter the **Advisor's email** and click **Give Onboard**. It covers that one record only, so repeat it for each one. The advisor needs an advisor login in their own firm first.

**How do I stop an advisor from onboarding more investors?**
Open **Onboarding Partners** on that record and click **Remove Onboard**. They can add no more there. The investors they already onboarded stay with them.

**Can I onboard many investors at once?**
Only into a fund, with **Import from Excel** in the wizard, or **Upload a sheet** for an advisor. On an opportunity, deal or secondary sale the onboarding wizard adds one investor at a time.

**Who fills in the KYC, the advisor or the investor?**
Either one. Both open the same KYC, so there is only one form to keep up to date. Your firm verifies it afterwards.

### Why use onboarding

**Why ask for a KYC on an opportunity, deal or secondary sale?**
So that nobody moves forward before your firm has verified who they are. Leave **Ask for KYC** off while you are only collecting interest, and turn it on when you reach the KYC stage.

**Why does a fund always create a KYC when I onboard an investor?**
Onboarding into a fund creates a commitment straight away, and the fund's documents are filled from the KYC. An opportunity, deal or secondary sale starts with an interest you still decide on, so there the KYC is your choice.

### What happens when I …

**What happens when an advisor clicks Onboard?**
The investor, their commitment or interest and, where asked for, a blank KYC are saved together, or nothing is. The advisor then sees the KYC to fill in. If this is their first client, they are switched to that client and land on the dashboard instead.

**Who is told when an advisor brings a new investor?**
For an opportunity, deal or secondary sale, your employees tagged **IO**, **Deal** or **Secondary** get an email and an in-app alert. If no active employee has the tag, every active employee is told. For a fund, nobody is told.

### Troubleshooting and edge cases

**Why does it say Waiting for KYC?**
The opportunity, deal or secondary sale has **Ask for KYC** on, and the investor's KYC is not linked or not verified yet. Link their KYC, then click **Verify** on the KYC's page.

**Why is an investor's KYC missing from the list I choose from?**
The fund, opportunity, deal or sale is set to one KYC form, and that KYC is on another. A KYC's form can't be changed, so the investor needs a new KYC on the right form.

**Why is the Ask for KYC switch missing?**
It shows only if your firm uses KYCs, because otherwise nobody could verify one.

**Can an advisor onboard an investor I already have?**
No. The investor must be new to you. For an existing stakeholder, use **Add Investor Advisor** instead, and the advisor acts for them after switching to them.

## Related Guides

- [Onboarding into a Fund](fund_onboarding_user_guide): commitment and KYC in one go.
- [Onboarding into an Opportunity](investment_opportunity_onboarding_user_guide): interests you approve.
- [Onboarding into a Deal](deal_onboarding_user_guide): investors in a deal's pipeline.
- [Onboarding into a Secondary Sale](secondary_sale_onboarding_user_guide): buyers you short-list.
- [Onboard Stakeholder](investor_onboarding_user_guide): every field of the wizard and the Excel sheet.
- [Investor Advisor](investor_advisor_user_guide): what an advisor can and can't see.
- [Investor KYC](investor_kyc_user_guide): filling in and verifying a KYC.
