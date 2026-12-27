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

## FAQ

**Who can see the notes?**
Everyone in your firm who can open the portfolio company. The company itself never sees them. The same is true of notes your team writes on a portfolio company.

**Who is shown as the author of a note?**
The person who ran the agent. For a scheduled run it is the person who created the KPI report, or a company admin. The last line of every note says the KPI Report Analyst wrote it.

**What happens if a file can't be read?**
The run shows as **Blocked** and names the file with the reason, for example that it is password-protected. Upload a readable copy and the next run reads it. The other files are still read.

**What happens if I run it twice?**
Files it has already read are skipped, so no note is repeated and no AI cost is added. A replaced file is read again, and only new points are noted.

**Why does a note say "please check it against the document"?**
The point came from an image or a scanned page. CapHive can check a quote against text, but not against a picture, so open the document and compare.

**Why are there no notes for a company?**
Either there were no new files, or nothing in them was worth a note. If the company fills in its own KPI report, the files are read only after it submits. Open the run in **Execution History** to see which.

**Do the notes change the company's last interaction date?**
No. Nobody spoke to the company, so the date stays as it is.

**Does it add KPI figures?**
No. KPI values come from the KPI upload. The agent notes the explanation around the figures.

**How do I find only these notes?**
Search the company's notes, or sort them by **Tags**. Each one has the tag `ai`.

**Are these notes included in the Note Summarizer's summary?**
Yes, when your firm uses the Note Summarizer. The notes carry the KPI report's date, so they fall in that period's summary.

**Can I edit or delete a note?**
Yes, like any other note. The agent does not write it again unless the file is replaced.

## Related Guides

- [Support Agents](../support_agents_user_guide) — setup, AI keys, schedules and run history for every agent.
- [KPI Upload](../kpi_upload_user_guide) — adding KPI reports and their documents.
- [Portfolio Company Agent](portfolio_company_agent_user_guide) — checks that KPI reports arrive on time.
- [Note Summarizer Agent](note_summarizer_agent_user_guide) — summarises a period's notes.
