# CP/CS Extraction Agent — User Guide

The CP/CS Extraction agent reads an investment agreement, such as an SHA or SSA, and lists every condition that must be met before closing (conditions precedent, CP) and after closing (conditions subsequent, CS), so your team can review, assign and track them.

> **Where to find it:** open a portfolio investment → **Actions → Run CP/CS Agent**; results are on its **CP/CS Extraction** tab. Settings are under Company menu (house icon, top right) → [**Agents**](/support_agents) → **CP/CS Extraction**. Running it needs the Company Admin role. CapHive support switches on both this agent and the Side Letter Obligations agent, which shares the review screens.

## What it does

| Term | Meaning | Example |
|---|---|---|
| Condition precedent (CP) | Must be done before the deal closes | The company obtains board approval for the share issue |
| Condition subsequent (CS) | Must be done after the deal closes | The company files the allotment return within 30 days of closing |
| Obligation | One CP or CS, with the clause it came from, an owner and a due date | "File allotment return", clause 5.2, Legal, due May 30 |

```mermaid
flowchart LR
  A["Tagged agreement<br/>on the investment"] --> B["Run CP/CS Agent"]
  B --> C["Obligations saved as<br/>Pending review"]
  C --> D{"Your review"}
  D -->|Approve| E["Task, reminders,<br/>fulfilment history"]
  D -->|Reject| F["Not tracked"]
```

The agent picks up closing conditions only. It leaves out ongoing duties such as reporting, information rights, covenants and transfer restrictions. A condition it cannot tie to a clause in the document is dropped, not shown.

## Setting it up

1. Ask CapHive support to switch on the CP/CS Extraction and Side Letter Obligations agents for your company.
2. On the [**Agents**](/support_agents) page click **Setup All Agents → Run Setup**, and add an AI provider key under [**LLM Keys**](/support_agents/llm_keys).
3. Open **CP/CS Extraction**, click **Edit** and fill in the settings below.

| Setting | Default | What it controls |
|---|---|---|
| **Investment document tag** | Blank | The tag that marks the agreements to read, for example `SHA`. Separate several with commas: `SHA,SSA`. Capitals do not matter |
| **Default reminder lead time (days)** | 7 | How many days before the due date the first reminder goes out |
| **Overdue escalation cadence (days)** | 3 | How often an overdue item is raised again |
| **Notify tag** | Blank | The employee tag of the team that gets alerts for items with no named owner, and overdue alerts. Company admins get them when it is blank |

## Day-to-day flow

1. **Tag the agreement.** Upload it to the portfolio investment and give it the tag set in **Investment document tag**.
2. **Run.** On the portfolio investment click **Actions → Run CP/CS Agent**. Enter the **Estimated Closing Date (optional)** if you know it, so that terms like "30 days after closing" become real dates. Click **Run Agent**.
3. **Review.** Open the **CP/CS Extraction** tab. Check each item against its clause, click **Edit** to set the owner and due date, then **Approve** or **Reject**.
4. **Track.** An approved item with a date becomes a task. An item that waits for an event shows **Armed** until you click **Fire**.
5. **Complete.** Completing the task records the fulfilment.

**Example.** An SSA tagged `SSA` says "within 30 days of the Closing Date, the Company shall file the return of allotment". You run the agent with a closing date of April 30, 2027. The tab shows a CS item with its clause, due May 30, 2027. You set Legal as the owner and approve it. A task is created, Legal is reminded on May 23, and completing the task marks the item fulfilled.

## The Obligation Matrix

The [**Obligation Matrix**](/side_letter_obligations) lists the obligations of every investment in one table. Open it from the agent's **Obligation Matrix** tab → **Open Obligation Matrix**. It is shared with side letters: the **Legal Category** column shows **CP**, **CS** or **SLO** (a side letter obligation). Filter by fund, type, owner team, review status, legal category, due dates or stakeholder.

## Frequently Asked Questions

### Navigation and getting there

**Where do I run the CP/CS agent?**
Open the portfolio investment and click **Actions → Run CP/CS Agent**. The same action is in the three-dot menu of a document that belongs to a portfolio investment. To cover every investment at once, open Company menu (house icon, top right) → [**Agents**](/support_agents) → **CP/CS Extraction** and click **Run Now**.

**Where do I see the conditions the agent found?**
On the portfolio investment's **CP/CS Extraction** tab, which shows the last run and a table of that investment's obligations. For all investments together, open the agent's **Obligation Matrix** tab and click **Open Obligation Matrix**.

**Why is there no CP/CS Extraction tab on my portfolio investment?**
The tab appears only after the agent has run on that investment, or once it has an obligation. It is never shown on a snapshot. Click **Actions → Run CP/CS Agent** to start the first run.

**Can I run it from the portfolio company's page?**
No. The agent works on one portfolio investment at a time, so open the investment, or use **Run Now** on the agent's page for all of them.

**Who can use the CP/CS agent and its results?**
Company admins run it and add, edit, approve, reject, fire or waive obligations. Employees can view them. Investors and advisors never see them.

### Creating, updating and managing CP/CS obligations

**How do I tell the agent which document to read?**
Open the agent, click **Edit** and set **Investment document tag**, for example `SHA` or `SHA,SSA`. Then put that tag on the agreement among the portfolio investment's documents. Capitals do not matter.

**How do I extract CPs and CSs from an agreement?**
Tag the agreement, open the portfolio investment, click **Actions → Run CP/CS Agent**, enter the **Estimated Closing Date (optional)** and click **Run Agent**. The page reopens on the **CP/CS Extraction** tab, where new items wait as **Pending review**.

**What is the Estimated Closing Date for?**
Agreements often say "30 days after closing" instead of giving a date. The agent uses the date you enter to work out those due dates. Without it, such items can arrive with no due date, and you add one before approving.

**How do I approve or reject a condition?**
On the **CP/CS Extraction** tab or in the matrix, open the item and check its clause. Click **Edit** to set an owner and a due date, save, then click **Approve** or **Reject**. An owner (a user or a team) is required before approval.

**How do I add a condition the agent missed?**
Click **Add Obligation** on the **CP/CS Extraction** tab. The investment and the CP category are filled in for you; change the category to CS if needed, complete the form and click **Save obligation**. The item then waits for review like the others.

**How do I record that a condition has been met?**
Complete its task. You can also open the obligation, go to **Fulfillment History** and use **Record fulfillment**: enter the date, how it was fulfilled and the period, then click **Record**.

**How do I stop tracking a condition that no longer applies?**
Click **Reject** if it is still pending, or **Waive** if it is already approved. **Revert** brings a waived item back. There is no delete button.

**How do I change when reminders go out?**
**Default reminder lead time (days)** and **Overdue escalation cadence (days)** on the agent's **Edit** page set the timing for all items. A single item's **Reminder lead time (days)** can be changed while it is pending. The time of the daily alert run is on the **Schedule** tab.

### Why use the CP/CS agent

**Why use the CP/CS agent instead of a closing checklist in a spreadsheet?**
Each condition stays linked to the investment and to the clause it came from, has an owner and a due date, and becomes a task with reminders. Your team sees what still blocks closing, and what is due after it, without keeping a separate list up to date.

**What is the difference between this agent and the Side Letter Obligations agent?**
This agent reads investment agreements on portfolio investments and lists closing conditions. The [Side Letter Obligations agent](side_letter_obligation_agent_user_guide) reads side letters on investor commitments and lists what you promised that investor. Both use the same review steps and the same Obligation Matrix.

**Who typically uses it?**
Deal and legal teams review the conditions, finance and operations complete the tasks, and a company admin runs the agent and keeps its settings.

### What happens when I …

**What happens when I click Run Agent?**
The agent finds the newest document on the investment with your tag, sends it to the AI, and saves the conditions as **Pending review**. No task is created and nobody is alerted until an item is approved.

**What happens when I approve a condition?**
A one-off item with a due date becomes a task straight away. A repeating item gets a schedule, and its tasks are created overnight. An item that waits for an event becomes **Armed**, with no task until you click **Fire** and enter a deadline.

**What happens when I run the agent again on the same investment?**
Pending items are refreshed. Approved items are never overwritten: if the clause changed, a new pending item marked **Changed on re-extraction** appears beside the approved one. Rejected items do not come back.

**What happens when I click Run Now on the agent's page?**
It runs for every portfolio investment that has a document with your tag. When it ends, open the agent's **Obligation Matrix** tab to review what was found.

**What happens when I waive a condition?**
Its open tasks are removed and its alerts stop. Completed tasks and the fulfilment history stay. **Revert** makes it active again.

**Who gets reminders, and when?**
The owner gets an email and an in-app notification before the due date, on the day, and again while the item is overdue. Items with no named owner, and overdue items, also go to the **Notify tag** team, or to company admins if no tag is set. Each person gets one message covering all their items.

**Does the daily schedule read new agreements?**
No. The daily run (07:00 Asia/Kolkata by default) only sends reminders. To read a new agreement, use **Run CP/CS Agent** on the investment or **Run Now** on the agent's page.

### Troubleshooting and edge cases

**The run says "No matching document found". What do I check?**
Check that **Investment document tag** is filled in on the agent, that the agreement carries that tag, and that it is attached to this portfolio investment and not to the fund or the portfolio company. Then run the agent again.

**I tagged both an SHA and an SSA but only one was read. Why?**
A run on an investment reads only the newest document that matches your tags. Run the agent on the first agreement before you upload the second, or use **Add Obligation** for conditions in the other document.

**The tab says I do not have access to the obligations. Why?**
The review screens are shared with the Side Letter Obligations agent, which is not switched on for your company. Ask CapHive support to enable it. The conditions already extracted will then appear.

**Why did I approve a condition but get no task?**
If it shows **Armed**, it waits for an event: click **Fire** and enter the deadline. If it repeats, the task is created overnight. A one-off item approved without a due date gets no task, so set **Next due date** before you approve.

**A clause I expected is not in the list. Why?**
The agent lists closing conditions only. It leaves out reporting, information rights, covenants and transfer restrictions, and drops anything it cannot tie to a clause. Use **Add Obligation** to track such an item yourself.

**Why can't I edit an approved condition?**
**Edit** is offered only while an item is pending review, so that what was approved does not change quietly. To correct it, **Waive** the item and add a new one with **Add Obligation**.

## Related Guides

- [Side Letter Obligations Agent](side_letter_obligation_agent_user_guide) — the agent for side letters, with the same review steps and matrix.
- [Portfolio Investments](../portfolio_investments_user_guide) — the investment page where you run this agent.
- [Document Management](../document_management_user_guide) — uploading and tagging the agreements.
- [Tasks](../tasks_user_guide) — completing the tasks that approved conditions create.
- [Support Agents](../support_agents_user_guide) — setup, schedules and run history shared by all agents.
- [LLM Configuration](../llm_configuration_guide) — the AI provider key and model.
