# Allocation Run Templates User Guide

Allocation run templates let you define a close once and run it for any period with one action. A template remembers one fund and the options you always run it with. A group puts templates in run order, so the master fund always finishes before its feeders.

> **Where to find it:** Sidebar → [**Funds → Allocation Run Templates**](/allocation_run_templates); create with **New Template** or **New Group**, or with **Save as template** on a past run in the fund's **Actions → Account Entries → Allocate Account Entries** screen. Needs the Funds module; creating, editing and running need update rights on every fund involved (or company admin).

> An allocation run evaluates a fund's allocation formulas for a period and creates account entries (plus fund ratios and investor statements when those options are on); you start one by hand from the fund's **Actions → Account Entries → Allocate Account Entries** screen. Only one run at a time is allowed on a fund. See [Runs on the allocation screen](#runs-on-the-allocation-screen) for locking, unlocking and checking a run.

---

## Table of Contents

1. [Why use templates](#why-use-templates)
2. [Saving a template from a past run](#saving-a-template-from-a-past-run)
3. [Creating a template from scratch](#creating-a-template-from-scratch)
4. [Creating a group and setting the run order](#creating-a-group-and-setting-the-run-order)
5. [Running a group](#running-a-group)
6. [The pre-flight check](#the-pre-flight-check)
7. [Following progress](#following-progress)
8. [When a template fails](#when-a-template-fails)
9. [Run history](#run-history)
10. [Who can do what](#who-can-do-what)
11. [Runs on the allocation screen](#runs-on-the-allocation-screen)
12. [Frequently Asked Questions](#frequently-asked-questions)
13. [Related Guides](#related-guides)

---

## Why use templates

Every quarter the same funds are run with the same options, in the same order, and the only thing that changes is the period. Without templates each run has to be typed in again, and the order lives in someone's head. Templates and groups put that knowledge in the system:

- **No re-typing.** The fund, formula scope, formula tags, statement and ratio options are saved once.
- **No wrong order.** Templates in a group run strictly one after another, in the order you set.
- **No half-done close.** Every template is checked before anything starts. If one would be refused, nothing runs and you are shown why.
- **Fail early.** If a template fails mid-way, the group stops and the remaining templates are reported as skipped.
- **A record.** Every run of a group is kept, with a link to the allocation run each template produced.

---

## Saving a template from a past run

This is the easiest way, because the settings have already been worked out by running them.

1. Open the fund and choose **Actions → Account Entries → Allocate Account Entries**.
2. In **Previous Runs**, find the run whose settings you want to keep and click **Save as template**.
3. The popup lists exactly what will be copied and reminds you that the period is *not* saved.
4. Give the template a name that says which fund and which close it is for, such as *Master Fund — quarterly*, and click **Save template**.

Nothing runs when you save. The template appears under **Funds → Allocation Run Templates**.

---

## Creating a template from scratch

1. Go to **Funds → Allocation Run Templates** and click **New Template**.
2. Choose the fund. The form has the same options as the allocation screen, each with a short explanation:
   - **Run allocation formulas**, with the formula scope (Accounting, Reporting or both) and optional formula tags.
   - **Generate fund ratios**, **Explain formulas** and **Sample run** (a few folios only — a group run warns if this is on).
   - **Generate investor statements**, with *Statement for* and the *Statement document* to use.
3. Click **Save template**.

A template must at least run formulas or generate statements. The statement document is remembered by reference: if it is later deleted, runs of the template are blocked until you pick another.

---

## Creating a group and setting the run order

1. On **Allocation Run Templates**, click **New Group**.
2. Name the close, for example *Quarterly close* or *Annual close*.
3. Tick the templates that belong to it and give each a **position**. Lower numbers run first — put the **master fund before its feeders**.
4. Click **Save group**.

A fund may appear in more than one group with different templates (quarterly tags in one, annual tags in another), and a template may belong to more than one group. A template that is in a group cannot be deleted until it is removed from the group.

---

## Running a group

1. On **Allocation Run Templates**, click **Run** on the group's card (or on the group's page).
2. The popup explains what will happen, then asks for the **start date** and **end date**. The same period is applied to every template.
3. If the group has been run before, **Resume from the failed template** is ticked by default. Leave it on to skip the templates that already succeeded for exactly this period; untick it to run everything again.
4. Click **Check templates**. Nothing runs yet — you go to the pre-flight page first.

Only one group can run at a time for your entity. While a group is running, the **Run** buttons are disabled and a manual allocation on a fund the group still has to reach is refused.

---

## The pre-flight check

The pre-flight page checks every template for the requested period and shows one row per template, in run order, with a result:

| Result | Meaning |
|--------|---------|
| **Ready** | All checks passed. |
| **Warnings** | Will run, but read the message first — usually a gap in the dates or a sample run. |
| **Blocked** | Would be refused. Nothing in the group runs while any template is blocked. |
| **Already done** | Succeeded in the previous run for this period and will be skipped. |

What is checked:

- You have the right to run allocations on the fund.
- No locked allocation run already covers the period on that fund.
- No other allocation run on that fund is unfinished, and its formulas are not being switched to or from incremental allocation.
- No blocking validation rule fires for the fund and period; warnings are shown too.
- The statement document still exists, if the template generates statements.
- Every formula tag on the template still exists in the entity settings.
- The period starts the day after the last locked run on the fund (a gap is a warning, not a blocker).

If everything passes, click **Start run**. If something is blocked, fix it (the message says what and links to the fund's allocation screen), then click **Check again**.

---

## Following progress

After you start a run you land on its progress page, which refreshes itself every few seconds. It shows a progress bar and, for each template, its status (pending, running, success, failed, skipped, or **Reused** for a template kept from an earlier successful run of this period — the pre-flight calls these *Already done*), how long it took, and links to the account entries it produced and to the fund's allocation screen.

You can leave the page. When the group finishes you receive an in-app alert and an email listing the result of every template.

A successful group run does not lock its allocation runs. Lock each one on the fund's allocation screen once you have reviewed it; a run left unlocked is locked automatically one to two days after it was made.

---

## When a template fails

A template that runs formulas counts as successful only when its allocation run finishes with status **Success**; a statements-only template succeeds when its run finishes with a blank or **Success** status (no recorded error). Anything else — an error, or a formula run left at *Pending* — stops the group. Templates after it are not run and are marked **Skipped**.

To recover:

1. Open the progress page and read the failure message on the failed template.
2. Fix the cause on the fund (a formula, a missing valuation, a document…).
3. Click **Run** on the group again with the same period. With **Resume from the failed template** ticked, the templates that already succeeded are shown as *Already done* and only the failed one and those after it run.

Each run creates a new allocation run record on the fund; earlier ones stay in the fund's history.

---

## Run history

- **Allocation Run Templates → Run History** lists every time any group was run, newest first, with its period, status, progress and who started it.
- A group's page has its own **Run history** tab.
- A template's page has a **Runs** tab showing every group run it took part in.

History is kept even after a group or template is deleted.

---

## Who can do what

- **Company admins** can define, change and run any template or group in the entity.
- **Other employees** can define and change a template when they may run allocations on its fund, and can run a group only when they may run allocations on **every** fund in it. The pre-flight checks this fund by fund before anything starts.
- Investors never see these screens.

---

## Runs on the allocation screen

The fund's **Actions → Account Entries → Allocate Account Entries** screen lists every run of the fund under **Previous Runs**, whether you started it by hand or a group did. Each row has these icons:

| Icon | What it does | Shown when |
|------|--------------|------------|
| **Rerun** | Opens the form filled in with that run's dates and options, to start a new run | Always |
| **Save as template** | Copies the run's fund and options into a template | You may run allocations on the fund |
| **Lock** / **Unlock** | Protects the period from being run again, or allows it again | Unlocked / locked run |
| **Mark as crashed** | Frees the fund after a run that stopped without finishing | The run is unfinished and nothing is running it |
| **Account Entries** | Lists the entries the run made | Runs made after 29 March 2025 |
| **View Report** | Opens the [period report](account_entries_period_report_user_guide) for the run | You are staff with access to the fund |
| **Check this allocation run** | Checks that the run finished and that its numbers add up | You may run allocations on the fund |

- **One run at a time.** A second run on the same fund is refused until the first finishes.
- **Replacing entries is confirmed.** If the run would delete entries already generated for the period, a popup shows how many and asks you to tick **I understand** before **Delete and re-run**.
- **Unlocking is confirmed.** The popup names every run it will unlock and says whether locked financial statements go back to Draft.
- **Runs lock themselves.** A run left unlocked is locked on the first night after it is 24 hours old.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find Allocation Run Templates in CapHive?**
Sidebar → [**Funds → Allocation Run Templates**](/allocation_run_templates). The page has three tabs: **Groups** (the default), **Templates** and **Run History**, and the buttons **Run History**, **New Template** and **New Group** at the top right.

**How do I open the fund's allocation screen, where Save as template lives?**
Sidebar → [**Funds → Funds**](/funds), open the fund, then **Actions → Account Entries → Allocate Account Entries**. The **Previous Runs** list on that screen has the **Save as template** icon on each run. See [Saving a template from a past run](#saving-a-template-from-a-past-run).

**Where do I see the past allocation runs of a fund?**
Open the fund, then **Actions → Account Entries → Allocate Account Entries**. **Previous Runs**, below the form, lists every run with its period, options, status, who ran it, whether it is locked and its check result. See [Runs on the allocation screen](#runs-on-the-allocation-screen).

**Where do I see every group run that has ever happened?**
Click **Run History** at the top of Allocation Run Templates, or open [**Run History**](/allocation_group_runs) directly; it lists every group run newest first with period, status, progress and who started it. A group's page has its own **Run history** tab, and a template's page has a **Runs** tab. See [Run history](#run-history).

**Where is the progress page of a run I started?**
Starting a run takes you straight to its page (tabs **Progress** and **Details**). While a group is running a **View progress** button also appears at the top of Allocation Run Templates and on the group's page, and the finish alert links back to it. See [Following progress](#following-progress).

**I can't see Allocation Run Templates in the sidebar. Why?**
The **Funds** sidebar block and this page need the Funds module (`enable_funds`) and a non-investor role; investor logins never see it. If you see the page but cannot open or run a template or group, you lack update rights on one of its funds. See [Who can do what](#who-can-do-what).

### Creating, updating and managing templates and groups

**How do I create an allocation run template?**
Either open a fund's **Allocate Account Entries** screen and click **Save as template** on a past run (settings are copied, the period is not), or go to **Funds → Allocation Run Templates** and click [**New Template**](/allocation_run_templates/new). Choose the fund and options, then **Save template**. See [Creating a template from scratch](#creating-a-template-from-scratch).

**What must a template contain to be saved?**
A unique name (per entity, up to 100 characters), a fund of your entity, and at least one of **Run allocation formulas** or **Generate investor statements**. If it generates statements, *Statement for* is required and the statement document must be an SOA or investor statement template on that same fund.

**How do I edit a template?**
On the **Templates** tab open the row's action menu and choose **Edit**, change the options and save. You need update rights on the template's fund, or be a company admin.

**How do I delete a template?**
On the **Templates** tab choose **Delete** from the row's action menu and confirm. If the template is in a group the item shows **Delete (in a group)** and is disabled: edit the group and untick it, or delete the group, first.

**How do I create a group and set the run order?**
Click [**New Group**](/allocation_run_template_groups/new), name the close, tick the templates and give each a **position** (whole number above zero; lower runs first), then **Save group**. Put the master fund before its feeders. See [Creating a group and setting the run order](#creating-a-group-and-setting-the-run-order).

**How do I change a group's order or templates?**
On the group's card open the settings menu and choose **Edit order and templates**, or click **Edit** on the group's page. Change positions, tick or untick templates and save; a group must keep at least one template.

**How do I delete a group?**
Group card settings menu → **Delete**, or **Delete** on the group's page, then confirm. The templates in it and its run history are kept.

**How do I run a group for a period?**
Click **Run** on the group's card, enter the **start date** and **end date** (it defaults to the last full quarter), leave **Resume from the failed template** as needed, click **Check templates**, review the pre-flight page, then click **Start run**. See [Running a group](#running-a-group).

**Can I run a single template without a group?**
No. A template only runs inside a group, so create a one-template group for it, or run the fund manually from its **Allocate Account Entries** screen.

**How do I run an allocation for a fund by hand?**
Open the fund, then **Actions → Account Entries → Allocate Account Entries**. Set the start and end dates, keep **Run Allocation Formulas** ticked, choose **For** (Accounting, Reporting or Both) and any tags, then click **Submit**. If entries were already generated for the period you are asked to confirm that they will be replaced. You need update rights on the fund.

**How do I run the same allocation again?**
Click the **Rerun** icon on the run under **Previous Runs**. The form opens with that run's dates and options, so check them and click **Submit**. If the period is locked, unlock it first.

**How do I lock or unlock an allocation run?**
Under **Previous Runs** on the fund's **Allocate Account Entries** screen, click the **Lock** or **Unlock** icon and confirm in the popup. Unlock also needs the **I understand** box ticked. Both need update rights on the fund. **Unlock All**, for every run of the fund, is shown only to CapHive support.

**How do I check whether an allocation run is right?**
Click **Check this allocation run** on its row under **Previous Runs**. The **Allocation Run Check** page opens with **Summary**, **Did the run happen correctly?** and **Do the numbers add up?** tabs, and refreshes itself until the result is ready. The result (**Pass**, **Warn** or **Fail**) then shows under the run's status. The check changes nothing.

**How do I free a fund when an allocation run is stuck?**
Click **Mark as crashed** on the run under **Previous Runs**, then run the period again. The icon shows only when the run is unfinished and nothing is running it. If you do nothing, the run stops blocking the fund 12 hours after it was started.

**What permission do I need, and how do I get it?**
Company admins can do everything. Other employees need update rights on the fund (granted on the fund's **Access** tab by a company admin) to create, edit, delete or open a template, and update rights on **every** fund in a group to open, edit, delete or run that group.

### Why use allocation run templates

**Why should I use allocation run templates?**
A quarterly or annual close repeats the same funds, options and order every period. Templates save the fund, formula scope, tags, ratio and statement options once, and a group runs them in a fixed order with one action, so nothing is retyped and the order no longer lives in someone's head. See [Why use templates](#why-use-templates).

**What does a group run give me that running funds one by one does not?**
Every template is checked before anything starts, so a close never half-runs because of a locked period or a missing document. Templates run strictly in order, a failure stops the rest, you can resume from the failed template, and every run is recorded with a link to each fund's allocation run.

**What goes wrong if I keep running closes by hand?**
A feeder can be run before its master fund and pick up stale numbers, a formula tag or statement option can be forgotten, and there is no single record of what was run for the period. You also have to come back and start each fund yourself, because one run must finish before the next can use its numbers.

**Who typically uses allocation run templates?**
Fund accountants and operations staff who run the periodic close across several related funds, especially master-feeder structures. Company admins usually define the groups; employees with update rights on all the funds run them.

**Why should I lock an allocation run?**
Locking protects figures you have reviewed or sent to investors. While a run is locked, no formula run whose dates overlap it can start on that fund, by hand or from a group, so its entries can't be replaced by accident.

### What happens when I …

**What happens when I save a template?**
Only the template record is created; nothing runs and no account entries change. It appears on the **Templates** tab and can be added to groups. The statement document is stored by reference, so deleting that document later blocks runs until you pick another.

**What happens when I click Check templates?**
Nothing runs and nothing is recorded. The pre-flight page checks each template for the period (permission, locked runs, validation rules, statement document, formula tags, date gap) and marks it **Ready**, **Warnings**, **Blocked** or **Already done**. See [The pre-flight check](#the-pre-flight-check).

**What happens when I click Start run?**
The checks run again, a group run is recorded with one item per template (status *pending*, or *reused* for templates already done), and a background job starts. No other group can start for your entity until it finishes, and manual allocation runs on funds it has still to reach are refused.

**What happens to account entries when each template runs?**
A new allocation run is created on the fund for the period. If the template runs formulas, entries those formulas generated earlier for the period are permanently deleted and made again; then fund ratios and investor statements are generated if the template says so. A group run does not ask you to confirm this for each fund, as a manual run does. Entries typed in or imported by hand are kept.

**What happens when I submit an allocation for a period that already has entries?**
A popup asks **Replace the existing account entries?** and shows how many will be deleted, from which formulas, and the last run over those dates. Nothing starts until you tick **I understand** and click **Delete and re-run**. The entries are then made again from today's data, so figures can change. Entries typed in or imported by hand, and those of formulas outside the run, stay.

**What happens when I lock an allocation run?**
The run is marked as locked, and any formula run whose dates overlap it is refused until it is unlocked. No entry is deleted or recalculated, and nobody is notified. Locking does not stop someone editing or deleting an account entry by hand.

**What happens when I unlock an allocation run?**
Every locked run of the fund whose dates overlap it is unlocked, not only the one you clicked; the popup names them. The period can then be run again, which replaces its entries. If locked financial statements cover those dates they go back to Draft, and users tagged FundAccounting get an email and an in-app alert.

**What happens if I leave an allocation run unlocked?**
It is locked for you on the first night after it is 24 hours old, so one to two days after you ran it. Nobody is notified. To run that period again later, click **Unlock** on the run first.

**What happens when I mark an allocation run as crashed?**
Its status becomes "Crashed" with your name and the time, and the fund can be run again straight away. Entries it had already written stay until you run the period again, which replaces them. If the run was only waiting in the queue, it will not start.

**Who is notified when a group run finishes?**
Only the user who started it: an in-app alert with the counts by status and a **View progress** link, and an email titled "Allocation run group … finished successfully" or "… stopped after a failure" (sent to the entity's sandbox addresses when sandbox mode is on). Investors are not notified; statements generated are not emailed by the run.

**What happens when a template fails?**
Its item is marked failed with the reason, every later template is marked **Skipped** and not run, and the group run ends as failed. Templates that already succeeded keep their entries. See [When a template fails](#when-a-template-fails).

**What happens when I run the group again with Resume ticked?**
The latest finished run of the group for exactly the same start and end date is found, and templates that succeeded there are marked **Already done** and reuse that allocation run. Only the failed template and those after it run. If every template already succeeded, the pre-flight tells you to untick Resume.

**What happens when I delete a template or a group?**
Deleting a template removes only its definition; past group run items keep their name and allocation run. Deleting a group removes the group and its template list, but not the templates or its run history. Neither touches any account entries, and neither can be undone.

**What happens if I edit a template while its group is running?**
The job reads the template when that template's turn comes, so edits saved before then are used for this run. If the template is deleted before its turn, its item fails with "The allocation run template was deleted before it could run."

**Can I undo a group run?**
There is no undo button, and allocation runs cannot be deleted from the screen. Correct the cause and run the group again for the same period (untick Resume to re-run every fund): each formula-running template deletes and regenerates its generated entries for the period.

### Troubleshooting and edge cases

**Can I give different periods to different templates in one run?**
No. One start and end date is entered per run and applied to every template.

**Can two groups run at the same time?**
No. One group runs at a time per entity, so two closes can never write entries on the same fund in an undefined order. The **Run** button is disabled with a tooltip while another group is running.

**Does the group lock the runs when it succeeds?**
No. Lock each run yourself on the fund's **Allocate Account Entries** screen once you have reviewed it, which needs update rights on the fund. A run you leave unlocked is locked automatically one to two days after it was made.

**What happens if the server restarts during a run?**
If the background worker hands the job back on shutdown, the run continues: finished templates are skipped and the template that was running is run again with a fresh allocation run. If the worker is killed outright the group can stay at *running* and block new group runs until support marks it failed.

**Why is Delete greyed out on a template?**
It is part of a group. Edit the group and untick the template, or delete the group, then delete the template. Run history is kept either way.

**Why is a template Blocked by a locked allocation run?**
A locked run on that fund overlaps the period, and templates that run formulas cannot overwrite locked periods. Unlock the run on the fund's **Allocate Account Entries** screen if the period really needs re-running, then click **Check again**.

**Why does it say an allocation run on this fund has not finished yet?**
Only one allocation run can be in progress on a fund. The message names the unfinished run, its period and who started it. Wait for it to finish. If it says the run is no longer running, use **Mark as crashed** on it under **Previous Runs**, then start yours again. In a group, the pre-flight shows the same message as **Blocked**.

**Why is my new allocation refused because the run is locked?**
A locked run overlaps the dates you chose, even if its dates are not the same as yours. Click **Unlock** on it under **Previous Runs** if the period really needs to be run again, or choose dates that don't overlap it. A run made a few days ago is locked even if nobody locked it, because runs lock themselves.

**Why can't I see Mark as crashed on a run?**
It is shown only for a run that has not finished and that nothing is working on. While the status says "Running. No other run can start on this fund until it finishes", wait for it. A finished or failed run doesn't block the fund, so it needs no marking.

**Why does the pre-flight say a formula tag no longer exists?**
A tag saved on the template was removed from the entity's formula tag list, so fewer formulas would run than intended. Edit the template to remove or replace the tag, or add the tag back in the entity settings.

**Why did a manual allocation on my fund get refused with "An allocation run group is currently running on this fund"?**
A group run in progress still has a pending or running item for that fund. Wait until the group finishes (watch its progress page); once the fund's template is done, manual runs work again.

**Why does my template show a sample warning?**
**Sample run** is ticked, so only a few folios are computed. It is a warning, not a blocker; edit the template and untick it for a real close.

**A template generates only statements. When does it count as successful?**
When its allocation run finishes without a recorded error. A template that runs formulas succeeds only when its allocation run reaches status **Success**; a run left at *Pending* counts as a failure.

## Related Guides

- [Capital Commitments](capital_commitments_user_guide) — the folios every allocation run computes entries for.
- [Fund Ratios](fund_ratios_user_guide) — what the Generate fund ratios option produces.
- [Fund Ratio Run Templates](fund_ratio_run_templates_user_guide) — the equivalent templates for cross-fund and cross-company ratio runs.
- [Formula Dependencies](formula_dependencies_user_guide) — checking the allocation formulas a template runs.
- [Validation Rule Engine](validation_rule_engine_user_guide) — the rules the pre-flight check evaluates for each fund and period.
- [Account Entries Period Report](account_entries_period_report_user_guide) — reviewing the entries a close produced.
