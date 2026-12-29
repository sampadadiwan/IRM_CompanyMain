# KPI Report Analyst — User Guide

The KPI Report Analyst reads the documents on your portfolio companies' KPI reports and saves the points an analyst should know as tagged notes on each company.

> **Where to find it:** open a portfolio company's stakeholder page → **Misc → Run KPI Report Analyst**; or Company menu (house icon, top right) → [**Agents**](/support_agents) → **KPI Report Analyst** → **Run Now** for every company. Running it needs the Company Admin role.

## 1. What This Agent Does

```mermaid
flowchart LR
  A["KPI report documents"] --> B["Read new files"]
  B --> C["Pick out key points"]
  C --> D["Check each quote<br/>is in the document"]
  D --> E["Tagged notes<br/>on the company"]
```

| Step | What happens |
|---|---|
| Find Documents | Looks at each company's latest KPI reports and picks the files it has not read before |
| Read Documents | Reads each file and picks out risks, customers, hiring, fundraising and other commentary |
| Save Notes | Saves the most important points as notes on the company |
| Save Report | Lists what was read, and any file that could not be read with the reason |

**Example.** A second-quarter board pack says "the renewal remains under discussion" on page 7. The company gets a note titled "Largest customer has not renewed", tagged `ai,customers`, with that quote, the page and a link to the document.

## 2. Files It Can Read

| File | How it is read | Source shown on the note |
|---|---|---|
| PDF, Word, PowerPoint | Page by page | Page |
| Excel | Every sheet, cell comments, text boxes and pictures | Sheet and cell, or the picture |
| Images, scanned pages, pages with a large picture | The AI looks at them | The image, or the page |
| Text, CSV | As they are | The text |
| Password-protected, damaged or over 30 MB | Can't be read | Listed in the run with the reason |

- Very long files are read up to a limit: 80 pages, 30 sheets, and 2,000 rows in each sheet. The run says what was left out.
- Word and PowerPoint pages are counted after conversion to PDF, so a page number can differ slightly from what you see in Word.
- A chart drawn in PowerPoint or Excel itself, beside plenty of text, is not looked at. Its explanation in the text or cells is read.
- Files in a private folder are not read, because notes are visible to more people than the folder is.

## 3. Settings

| Setting | Default | What it controls |
|---|---|---|
| KPI reports to read per company | 2 | How many of the latest KPI reports are checked for new files |
| KPI report tag | Actual | Actual, Budget or IC reports |
| Most notes per KPI report | 8 | The most notes one run writes for one report; the most important are kept |
| Note tags | risk, customers, hiring, fundraising, financials, product, legal, operations | The tags the agent may use. Every note also gets `ai` |

It runs every day at 05:00 Asia/Kolkata. Change this on the agent's **Schedule** tab.

## Frequently Asked Questions

### Navigation and getting there

**Where do I find the KPI Report Analyst?**
For one company, open it from [**Stakeholders → View Stakeholders**](/investors) and choose **Misc → Run KPI Report Analyst**. For every company, open Company menu (house icon, top right) → [**Agents**](/support_agents) and click the **KPI Report Analyst** card. The agents list and its settings are for company admins.

**Where do I read the notes it writes?**
On the portfolio company's page, in its notes, with the rest of your team's notes. Each one has a short title, one to three sentences, the words quoted from the document, and a link to the document and the KPI report. Its date is the KPI report's date, not the day the agent ran.

**How do I find only these notes?**
Search the company's notes, or sort them by **Tags**. Each one has the tag `ai`.

**What permission do I need to run it?**
You need the Company Admin role, and CapHive support must have switched the agent on for your firm. Reading the notes doesn't need that role: anyone in your firm who can open the portfolio company sees them.

### Creating, updating and managing runs and notes

**How do I run it for one portfolio company?**
Open the company's page, choose **Misc → Run KPI Report Analyst** and start the run. A panel shows each step as it finishes: **Find Documents**, **Read Documents**, **Save Notes** and **Save Report**. Only that company's KPI reports are read.

**How do I run it for all portfolio companies at once?**
Open Company menu → [**Agents**](/support_agents) → **KPI Report Analyst** and click **Run Now** on the **General** tab. This bulk run goes through every portfolio company that has a KPI report. It also runs by itself every day at 05:00 Asia/Kolkata unless you change the schedule.

**How do I change or stop the daily run?**
Open the agent from [**Agents**](/support_agents), go to its **Schedule** tab, change the frequency, time or timezone, or untick **Enable scheduled runs for this agent**, and click **Save Schedule**. Your choice is kept if someone runs **Setup All Agents** again. You can still use **Run Now** at any time.

**How do I make it read Budget or IC reports, or older reports?**
Edit the agent. **KPI report tag** chooses Actual, Budget or IC, one at a time, and **KPI reports to read per company** sets how many of the latest reports are checked (2 unless changed). Only reports that have a document count towards that number.

**How do I choose the tags or limit the number of notes?**
Edit the agent. **Note tags** is the list of tags it may use, and **Most notes per KPI report** is the most it writes for one report in a run (8 unless changed). When there are more points than that, the most important are kept, and the run says how many were left out.

**How do I give it more documents to read?**
Add them to the KPI report: open the report, go to its **Documents** tab and add the file, such as a board pack or management commentary. The next run reads it, if the report is among the latest ones the agent checks. Files in a private folder are not read.

**Can I edit or delete a note?**
Yes, like any other note. The agent does not write it again unless the file is replaced.

### Why use the KPI Report Analyst

**Why use it when I already have KPI figures?**
The figures say what changed; the documents say why. The agent picks out risks, customers won or lost, people joining or leaving, fundraising, runway and promises for next period, so nobody has to read every board pack to find them. Each point carries its quote, so you can check it.

**Why can I trust what a note says?**
Every point must come with a quote, and CapHive looks for that quote in the document. If the words aren't there, the point is thrown away. The note names the page or cell and links to the file. It is still written by AI, so read the source before acting on an important point.

**How is it different from the Portfolio Company Agent and the Investor Presentation Analyst?**
The [Portfolio Company Agent](portfolio_company_agent_user_guide) checks that KPI reports arrive and chases late ones. This agent reads the documents on those reports and writes notes. The [Presentation Analyst](presentation_analyst_agent_user_guide) compares presentations over several periods and prepares questions for a board meeting.

**Does it add KPI figures?**
No. KPI values come from the KPI upload. The agent notes the explanation around the figures.

### What happens when I …

**What happens when I run it?**
It finds files on each company's latest KPI reports that it hasn't read, reads them, and saves the important points as notes on the company. Nobody is emailed about the notes, and the portfolio company isn't told. If there is nothing new, it says so and no AI cost is added.

**What happens if I run it twice?**
Files it has already read are skipped, so no note is repeated and no AI cost is added. A replaced file is read again, and only new points are noted.

**What happens if a file can't be read?**
The run shows as **Blocked** and names the file with the reason, for example that it is password-protected. Upload a readable copy and the next run reads it. The other files are still read.

**What happens if there are a lot of new documents?**
One run reads up to 20 documents for each company and says how many are left. The next run carries on with the rest. A very long file is read up to its limit, and the run says which pages, sheets or rows were left out.

**What happens if I cancel a run?**
No more documents are sent to the AI, and documents that were not finished stay unread, so the next run picks them up. Notes saved by earlier runs stay.

**Who can see the notes?**
Everyone in your firm who can open the portfolio company. The company itself never sees them. The same is true of notes your team writes on a portfolio company.

**Who is shown as the author of a note?**
The person who ran the agent. For a scheduled run it is the person who created the KPI report, or a company admin. The last line of every note says the KPI Report Analyst wrote it.

**Are my documents sent outside CapHive?**
Yes. The text, and any pictures or scanned pages, go to the AI provider your firm has set up for this agent. Files in a private folder are never sent. To stop it for a company's file, keep that file in a private folder; to stop it altogether, switch the agent off.

**Do the notes change the company's last interaction date?**
No. Nobody spoke to the company, so the date stays as it is.

**Are these notes included in the Note Summarizer's summary?**
Yes, when your firm uses the Note Summarizer. The notes carry the KPI report's date, so they fall in that period's summary.

### Troubleshooting and edge cases

**Why are there no notes for a company?**
Either there were no new files, or nothing in them was worth a note. If the company fills in its own KPI report, the files are read only after it submits. Open the run in **Execution History** to see which.

**Why is Run KPI Report Analyst greyed out?**
CapHive support hasn't switched the agent on for your firm; hovering over the menu item says so. Contact support to enable it. If the run starts but stops at once with a message that the agent is switched off, a company admin has disabled it on its settings page.

**Why was a document skipped?**
Usually it was read before, is in a private folder, is a template, or sits on a KPI report that isn't one of the latest ones with the right tag. A report the portfolio company is still filling in is also left until it submits. Replace the file, move it, or raise **KPI reports to read per company**.

**Why does a note say "please check it against the document"?**
The point came from an image or a scanned page. CapHive can check a quote against text, but not against a picture, so open the document and compare.

**Why does the agent say the AI model can't look at images?**
The model chosen for this agent only reads text, so pictures and scanned pages are reported as not read. Edit the agent and pick an **AI Model** that can read images and PDFs, then run it again. Text files, and pages with normal text, are read either way.

**The run says the AI could not finish reading a file. What should I do?**
Nothing at first: the file stays unread and the next run tries it again. If it keeps happening, check that your firm's AI key is valid and has credit on [**AI Provider Keys**](/support_agents/llm_keys), or choose another **AI Model** for the agent.

## Related Guides

- [Support Agents](../support_agents_user_guide) — setup, AI keys, schedules and run history for every agent.
- [KPI Upload](../kpi_upload_user_guide) — adding KPI reports and their documents.
- [Presentation Analyst Agent](presentation_analyst_agent_user_guide) — compares presentations across periods and prepares board questions.
- [Portfolio Company Agent](portfolio_company_agent_user_guide) — checks that KPI reports arrive on time.
- [Note Summarizer Agent](note_summarizer_agent_user_guide) — summarises a period's notes.
