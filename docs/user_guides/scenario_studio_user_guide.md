# Scenario Studio User Guide

Scenario Studio answers "what if" questions about a fund: you start from the fund's actual figures on a date, add assumptions such as an exit or a markdown, and see how IRR, MOIC, DPI, RVPI and TVPI would change, without touching the fund's records.

> **Where to find it:** Sidebar → [**Funds → Scenario Studio**](/fund_scenarios) for every fund you can see, or open a fund and click **Scenario Studio** in its toolbar or on its **Portfolio** tab. Create one with **New scenario**. Viewing needs read access to the fund; creating, changing and publishing need update access. Investors never see it.

---

## Table of Contents

1. [What this is for](#what-this-is-for)
2. [How a scenario works](#how-a-scenario-works)
3. [The five assumptions](#the-five-assumptions)
4. [Reading the results](#reading-the-results)
5. [The other tabs](#the-other-tabs)
6. [Publishing the ratios](#publishing-the-ratios)
7. [Scenario Studio or the older Scenarios screen](#scenario-studio-or-the-older-scenarios-screen)
8. [Who can do what](#who-can-do-what)
9. [Frequently Asked Questions](#frequently-asked-questions)
10. [Related Guides](#related-guides)

---

## What this is for

- Test exit prices and dates before a board or investment committee meeting.
- See what a markdown, a write-off or a follow-on would do to the fund's returns.
- See how paying exit money out to investors moves DPI.
- Compare up to four versions of the future side by side.

## How a scenario works

```mermaid
flowchart LR
    A["Base date<br/>the fund's actual figures"] --> B["Assumptions<br/>applied top to bottom"]
    B --> C["Results<br/>scenario next to actuals"]
    C --> D["Download PDF"]
    C -. optional .-> E["Publish ratios"]
```

| Term | Meaning |
|---|---|
| **Base date** | The date the scenario starts from. The base figures are the fund's real figures on that day. The form calls it **Start from actuals as of**. |
| **Assumption** | One imagined event, for example "sell all of Northwind at 3× cost on 30 June". |
| **Base** and **Scenario** figures | The fund's actuals, and the same figures with the assumptions applied. With no assumptions the two are equal. |
| **Measured on** date | The latest date any assumption reaches. Scenario figures are worked out as of this date, with all other values held flat until then. |

## The five assumptions

| Type | What it does | What you enter |
|---|---|---|
| **Revalue** | Changes what a holding is worth, without a purchase or sale | A percentage change, or a new price per share |
| **Exit** | Sells part or all of a holding. The money goes into fund cash | Share sold, and the price as a multiple of cost, a price per share, or total proceeds |
| **Follow-on** | Invests more in a company | Amount, paid from **Fund cash** or a **Capital call**, and an optional value change |
| **Write-off** | Takes a holding's value to zero | Nothing more |
| **Distribute** | Pays money from the exits listed above it out to investors | Share paid out, and the days after each exit |

The first four apply to one company the fund has invested in, and either all its instruments or one of them. Every assumption is dated on or after the base date.

## Reading the results

- **Cards** for Fund IRR, MOIC, DPI, RVPI and TVPI: the scenario figure, the change, and the base figure.
- **What moves the fund**: a bar chart of each assumption's effect, in order. Switch it between IRR, TVPI and DPI.
- **Portfolio companies**: base and scenario IRR and MOIC for each company, and which assumptions affect it. Click a name to see its cash flows.

IRR is the fund's gross figure. Management fees and carry are not modelled.

## The other tabs

| Tab | What it shows |
|---|---|
| **Cash flows** | Every flow behind the IRR, tagged **Actual**, **Scenario** or **Terminal value**, for the fund or one company. **Only changes** hides the actual ones. |
| **Sensitivity** | Fund IRR for one exit across five prices (half to one and a half times the price you entered) and five dates (your date, then every 6 months for 2 years). |
| **Compare** | This scenario next to up to three others of the same fund, with the actuals as the first column. |

## Publishing the ratios

**Publish ratios** is optional. It saves the scenario's fund ratios, and each portfolio company's IRR and MOIC, as fund ratios labelled with the scenario's name. The fund's reported ratios do not change, investors don't see the published ones, and no one is notified.

## Scenario Studio or the older Scenarios screen

Both are available, and they are separate: scenarios made in one do not appear in the other.

| | Scenario Studio | Older Scenarios |
|---|---|---|
| Open it from | Sidebar, fund toolbar, **Portfolio** tab → **Scenario Studio** | **Portfolio** tab → **Scenarios**, or **Classic scenarios** inside Scenario Studio |
| You enter | Assumptions (exit, revalue, follow-on, write-off, distribute) | Made-up trades one by one, or a percentage change in **Summary Scenario** |
| Results | Update by themselves after each change | Appear after you click **Run Scenario** |
| Also has | Bar chart, sensitivity grid, compare, PDF | Figures in the fund's tracking currency |
| Save as fund ratios | **Publish ratios** | **Finalize** |

The older screen is described in [Portfolio Investments](portfolio_investments_user_guide#modelling-proforma-investments-and-scenarios).

## Who can do what

| Action | Needs |
|---|---|
| See scenarios, open tabs, compare, download the PDF | Read access to the fund |
| Create, edit, duplicate, recompute, compute the sensitivity grid, publish | Update access to the fund |
| Delete | Delete access to the fund |

Company admins can do all of this on every fund of their company. Investors can do none of it.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find Scenario Studio (what-if analysis for a fund)?**
Use Sidebar → [**Funds → Scenario Studio**](/fund_scenarios) to see the scenarios of every fund you can see. For one fund, open it and click **Scenario Studio** in the toolbar, or open its **Portfolio** tab and click **Scenario Studio** there.

**Why can't I see Scenario Studio on a fund?**
The button on the fund page and its **Portfolio** tab needs update access to that fund. With read access only, open Sidebar → [**Funds → Scenario Studio**](/fund_scenarios) instead: you can open and download the fund's scenarios but not change them. Evergreen funds and fund snapshots don't have the toolbar button. Investors never see Scenario Studio.

**What is the difference between Scenarios (Classic scenarios) and Scenario Studio?**
They are two separate tools. **Scenarios** on the **Portfolio** tab is the older screen, where you enter made-up trades or a percentage change. **Scenario Studio** uses assumptions such as exit, revalue and distribute, shows every figure next to the actuals, and adds sensitivity, compare and a PDF. A scenario made in one does not appear in the other.

**Can investors (LPs) see my scenarios?**
No. Scenario Studio is for the fund manager's own team, whatever access an investor has to the fund. Ratios you publish from a scenario are hidden from investors too.

### Creating, updating and managing scenarios

**How do I create a scenario?**
On [**Scenario Studio**](/fund_scenarios) pick a fund and click **New scenario**, or click it from the fund's own list. Enter a name and the date under **Start from actuals as of**, usually the date of your latest valuations, then click **Create scenario**. The form for the first assumption opens next. You need update access to the fund.

**How do I add an assumption to a scenario?**
Open the scenario and click **Add assumption**. Choose **Revalue**, **Exit**, **Follow-on**, **Write-off** or **Distribute**, pick the company if it asks for one, enter the date and details, and click **Add assumption**. The results update by themselves a few seconds later.

**How do I model an exit in Scenario Studio?**
Add an **Exit** assumption. Pick the company, the sale date and the **Share of holding sold (%)**, then set the price as **Multiple of cost** (3 means three times what the fund paid), **Price per share** or **Total proceeds**. To sell only one instrument, choose it under **Instrument**; otherwise the exit covers everything the fund holds in that company.

**How do I show exit money being paid out to investors?**
Add a **Distribute** assumption below the exit. Enter the share of the exit money to pay out and the number of days after each exit. It pays out only the exits listed above it, so use the arrows to move it down if needed. Whatever you don't pay out stays in fund cash.

**How do I model a markdown or a markup of a company?**
Add a **Revalue** assumption, choose the company and date, and enter the **Change in value (%)**, for example -25 for a markdown or 40 for a markup. You can enter a new price per share instead, which is multiplied by the shares held. For a total loss use **Write-off**.

**How do I model a follow-on investment, and where does the money come from?**
Add a **Follow-on** assumption with the company, date and amount. Under **Paid from** choose **Fund cash** to use money the fund already holds, or **Capital call** to ask investors for it on the same date. The new money is valued at cost unless you enter a **Value change by the end (%)**.

**How do I see the results without one of the assumptions?**
Turn its switch from **Included** to **Left out**. The assumption stays in the list and the results recompute without it. Switch it back on at any time. Use the bin icon only if you no longer need it.

**How do I change the name or base date of a scenario?**
Open it and choose **More → Edit name and date**. Changing the date recomputes every figure from the fund's actuals on the new date.

**How do I copy a scenario to try a variation?**
Open it and choose **More → Duplicate to try a variation**. You get a draft named "(copy)" with the same date and assumptions, and you are then editing the copy. The original and its published ratios are not changed.

**How do I compare scenarios side by side?**
On the [**Scenario Studio**](/fund_scenarios) list tick two to four scenarios of the same fund and click **Compare selected**, or open one and add others on its **Compare** tab. The first column is the fund's actuals. The highest value in each row is outlined in green, except RVPI, which is not ranked.

**How do I use the sensitivity grid?**
Open the scenario's **Sensitivity** tab, choose the exit under **Exit to sweep** and click **Compute grid**. It shows the fund IRR for five prices and five sale dates, keeping every other assumption that is switched on. The outlined cell is the exit as you entered it; green cells are better than that and red cells are worse.

**How do I download a scenario as a PDF?**
Open the scenario and click **Download PDF**. The file has its results, assumptions, what moves the fund, portfolio companies and cash flows, plus the sensitivity grid if you have computed one. It covers that one scenario only, not the others on the **Compare** tab.

**How do I publish a scenario's ratios?**
Open the scenario, click **Publish ratios**, read what will be saved and confirm. The button in the popup works once the results are up to date. The ratios are saved on the fund and its portfolio companies under the scenario's name. You need update access to the fund.

**How do I delete a scenario?**
Click the bin icon on the scenario's row, or **Delete** on its page, and confirm. This also deletes any ratios it published, and it can't be undone. The fund's reported ratios are not affected. You need delete access to the fund.

### Why use Scenario Studio

**Why use Scenario Studio instead of a spreadsheet?**
It starts from the fund's own capital calls, distributions, investments and valuations, so there is nothing to copy, and with no assumptions it gives the same figures as the fund. You see what each assumption moved, and the cash flows behind every IRR, so the numbers are easy to explain.

**Why does the order of assumptions matter?**
They are applied from top to bottom. A **Distribute** pays out only the exits above it, so an exit placed below it is not paid out. The order also decides how the **What moves the fund** chart splits the change between assumptions. Use the up and down arrows to reorder.

**Are management fees and carry included in a scenario?**
No. The IRR is the fund's gross IRR, built from capital calls, distributions and what the fund still holds. Fees and carry on the imagined events are not modelled, so don't read the result as an investor's net return.

### What happens when I …

**What happens to the fund's records when I create a scenario?**
Nothing. Assumptions never create investments, valuations, capital calls or distributions, and no one is notified. Only **Publish ratios** saves anything on the fund, and those ratios carry the scenario's name.

**What happens when I publish a scenario?**
The fund's IRR, MOIC, DPI, RVPI and TVPI, and each portfolio company's IRR and MOIC, are saved as fund ratios labelled with the first 40 characters of the scenario's name. Publishing again replaces the earlier ones. Reported ratios, dashboards and reports keep showing actuals, investors don't see them, and no one is notified.

**What happens if I change a scenario after publishing it?**
Its status becomes **Changed since publish**. The ratios you published stay as they were until you click **Publish ratios** again, which replaces them.

**What happens when the fund's data changes after I built a scenario?**
The scenario does not update by itself when a new investment, valuation or capital call is recorded. Open it and choose **More → Recompute with latest fund data**. If you had published it, publish again as well, because recomputing does not change the published ratios.

### Troubleshooting and edge cases

**Why didn't DPI change when I added an exit?**
Exit money goes into fund cash first, and DPI counts only money paid to investors. Add a **Distribute** assumption below the exit to pay it out. DPI then goes up, RVPI goes down and TVPI stays the same.

**Why did the fund IRR fall when I dated an assumption in the future?**
Scenario figures are measured on the latest date any assumption reaches, and every other value is held flat until then. The same value received later means a lower IRR. The chart shows this as its own **Hold value to** step, so you can tell it apart from the effect of the assumption.

**Why does a scenario say the fund's cash ends below zero?**
A follow-on paid from **Fund cash** uses more money than the fund has on that date. Change **Paid from** to **Capital call**, or add an exit that brings money in. The figures are still computed; this is a warning only.

**Why can't I pick a company or date in an assumption?**
Only companies the fund has invested in are listed, and the instrument list shows only what this fund holds in that company. The date must be on or after the scenario's base date; for an earlier event, move the base date back with **More → Edit name and date**.

**Why is the Publish ratios button greyed out?**
The results don't match the latest assumptions yet. Wait until the status shows **Results current**. If it shows **Out of date**, click **Compute now**; if it shows **Couldn't compute**, fix the problem described there first.

**What does "Out of date" mean on a scenario?**
The assumptions changed after the figures were computed. Click **Compute now** to refresh them. The PDF prints the last computed figures and says when they are out of date.

**Why is the sensitivity grid not available?**
It needs at least one **Exit** assumption, because it tests different prices and dates for an exit. Add one on the **Scenario** tab and come back. If you can see an exit but no **Compute grid** button, you have read access only.

**Why won't Compare selected work for the scenarios I ticked?**
Scenarios can be compared only within one fund, so ticking scenarios of two funds takes you back to the list with a message. Only the first four are compared. A blank column means that scenario has not been computed yet; open it to start it.

---

## Related Guides

- [Portfolio Investments](portfolio_investments_user_guide): the holdings a scenario starts from, and the older Scenarios screen.
- [Valuations](valuations_user_guide): the values used as the base figures.
- [Fund Ratios](fund_ratios_user_guide): where the reported ratios and published scenario ratios are listed.
- [Capital Distributions](capital_distributions_user_guide): recording a real payout once an exit happens.
