# Jarvis (Voice Questions) — Admin Guide

Jarvis lets a fund manager ask a question out loud on any page (press **Alt+J**) ("Who is late on Call 4?", or on a call's own page "who hasn't paid on this call?"), or type it, and hear the answer while the matching table, comparison, chart or headline figures appear on screen. Every lookup runs as the person asking, read-only, so Jarvis never shows more than that person could already open. This guide is for CapHive support and super admins who switch Jarvis on for a firm and set its allowances. Jarvis is a staging spike for now: it is off for every firm until CapHive switches it on.

> **Where to find it:** Switching on and allowances are in the CapHive Admin panel: [**Admin → Entities**](/admin/entities) → the firm → **Edit**. The switch is the **Enable jarvis** tick in Permissions; the four limits are under Entity settings. Only CapHive super admins and support users can open the Admin panel, and only a **super admin** can change the limits. The firm's people use Jarvis from the **Jarvis** card on the dashboard, or by pressing **Alt+J** on any page. Company admins of a firm with Jarvis on also find **Jarvis house rules** and **Jarvis activity** in the Settings menu.

## Switching Jarvis on for a firm

1. Open [**Admin → Entities**](/admin/entities), pick the firm and click **Edit**.
2. Under Permissions, tick **Enable jarvis**, and make sure the firm's AI integration (MCP) is on too. Save.
3. In the same form's Entity settings, add the firm's own **Gemini API key** and the roles allowed to use AI clients. CapHive's own key is never used.
4. Ask the firm's GP user to open the dashboard: the **Jarvis** card appears for them, and on every other page **Alt+J** opens it (there is no button on the page). Investors and users who are not GP users never see it.

Switching Jarvis on records a security event and alerts the firm's admins by email and bell, so it cannot be done quietly. Switching it off records nothing and takes effect at the next lookup: a session already open is refused on its next call.

## Letting Jarvis answer but not change anything

Jarvis only answers questions until CapHive switches changes on for your firm. A **super admin** opens [**Admin → Entities**](/admin/entities) → the firm → **Edit** → **AI & Jarvis** and switches **Jarvis changes allowed** on. It is off by default.

| With it off | What happens |
|---|---|
| Questions | Answered as before |
| Plans, distribution changes, Outbox reminders | Jarvis doesn't offer them and says it can only look things up |
| A card already on screen | Approving it is refused: "Jarvis can't make changes for you." |
| A plan that is running | It stops before its next step. Steps already done stay |
| Reminders already in the Outbox | They stay there. A person can still approve or discard them |

The switch is for the whole firm; there is none per fund. Each change of it is recorded as a security event.

## Setting a firm's allowances

Four limits sit in Entity settings. Leave a box blank to use the default shown in grey.

| Limit | Default | Allowed range |
|---|---|---|
| Jarvis sessions per day (per user) | 100 | 1 or more |
| Jarvis lookups per session | 150 | 1 or more |
| Jarvis lookups per minute | 30 | 1 to 120 |
| Jarvis retention days | 90 | 30 to 3650 |

A change applies from the next session; a session already open keeps the limits it started with. A support user who is not a super admin can save the rest of the form but is told "Only super admins can change Jarvis limits." if a Jarvis value differs. Every change is recorded in the audit trail with who made it.

## Comparisons, charts and headline figures

Ask "Compare revenue for the three companies, March against June". Jarvis reads the figures, then draws a table with one column per period and a **Change** and **%** column (for example Saffron Foods 42.0 to 47.5, +5.5, +13.1%). Ask for "the revenue trend" and a line chart appears beside it; ask "how much is outstanding and how many are late" and up to four tiles appear above. Every figure on screen comes from what Jarvis looked up, never from what it said. A new question clears the tiles and chart; the earlier table moves into a short history below.

## Typing and silence

Under the talk button is a **Type a question** box: it is one line, **Enter** sends, at most 2,000 characters. Space typed there is a space; it does not open the microphone. The **Speak answers** switch turns Jarvis's voice off for the sitting: it still answers in captions and on screen. Typed turns are recorded as typed.

## Typed mode and the front door

Each firm chooses what the assistant icon (and the **S** key) opens, under [**Admin → Entities**](/admin/entities) → the firm → Edit → Entity settings → **Jarvis front door** (super admins only):

| Front door | The icon opens | Use it when |
|---|---|---|
| Support Assistant (default) | The existing Support Assistant chat window | Nothing changes for the firm |
| Both | The Support Assistant window, and Jarvis stays on the dashboard card and Alt+J | Trying Jarvis next to the old window |
| Jarvis | The Jarvis panel in **typed mode**, with the text box ready. An **Earlier conversations** link opens the old window for past transcripts and PDFs | The firm has moved over |

Jarvis must be switched on for the firm first ("Jarvis must be switched on for this firm first."). A user Jarvis refuses (an investor, or CapHive support using "Login as") keeps the Support Assistant window whatever the door says. A firm can also turn its **voice** switch off; typed questions then work with no Gemini key, and a simple lookup or how-to question is answered by the quick profile on a small model (no code tools, up to 10 lookups, 60 seconds), shown as the same answer card.

## Why questions about a fund

Ask "why was Vridhi called two crore?", "why did IRR go up?", "why hasn't the notice gone out?" or "what's left to do on Call 5?". Jarvis looks up the working CapHive keeps and says the reason straight away. It covers fund ratios, call amounts, notices, distribution payments, an investor's balance, and what is left on a call or a distribution. If the records give no reason, Jarvis says so. The **Dig deeper** card still appears if you want a longer answer.

## Deep answers (why questions)

Jarvis sorts each typed or spoken question on the server: a **lookup** ("who is late on Call 4?"), a **how-to** ("how do I reissue a call notice?") or a **why / looks wrong** ("why is Kotak's fee different?"). A lookup is answered at once. A how-to shows a **guide card** with the matching steps and an **Open the guide ›** link. A why question shows an **offer card**: Jarvis says it is worth checking properly and waits.

1. Click **Dig deeper** (or say yes). Nothing starts before that, and the offer lapses after 2 minutes. **Not now** dismisses it.
2. A progress card follows the work, one label at a time, with elapsed time and **Cancel**. Jarvis reads only: records as you, the guides, and CapHive's own logic. It uses Gemini 3.8 Flash on the firm's own Gemini key unless a company admin picks another model in **Settings › Jarvis house rules › Model for deep answers**.
3. If it finishes within 30 seconds, the **answer card** appears and a short Spoken summary (at most 3 sentences, at most 2 figures) is read out. Otherwise Jarvis says "This needs longer" and the answer waits under **Ready answers**.

The card shows headline tiles, the **Key points** (each tied to something Jarvis actually read), **Key figures** (each marked verified when it matches a looked-up value), a **verdict** for the four built-in checklists (notice not received, remittance status or amount, fee looks wrong, allocation run looks wrong), and the **Full answer**. A point the check could not support sits under **Could not check** and is never read out or lit.

## Reviews

Say "Review Call 4" (or type it). Jarvis finds the call, says the review has started, and a few seconds later a **Review** card appears with what the call looks like today: who has paid nothing, whose payment is recorded but not yet verified, who paid less than called, whose call notice has not been sent, and anything odd in a percentage or a fee. Reviews are for capital calls and capital distributions (see "Reviewing a distribution" below).

Example: "Review Call 4 of Fund II", due 10 days ago. The card says in the Payments section that 1 of 4 investors has paid nothing, with the amount still due and the investor's name; that payment is recorded but not verified for 1 investor; and, in Notices, that the call notice has not been sent to 1 of 4 investors. The card opens with a one-line verdict and key numbers (Called ₹50.00 L, Collected ₹25.00 L, Due date), then **Needs you**: each problem ranked High, Medium or Low, who has to act (the fund team, the investor or the portfolio company) and a button to the screen where it is fixed. Below that come tables with a Comment column (six rows, then **See all** opens the whole review on its own page), trends, **Going well**, **Data issues**, **What changed since your last review**, **Questions to ask** and, folded, **For information** and the **Written review** with the facts under each finding. Nothing is sent or changed by a review.

How it stays honest: CapHive reads the call and every investor's remittance as you, works out all the totals and counts itself, and only then asks the firm's Gemini 3.8 Flash model to write the review from those facts. A finding whose figure does not match the facts it cites is shown with **Not checked** and is never read out. A review reports observations, issues, questions and operational next steps; it never recommends an investment decision. A review uses one of the firm's daily deep answers and needs the firm's Gemini key (no other model is used, even if the firm picked one for deep answers).

**How do I get a review as a PDF?**
Press **Download PDF** on the review card. The file has every table row, nothing folded and no buttons, so it can be printed or sent to a colleague as it is.

**Why do some figures on the review show "—" with "Unit looks wrong — not quoted"?**
The company reported the figure under a unit that makes it implausibly large (for example a rupee amount typed under "crores"), so the review does not quote it. Percentage changes still show, because both periods carry the same slip. Correct the unit on the company's KPI report.

**What does "What changed since your last review" compare?**
Your own previous review of the same record. It lists problems that are new, problems that are gone and key numbers that moved, for example "Collected: ₹0 → ₹45.00 L". The first review of a record says there is nothing to compare yet.

**Can my firm change what a review flags?**
Yes, with a review template. In [**Settings → Jarvis house rules**](/jarvis_house_rules/edit), under **Review templates**, pick the kind of review and write your rules in plain words, for example "Flag a KYC 90 days before it expires" or "Leave out the Notices section". **Check template** shows what Jarvis understood: what it will apply, what it will leave out, wording-only lines and what it can't do, with the reason. Nothing changes until a company admin presses **Apply template**, and **Reset to defaults** removes it. A template moves cut-offs and hides parts of the review; it never adds a figure, and Jarvis still never recommends an investment decision. The review's "How I know" names the template version it used.

### Reviewing a distribution

Say "Review Distribution 3". The Review card has four sections: **Where the distribution stands** (is it approved, the step it waits on), **Amounts and totals** (gross, net, carry and fee side by side, and whether the distribution's totals match its payments added up), **Payments** (payments not marked completed and how much net is still to be paid, investors with a commitment but no payment, payments that differ from the investor's percentage share) and **Notices and units** (notices not sent, completed payments with no units redeemed).

Example: "Distribution 3" of Fund II, dated 10 days ago and approved, has 4 payments. The card says 2 of 4 payments are not marked completed, with the net still to be marked paid and the names; that the distribution notice has not been sent to 1 of 4 investors; and, in Amounts and totals, that gross is higher than net by the amount taken off between them. Gross and net are always shown separately, never added together. Nothing is marked paid, sent or changed by a review.

**Why does the review say the distribution is not approved when the payments exist?**
Payments are created when the distribution is made, but Mark Payments Completed and Send Payment Notifications wait for approval (except for a recorded-only, imported distribution). The review says so once, as a high finding when the distribution date has passed, and then lists the notices and payments as lower-priority because nothing can go out yet.

**What does "differs from the investor's percentage share" mean?**
Each payment stores the investor's percentage. The review works out the typical gross for one percentage across the payments and flags any payment whose gross is more than half a percent away from that. It then reads that payment's stored working (for example "generated by the distribution" or "edited by hand after the payment was made") so you can ask the right question. Upload distributions are not checked this way because each amount came from the file.

**Why are some investors listed as having no payment?**
They have a commitment in the fund that was created before the distribution, but no payment row. The review gives the app's own reason for the first few (for example the payment upload had failed rows, or the folio has no exchange rate on that date). Commitments added after the distribution was made are not listed, since the distribution could not pay them.

**Why does the review say "Only 100 of 700 payments were read"?**
A review reads at most 500 payments. When there are more, it says how many it read and does not reconcile totals over a partial list.
### Reviewing an investor (LP)

Say "Review Arora Holdings" or "I'm meeting Arora Holdings, prepare me". Jarvis finds the investor, says the review has started, and a **Review** card appears covering that investor across every fund you can see: where each commitment stands (committed, called, collected, uncalled, distributed, one set per fund currency), which calls they are late on and by how many days, whether they are late on more than one call, payments recorded but not verified, call notices not sent, distributions paid and pending, KYC expired or expiring within 60 days, folios with no KYC, onboarding not finished, and folios held in a different currency from their fund.

Example: Arora Holdings has Call 4 due 40 days ago and Call 5 due 10 days ago unpaid, and paid Call 3 ten days late. The card says "2 of 4 remittances are past their due date with a balance owed; the longest is 40 days late", that the investor is late on 3 calls, that one KYC expired 20 days ago and that one distribution is pending past its payment date, each finding with the figures it rests on.

**Why does the review say "Overdue" for some calls and "Pending" for others when all are past due?**
A remittance only shows the status Overdue once the fund team has verified it. A call that is past due with money still owed is counted as late in the review whatever its status word says, so unpaid and paid-but-unverified remittances are included.

**Why are the amounts split by currency and never added up?**
Each fund has its own currency, and a folio can be held in a different one. CapHive quotes every total in the fund's currency, one set per currency, and shows a folio's own currency beside it when it differs, so a total never mixes rupees and dollars.

**What does the investor review not show about KYC?**
Only statuses and dates: verified or not, expiry, and which folios have no KYC linked. PAN, bank and address details never appear in a review.

**Why did the review say it could not read the remittances?**
The lookup of the investor's remittances failed, so the review says so instead of reporting the investor as clean. Ask again in a moment.
### Who is blocking the close? (investor onboarding review)
Say "Who is blocking the close of Fund II?" or "Review the onboarding of Fund II". The card lists, for the fund's investors: commitments whose onboarding is not finished and for how many days, commitments with no KYC linked, KYCs waiting for the investor and KYCs waiting for you, AML results that are not cleared, KYCs that have expired or expire within 60 days, commitment documents out for e-signature and not yet signed, or whose e-signature request failed and was never replaced (read from the commitment's documents), investors who have not submitted their KYC 14 days after the link was sent, and the investors with more than one of these open.
Example: Fund II has six investors. The card says 3 of 6 commitments have not completed onboarding, the longest for 45 days; 1 commitment has no KYC linked; 1 KYC is submitted and waiting for the fund to verify; 1 KYC has an AML result that is not cleared; and 3 investors have more than one thing outstanding, with their names. Nothing is verified, sent or changed by the review.
**Why does it say "the fund has to act" for one KYC and "the investor has to act" for another?**
A KYC the investor has submitted is waiting for someone on your team to verify it. A KYC whose link was sent but never submitted is waiting for the investor.
**What counts as stuck?**
A KYC link sent, or a form saved but not submitted, more than 14 days ago. The card says how many of those investors have already had a reminder; if all of them have, a call is likely needed.
**Why is a commitment listed when its KYC is verified?**
Onboarding is complete only when the commitment is marked onboarding completed; if your fund never ticks that field, the card says so instead of listing every investor as late, and judges readiness from KYC, AML and signatures. A commitment can still be waiting for documents to be e-signed or have a KYC that has expired.
### Reviewing a fund
Say "Review Fund II". The **Review** card has five sections: Capital position, Performance, Calls and collections, Portfolio and Deadlines. It shows what a table would not: what is committed, called, collected and still uncalled; which of TVPI, DPI, RVPI, XIRR and MOIC moved since the previous quarter-end and what moved them (tracking-currency and gross or net variants are listed apart, never as the main figure); which are missing and why; which LPs are past the due date on approved calls and what each still owes, apart from payments waiting to be verified, and which calls are past it without approval; positions written off, held at zero value or valued below cost; and the deadlines that are overdue or close.
Example: "Review Fund II" (committed 10 crore, called 6 crore, collected 5.5 crore). The card says that TVPI moved down 0.15x since the previous quarter-end, with the main cause named; that DPI, RVPI and MOIC are not stored, with the reason; that 1 LP, Arora Holdings, is 10 days past the due date on an approved call and still owes 45 lakh; that distributions are shown as gross declared, net paid and declared but unpaid; and that 1 position is written off. Each finding lists the facts it comes from. Nothing is sent or changed.
**Why does the review of a feeder fund say not to add it to its master?**
A feeder invests through its master fund, so the same capital shows in both. The review names the other fund so the two are never added together. Ratios are never averaged across funds either: a review covers one fund.
**Why does "called" in the review differ from the fund's called figure?**
The review counts only approved calls. The fund's own counter also includes the remittances of calls still in draft. A fund called above its commitment is flagged high, but recallable or recycled distributions that are called again can explain it, so the flag asks you to check rather than concludes.
**Why is "distributed" shown three ways?**
The fund's counter is gross and includes payments not yet made. The review shows it as gross declared, next to the net paid (completed payments of approved distributions) and what is declared but not yet paid.
**Why is a payment waiting to be verified not a default?**
The fund has recorded the money but not yet verified it. The review lists that apart and lower than LPs who have not paid.
**Why does a feeder fund's review say its exposure is through the master?**
A feeder holds units of its master fund, not the companies, so its own portfolio is empty and the review points to the master.
**Why does the review say "Only 2 of 3 positions were read"?**
The review reads a fixed number of positions. When the fund has more, it says how many it read and gives no holding totals, because a total of part of the portfolio would look like the whole.
**Why can't Jarvis review a snapshot fund?**
A snapshot is a point-in-time copy of a fund, not the live fund. Ask for the live fund by name; Jarvis answers "I can't find that fund in your account." for a snapshot.
**Why does the review say an IRR "is not defined" and not zero?**
The fund's cash flows all run one way, so no rate exists. It is not a 0% return. Missing ratios come with the reason CapHive gives on the Ratios tab.
### Comparing KPIs across portfolio companies
Say "Compare revenue across my portfolio" or "How is revenue growing across Fund II's companies?". Jarvis starts a **KPI comparison** review. It compares only the firm's standard KPI name (Revenue, EBITDA, Gross margin unless you name others), only actuals, only one reporting period (the one most companies use) and only one unit and currency, so lakhs are never ranked against crores. The card says who grew and who fell on the previous quarter and on the same quarter last year, who has not reported the newest period (and how many periods behind), who is more than 10 percent off budget, who is red or amber on the firm's own threshold, and who was left out and why.
Example: Acme, Bolt, Cobalt and Delta report quarterly Revenue in crores. The newest quarter ends 30 September 2026. The card says 2 of 3 companies grew on the previous quarter (Acme up 20.0 percent, latest 120.0); Bolt is down 30.0 percent and 30.0 percent below its budget of 200.0; and Delta last reported 31 March 2026, 2 quarters behind. A fourth line says which companies were left out (for example "Eon reports Revenue in INR lakhs, not INR crores").
**Why did a company not appear in the ranking?**
Only companies that reported the newest period are ranked, in the same period type, unit and currency as most companies. A company that reported an older period appears under "Who has not reported"; one that reports yearly, in another unit or not at all appears under "What could not be compared" with the reason. Nothing is converted.
**Why does a margin say "percentage points"?**
A margin of 40 percent that becomes 45 percent rose by 5.0 percentage points, not by 12.5 percent. For percentage KPIs the review reports the difference in points.
**Does it use the change shown on the KPI screen?**
No. The stored change reads 0 when there is no earlier period. The review works out each change from the reported figures and says nothing for a company with no earlier period in the same unit.
**Why does a loss-to-profit swing have no percent?**
A company that went from a loss of 10 to a profit of 5 did not grow "150 percent": a percent across zero means nothing. The review says the company turned to a profit (or a loss) and gives both figures as sizes, without a percent. The same happens for a move of 10 times or more inside one company, which is far more likely a lakhs-for-crores typing error than real growth; those companies are named but not ranked.
**Why does the card say it cannot tell whether a fall is bad?**
A fall in revenue is bad and a fall in debt is good. The review takes the direction from the firm's own rule for the KPI (higher or lower is better). Where no rule is set it says so, and a fall is shown as medium at most instead of assuming that higher is better.
**Does it count figures still waiting for approval, or a quarter the system added up?**
No. Only approved figures count, one per company and date; if two of a company's own KPIs map to the same standard name, the review flags the duplicate. A quarter or year that the system built from the months is not a reported figure and is set aside, and said so.
**What does "never reported" mean, and why are some companies missing?**
A company with no approved figure for the KPI at all is named as never having reported, in red. Companies the fund has fully exited, written off or converted are not compared, and the card lists them. "Late" is measured against the newest period any company reported (never a date after today), with a few days of tolerance, and the card says when even that newest period is overdue.
**Can I compare a fund's companies only?**
Yes: name the fund ("across Fund II"). Jarvis then compares the companies the fund holds that you are allowed to see. With no fund it compares every portfolio company you can see.
### Notes and summaries
After you have asked a few questions, say "Write a note on the KPI performance for investors" or "Summarise this for the IC". Jarvis starts a **Note** card that appears a minute or so later. It is written only from the answers already looked up in this conversation (the card says which ones and when each was read), never sent anywhere, and marked **Draft - check before sending**. The card has a title, a few short paragraphs, a "Data as of" line, and **Copy** and **Print** buttons. If you have not asked anything yet, Jarvis says to ask the questions first.
Example: you asked for Revenue by company for 31 Mar and 30 Jun 2026, then "write a note on KPI performance for investors". The note says that Revenue at Aurora Labs fell 25.0% from 20.0 crores to 15.0 crores, compares only periods of the same kind (quarter with quarter), leaves budgets out, and its "Data as of" line is the date of the figures themselves (for example the 30 June 2026 period), not today. The same request for "internal" also names the company that has not reported and how many days behind it is. An investor note covers one fund only and carries no internal chasing and no other investor's name or amount.
### Reviewing a fund's portfolio or one company
Say "Review the portfolio of Fund II" or "Review Acme Robotics". The card lists what to look at, not a table: a company that is too large a share of the fund, written-off and exited-at-a-loss companies, holdings worth less than was invested, and companies with no valuation or none in the last six months. For one company it also shows each fund's position in that fund's own currency, how old the latest valuation is and whether it moved sharply, interest not received on debt, and overdue or red KPI reports.
Example: "Review the portfolio of Fund II" where Acme Robotics is 60,000,000 of 92,000,000 held. The card says Acme Robotics is 65.2% of the portfolio's fair market value (high), that Bolt Foods is priced by a valuation 200 days old and carries 21.7% of the value, and that Fern Labs (cost 8,000,000) has no valuation and is carried at zero, said once.
**Is "65.2%" a share of the fund's NAV?**
No. Every concentration share is a share of the portfolio's fair market value, that is of what the fund holds. Cash, receivables and fees are not in it, so a share of NAV is smaller. The card says so.
**How does Jarvis know a valuation is "old"?**
It uses the valuation the holding itself was priced from, per instrument, not the company's newest mark on anything. A fresh market price, a purchase-cost row or a mark on another instrument (you hold the CCPS, the equity was revalued) does not make a stale CCPS mark look current. If that read fails, the card says the dates "could not be read"; it does not say there is no valuation.
**Is this the SEBI 25% investee limit?**
Only a screen. If the fund's category is stored as Category I, II or III, Jarvis shows a company whose cost is at or over 25% (10% for Category III) of the fund's committed capital. The rule itself is measured on investable funds, so the card says it is a screen. A fund with no stored category gets no such check.
**Why does a feeder fund get no concentration flags?**
A feeder whose only holding is its master would always read "100% in one company". Jarvis says so and points you to the master fund's review.
**Why does the review show amounts per fund for a company?**
A company can be held by funds that report in different currencies. Jarvis never adds them together or converts them; each fund's cost and fair market value is shown in that fund's own currency.
**What counts as "not valued recently"?**
No valuation dated in the last six months (two quarters). A company with no valuation at all is flagged separately and higher: its fair market value is zero (not what was paid), so it is called "carried at zero", ranked by cost, and not repeated as a below-cost or zero-value flag.
**What does the company review tell me before a meeting?**
Our position first, per fund and in that fund's currency: for example "Fund K holds Kirana Fresh Retail Pvt Ltd Equity (100 units): cost INR 20,000,000.00, fair value INR 28,000,000.00 (as of 9 December), multiple 1.4x, unrealised gain INR 8,000,000.00; realised so far INR 0.00". Then each KPI as a figure with its period ("EBITDA is 148 lakhs as of 9 December, up 48.0% on 100 lakhs at the previous report"), and whether the valuation agrees with revenue and EBITDA. These plain statements are not shown as issue chips at the top of the card; they are still written up and checked.
**Why does EBITDA not ask me to set a direction?**
Common KPIs have a built-in direction when your own rule is not set: higher is better for revenue, EBITDA, PAT, profit, margin, cash and similar; lower is better for burn, debt, churn, CAC and similar. A move the better way is a plain statement; 10% (5 points) or more the wrong way is medium. Other names say the direction is not set and are flagged only from a 20% move.
**Why does it say "ask what the valuation rests on"?**
The valuation per share moved one way while revenue or EBITDA moved the other by 10% or more, for example valuation up 21.3% while EBITDA fell 12.0%. It is a question, not a finding of error.
**Does the review tell me to buy, sell or hold?**
No. It lists what is unusual, who or what it concerns, and questions to ask; any sentence that recommends an investment decision is marked "Not checked" and never spoken.

## Ready answers

Answers that finish after the 30-second mark wait under **Ready answers**, a button on the panel with a count of how many are waiting (press Alt+J to see it). Opening one shows the card and lowers the count. The list shows the newest 20 from the last 7 days that you have not opened; they are deleted with your other Jarvis records after the firm's retention period.

## Brief me (the morning brief)

Say or tap **Brief me** and Jarvis builds your brief **live, as you**: every figure comes from records you may open, read at that moment, never from a stored summary. Jarvis says the verdict, the top things that need you and the good news in about 20 seconds, then tells you the rest is on screen. It never reads the tables out.

The brief covers **this week** (the last 7 days) by default. Say "brief me since my last update" to narrow it to what has happened since you last had a brief. The card's header says which one you are looking at ("Your brief · Demo Capital · this week"). Anything that arrived since your last brief carries a small **New** mark, so a second brief the same day still shows you what is overdue and still points out what is new.

The card shows, top to bottom:

- **The verdict**, for example "3 things need you today", coloured red, amber or green.
- **Key numbers** such as overdue calls, money in, expired KYCs, what is due in the next 7 days, new documents and KPI reports. A number with nothing to say is left out.
- **Needs you**: overdue calls, money received but not verified, expired KYCs, late side letter obligations, compliance duties and register items, approvals waiting for you and overdue tasks, ranked high, medium or low, who acts (the fund team, the investor or the portfolio company) and up to two buttons that open the record.
- **Coming up**, **Money moved** and **Portfolio** tables with a comment column. The portfolio table is left out if the firm has no portfolio companies.
- **Going well** (for example a call that became fully collected) and **Data issues** (a payment dated well before it was entered: check it is not a duplicate; calls and distribution payments left open for months, with the amount).
- **Ask next**: up to five buttons with a likely next question ("Who hasn't paid Call 5?"). Tapping one asks Jarvis that question, and starts Jarvis first if it is off.
- **Download PDF** at the bottom: the same brief with every row, no buttons.

If there is nothing at all, the card says **All clear**.

**Why is money I received not in "overdue"?** Money recorded against a call counts as received even before someone verifies it. It has its own line, "received and not verified yet", until it is verified.

**Why is a payment I entered this week not in "Money in this week"?** Money in goes by the date it was **paid**. Entering last year's payments does not make them this week's money; they appear under Data issues instead.

Reading a brief counts as hearing it: the dashboard **briefing card** (the news the CapHive sweep noted since you last heard a briefing) then goes away. That card is separate and unchanged. Every 15 minutes CapHive notes four kinds of news for each firm that switched them on: a **call gone overdue**, a **KYC that expired**, a **large payment** and **new documents**. A firm admin chooses the kinds, and the large-payment amount (one amount for the firm in major units, default 10000000, must be more than 0), under [**Settings → Jarvis house rules**](/jarvis_house_rules/edit) → **Briefings**. All four are off until switched on. When a GP user opens the dashboard panel (or the floating panel) with news they have not heard, that card lists up to 20 lines, each a link to the record. **Brief me** on it starts Jarvis if needed; **Dismiss** hides the card without a word. Each person sees only what they may open. The firm's briefing switches decide what is pushed at you unasked; they do not hide anything from Brief me, which you asked for.

## IC deck

After Jarvis has shown a table, comparison, chart or tiles, say "put this in an IC deck". Jarvis copies every answer drawn in this sitting (up to 12, in order), or just the ones you name, into a **draft deck** and gives you a link; it never types a figure of its own. A table slide keeps its first 12 rows. The deck page lets you edit each slide's title (1 to 80 characters). **Download PowerPoint** and **Print / PDF** (one slide a page) work at once, draft or not; **Mark reviewed** (a confirmation pop-up) records that you checked the slides. Editing a title afterwards puts the deck back to draft. A deck is private to the person who built it and is deleted after the firm's retention period.

## Stage mode

For demos CapHive can allow a firm on stage (Admin → Entities → Entity settings → **Jarvis stage allowed**, super admins only; switching it records a security event). Such a firm's users open [**Jarvis stage**](/jarvis/stage): the panel full screen with large captions, a **Fullscreen** button and a text box toggle; **Start** sends "brief me". Everything is still the signed-in user's own data, and names are not masked. A firm that is not allowed sees "Stage mode is for firms CapHive has allowed on stage."

## Charts that draw with speech

When Jarvis speaks about a chart, the bars or points appear as it says each label, and the whole chart is complete within 6 seconds even if no label is recognised. With reduced-motion set in the browser, or **Speak answers** off, the chart is drawn whole.

## Open it and show me

From the Jarvis panel on any page but the dashboard (Alt+J) you can say "open Call 4" or "show me the outstanding". Jarvis opens only records it returned earlier in this sitting that you may open (a fund, capital call, commitment, distribution, investor or KYC) and rings a named card on a capital call, fund or investor page for 4 seconds. It never clicks or types for you. The page opening ends the sitting, as Jarvis tells you, so press Alt+J again there.

## Jarvis house rules

A company admin opens [**Settings → Jarvis house rules**](/jarvis_house_rules/edit) to choose how Jarvis says amounts (always crore and lakh, always million and billion, or by currency), the decimals (0 to 2), whether it always answers in English, and up to ten short preferences ("Say drawdown, not capital call", 200 characters each). Jarvis never reads PAN, bank account or address details whatever is written here. A change applies from the next Jarvis session; a session already open keeps the rules it started with. The page lists who changed what and when.

## Asking Jarvis to create or change tasks and notes

Ask for one thing or several in one sentence. Jarvis prepares them as one **plan**, a card with numbered steps, and you approve the whole plan with one click.

Example: "Give Arjun a task to call Arora by 1 February, move the Q3 pack task to 31 January, and note that the GP asked today." The card shows three steps. Press **Approve 3 steps** and all three are done, in that order.

If something needed is missing ("Give Arjun a task" with no task), or a name fits two people, Jarvis asks for all of it in one question before the card appears. As the card appears, Jarvis says in a sentence or two what it will do and any default it used, such as dating a note today. Say what to correct, or approve the card.

| Jarvis can | Jarvis can't |
|---|---|
| Create a task, give it to a colleague, set its due date and category | Delete a task or a note |
| Change a task's text, due date, person or category | Clear a value that is filled in |
| Mark a task done | Set a done task back to not done |
| Create a note on a record, or a note of your own (dated today unless you say another date) | Replace what a note already says |
| Add words to the end of a note | Change a repeating task (use its page) |

| On the card | What it does |
|---|---|
| Pencil | Changes that step's values. You still approve afterwards |
| Cross | Leaves that step out |
| **Approve** | Starts the plan. Saying "yes" out loud does not |
| **Dismiss** | Drops the plan. No record changes |
| **Stop after this step** | Shown while a plan runs. The current step finishes, then the plan stops |
| **Finish the rest** | Shown when a plan stopped. Prepares the steps that are left, for you to approve |

### Calls, distributions, investors and the portfolio

The same card also works for these. Several of them can go in one plan, up to 10 steps.

| Ask for | Approve with | Done elsewhere |
|---|---|---|
| Create a capital call for a percentage of commitment, change its name or dates, request its approval, make its notices | Click | A call for an amount, with a fee, or leaving an investor out: New Capital Call form |
| Approve a capital call, email its notices | Passkey | Reading and approving each notice: the call's page |
| Create a distribution, or make one change to it | Passkey | Uploading payments, changing amounts: the distribution's page |
| Create a stakeholder; change a name, category or city | Click | Email, PAN and bank details: the stakeholder's page |
| Create a commitment in the fund's currency | Click | A commitment in another currency: New Commitment form |
| Record a purchase or sale, a price per unit, or income from a portfolio company; create a fund scenario | Click | Loans: the loan's page |
| Send reminders already drafted in the Outbox | Passkey | Editing a draft: the Outbox |
| Create or change a deal, add an investor to it, move an investor to a later step, mark a step done | Click. Passkey when the step emails the investor | Moving back, archiving: the deal's page |
| Send loan terms for approval, add a charge or a covenant, record a covenant result, ask for a credit decision | Click | Writing the terms, restructures, waivers: the loan's page |
| Approve loan terms or a credit decision, record money lent, received or borrowed by the fund | Passkey | Settlements, recoveries, reversals, period close: the loan's page |

Example: "Raise a 10% call on Demo Fund II due 15 March, make the notices, and give Arjun a task to read them." The card shows three steps, with each investor's amount. Press **Approve 3 steps**. The call is created but not approved, and nobody is emailed. Once the notices are read and approved on screen, say "Approve Call 1 and email the notices": that is a second plan, and it asks for your passkey.

Every plan is kept under **My Jarvis plans** (the link at the bottom of the Jarvis panel), with what each step did. Only you can see your plans.

## Jarvis activity

[**Settings → Jarvis activity**](/jarvis_turns) lists every question Jarvis was asked in the last 7 days (widen the dates up to the retention period): what it heard, what it said, voice or typed, how many lookups, whether every amount it spoke was found in what it looked up, and the time to the first word. Four cards count exactly the filtered rows. Company admins see the whole firm and can filter by person; every other Jarvis user sees only their own turns. Click a turn for the timing bar (thinking, looking up, answering), each lookup with its time and size, and the figure notes. Investors, RMs and CapHive support using "Login as" cannot open it.

## FAQ

**Why would a firm not see the Jarvis card after I ticked Enable jarvis?**
The card also needs the firm's AI integration switched on, the user's role in the allowed roles list, and the user to be a GP user signed in as themselves (not "Login as", not an investor). Check each, then ask them to reload the dashboard.

**What does the user see if the firm has no Gemini key?**
Starting Jarvis answers "Add your firm's Gemini key in Entity Settings to use Jarvis." and nothing is started. Add the key in the firm's Entity settings; no CapHive key is ever used as a fallback.

**What happens when a user reaches a limit?**
A user past the daily session limit sees "You've reached today's Jarvis limit of N sessions. Try again tomorrow." A session past its lookup or per-minute limit gets a spoken refusal that names the number. Raise the limit here only when CapHive sells a higher allowance.

**What does Jarvis store, and for how long?**
It keeps what was heard, what was said and a short summary of each lookup so a spike run can be scored. These are deleted each night once older than the firm's retention days (default 90). Gemini keys and tokens are never stored or logged.

**Can Jarvis change or send anything?**
Not by itself. Jarvis can prepare tasks, notes, capital calls, distributions, investors and portfolio entries, but nothing happens until you approve them on screen: a click for everyday changes, your passkey for approving a call, emailing investors or changing a distribution. It can never delete anything. See [Asking Jarvis to create or change tasks and notes](#asking-jarvis-to-create-or-change-tasks-and-notes).

**Why did nothing happen when I said "yes, do it"?**
A spoken yes is never an approval. Press the **Approve** button on the card.

**Why does the card say "as Jarvis heard it"?**
That value came from your words, so check it before you approve. "Looked up" means Jarvis found it in CapHive, for example a colleague's name.

**Why does the card say something changed after it was made?**
A record in the plan was changed between the card being made and your click. Nothing was done. The card now shows how things stand: read it and approve again.

**What happens if one step fails?**
The plan stops there. Steps already done stay done, the failed step says why, and the rest are not run. Press **Finish the rest** to try again, or **Dismiss** to leave it.

**How long can a plan wait for my approval?**
Until the end of the day it was made. After that, ask Jarvis again. A new request also replaces a plan you have not approved.

**Can a colleague approve my plan?**
No. Only the person who asked can see or approve it.

**Does anyone get an email when a plan runs?**
Only when a step says so on the card, such as "Email Call 4's notices to 2 investors", and such a plan needs your passkey. Otherwise no investor does. A task sends the same alert as one made on the Tasks page, to you and to the person it is given to.

**Why does Jarvis want a second plan?**
Because one step would change what another step's card shows, or because a person must read something in between. For example, a call's notices must be read before the call is approved, and a call can't be raised in the same plan as a new commitment to that fund, since the commitment changes every investor's share. Approve the first plan, then ask for the next.

**What happens when Jarvis moves an investor in a deal?**
The same as moving their card on the board. The step they were on is marked done, the tasks of the new step are given to you, and people are emailed if the deal's step is set to do so. The card lists all of it first. If the investor would be emailed, it asks for your passkey.

**How does Jarvis split money received on a loan?**
As the loan's page does: the oldest unpaid payments first. The card shows how much goes to fees, interest and principal before you approve. If you received more than is owed, Jarvis asks whether to keep the extra on account or repay early. If someone records another receipt while your card is open, nothing is saved and the card shows the new split.

**Why doesn't Jarvis offer loans or deals at my firm?**
They are offered only where the firm has them switched on. You also need access to the fund or the deal.

**Does recording an investment, a price or a loan payment pay anyone?**
No. It records what happened. A price per unit changes the value of the fund's holdings, as on the New Valuation form.

**Can I close the page while a plan runs?**
Yes. It carries on, and you get an alert in CapHive when it finishes or stops.

**Why did I get "Only super admins can change Jarvis limits."?**
Allowances are commercial, so the Admin form refuses any change to them unless you are a super admin. Save without touching the four boxes, or ask a super admin.

**How does a user open Jarvis on a page?**
Press **Alt+J** with the cursor outside a text field. On the dashboard it starts the Jarvis card; on any other page the same panel opens across the top of the page and starts listening, and the page scrolls up to it if you were further down. It stays hidden until you press Alt+J: there is no button for it off the dashboard. Hold **Space** to talk. Press **Alt+J** again, or the **×**, to end it; the panel closes. **Esc** does not close it. If the browser blocks the microphone, the panel stays open and says so.

**Why does Jarvis wait a moment after I let go of Space?**
Jarvis keeps listening for about half a second after you release Space (or the microphone button), so the last word of your question is not cut off. If you press again within that moment it is the same question carrying on, not a new one. You will see "Thinking" straight away; the answer is not slowed noticeably.

**What does "this" mean when I ask a question?**
Jarvis is told which page you are on. On a capital call's page "who hasn't paid on this call?" means that call; on a fund's page "summarise this fund" means that fund. On a list (for example all capital calls) it only knows the screen's name, so name the record. Jarvis is told this when the session starts, so if you open another page the session ends and you press Alt+J again there.

**Why did Jarvis not know which record I was on?**
The record is looked up again for the person asking, so a record they may not open, or a page type Jarvis has no lookup for, is left out and Jarvis says it cannot look that up rather than guessing. Nothing is read from what is on the screen.

**Why does Alt+J do nothing?**
It is ignored while the cursor is in a text field, and it does not exist for investors, RMs, or CapHive support using "Login as". A key combination the browser or system keeps for itself may also swallow it; use the microphone button instead.

**How do I find out what I can ask Jarvis?**
Press **How to use** at the top of the Jarvis panel. It shows example questions that name your own funds, calls and investors. Click one and Jarvis starts, if it was off, and answers it. An example is left out when you have no record to fill it with.

**Why does a table say "first 500 of 612 rows" and have no Total?**
A lookup returns at most 500 rows (fewer if you asked for the first few). Jarvis then gives the true count and totals nothing from the part it has; ask "what is the total" and it asks the server for the sum over every matching record.

**Can I open a record from a Jarvis table?**
Yes. Where a row is one record (a commitment, remittance, KYC, fund and so on), its name is a link that opens that record in a new tab, so Jarvis keeps running. For example, in "who hasn't paid on Call 4?" each investor's name opens their remittance. Totals, comparisons, charts and tiles have no links, and neither do lists whose records have no link yet (such as valuations or KPIs).

**Can I ask Jarvis about approvals, side letter obligations, failed uploads or bounced emails?**
Yes, if you can open those screens yourself. Ask "What is waiting for my approval?", "Which side letter obligations are due this month?", "Which uploads failed?" or "Did emails to priya@example.com bounce last month?". For example, "Which uploads failed?" lists each failed upload with its failed row count and first error, and the name links to the upload. Jarvis only reads: you approve on the approval's own page. "Waiting for my approval" covers Approvals only (not KYC, document or journal approvals) and needs the approver role. Bounces are searched at most 90 days at a time, and cannot be limited to "This page", so switch that pill off first.

**What can I filter a list by when I ask Jarvis?**
Anything the record itself can be searched by, the same for the record it belongs to, and your company's custom fields marked "Show in filter". For example, "commitments from investors in the Family Office category" or, with a custom field Risk Band on individual KYCs, "KYCs where Risk Band is High". PAN, bank details, addresses, birth dates, phone numbers and email addresses cannot be used as filters.

**Why does the Jarvis table show "2 values" in a cell?**
Two records matched that cell, for example two KPI values for one company and date. Jarvis does not pick one silently: ask it to narrow the lookup (a fund, a date) and the cell shows one figure.

**Why did a comparison have no Total row or no chart?**
A Total row appears only when every value is money in one currency, and a chart needs one currency too. Jarvis says what it could not draw and why.

**What does the "Not found" badge in Jarvis activity mean?**
Jarvis spoke an amount that matches nothing it looked up, within 1% (or within half the precision when it said "about"). Open the turn: the figure note lists each spoken amount and which looked-up figure it matched. Read the turn before trusting that answer.

**Who can read other people's questions in Jarvis activity?**
Company admins read their firm's turns (the same rule as Security Events); every other Jarvis user reads only their own. A turn of another user or another firm opens as "not found". CapHive staff have no view of it.

**Can I see the table or chart Jarvis showed in an earlier conversation?**
Yes. Open a turn in Jarvis activity: the Conversation card lists every turn of that sitting and, under each turn that put something on screen, a "Show table" / "Show chart" button. What you see is a copy saved when Jarvis drew it, not the lookup run again, so it shows what Jarvis actually showed even if the data has changed since. It holds up to 50 rows (the "and N more" line says how many were left out), is kept as long as the turn (the firm's retention period, 90 days by default) and is deleted with it. Only people who can see the turn can see it.

**Why does a turn say "Interrupted"?**
You asked again (pressed Space or sent a typed question) before Jarvis had said anything, so the first question was cut off and has no answer. Jarvis now keeps an answer that Gemini delivers in pieces as one turn, rather than a second turn without a question.

**What does "How do you know?" do?**
Jarvis shows a card with the lookups it made for its previous answer (the ones the server recorded: tool, filters, rows, outcome) and a link to that turn in Jarvis activity. It does not count as a lookup.

**Why does Jarvis say it cannot approve or send something?**
It looks things up and shows them. Ask it for an action it cannot do and it says so and names the screen where the action is done.

**Can Jarvis approve a distribution or mark investors paid?**
Only with your passkey. Say "approve Distribution 3" or "mark Arora paid": Jarvis puts a card on screen, you open it, check what will happen and press the passkey button. Saying "yes" out loud does not confirm it. A card lasts five minutes, and asking for something else replaces it. "Mark paid" records that the money went out; it does not pay anyone. Deleting, changing amounts, uploading payments and approving notices are done on the distribution's page.

**Why did a house rule change not apply to my open session?**
A session keeps the rules it started with so its answers stay consistent. Start a new Jarvis session to use the new rules.

**Why did Jarvis offer to dig deeper instead of answering a "why" question straight away?**
Looking into why a figure is what it is can mean reading code, records and guides for a minute or more and costs the firm money on its own AI key, so Jarvis asks first. Click **Dig deeper** within 2 minutes to start; **Not now** or letting it lapse starts nothing. A simple lookup or how-to is answered without an offer.

**Can Jarvis troubleshoot an allocation run?**
Yes. Open the run (**Funds › your fund › Allocation runs ›** the run) and ask, for example, "why does the management fee look wrong in this run?" or "why is this total different from last quarter?".
- **A quick answer** uses the same checks as the Support Assistant: it diagnoses the run (what is wrong or worth checking, most important first, with the formula it starts at and the folios it touches), traces one figure, compares the run with the period before, or says why an entry is missing. Jarvis says only what those checks return; it never adds up or estimates an allocation figure itself.
- **Dig deeper** follows the *Allocation run looks wrong* checklist: it diagnoses the run, then compares it with the previous period, and ends with one verdict: *Problems found in the run*, *Something to check in the run*, *Changed since the period before*, *Nothing wrong found* or *Can't tell*. For example, on an open-ended fund's November run, "why did the management fee go up?" reads the diagnosis, then shows the fee moved from ₹1,62,400.61 to ₹1,68,556.02 against October, and that the fund's formulas changed after the run (so re-running the period would give different figures).
- The same fee question on an investor's **commitment** page follows the *Fee looks wrong* checklist instead, which reads that folio's fee entry and its rates.
- A run's earlier attempt is not kept, so "what was it before we ran it again" cannot be compared; Jarvis says so and lists what was edited since.

**Which AI model answers a deep answer, and how do we change it?**
Gemini 3.8 Flash, on your firm's own Gemini key, so deep answers come back quickly and cost little. A company admin can pick a stronger model in **Settings › Jarvis house rules › Model for deep answers**: the list shows only models your firm has its own key for (Gemini 4 Carbon, Claude, GPT and so on, from Entity Settings). The choice applies from the next deep answer. Pick **Default** to go back to Flash. If the key for the chosen model is later removed, Jarvis falls back to Flash (or the next model you have a key for) rather than failing.

**What happens when I click Cancel on a deep answer?**
The card changes to "Cancelled — nothing was saved". The run stops between steps (or while the model is thinking). If no model call had started yet, the run is not counted against the day's allowance; if one had, it stays counted.

**How many deep answers can a user ask for, and what is the message at the limit?**
The default is 20 deep answers a day per user, shared with the Support Assistant's 50 questions, with up to 50 lookups each; a super admin can change both in Entity settings (ceilings 200 and 100). Only one run goes at a time. At the limit Jarvis refuses with the firm's own number.

**Why is a point or figure on the card under "Could not check"?**
Every Key point and Key figure is compared with what Jarvis actually read. A point no read supports, or one citing nothing, is moved under **Could not check**; a figure is marked verified only when it matches a looked-up value. Those points are never read aloud or lit, so treat them as unconfirmed.

**What is read aloud from a deep answer, and why not the whole thing?**
Only the short Spoken text (at most 3 sentences and 2 figures, each a verified key figure) is read, word for word. The full answer stays on the card because long answers are hard to follow by ear. **Play** reads it with your browser's voice if Jarvis was silent.

**Where is an answer that finished after I looked away?**
Under **Ready answers** on the Jarvis panel (Alt+J), with a count of how many are waiting. See the Ready answers section for how long it stays.

**Why does the assistant icon still open the old Support Assistant for a firm?**
The firm's **Jarvis front door** is Support Assistant or Both (the default is Support Assistant), or the user is one Jarvis refuses (an investor, or support using "Login as"). Only the Jarvis door opens the typed panel.

**Can a company admin change the front door or the deep-answer limits?**
No. They are super-admin settings; a company admin who tries is told "Only super admins can change Jarvis settings." A change applies from the next question.

**Why does Brief me say "All clear" when I know something is open?**
Brief me only lists what you may open, and only inside its window (this week, or since your last brief if you asked for that). A call that is not yet due, a KYC that is still valid and a record in a fund you cannot see do not appear. If a call is overdue and you can open it, it shows under Needs you even on a quiet day, because an overdue call is still a problem tomorrow.

**Why does the second Brief me not say nothing has changed?**
The brief covers this week by default, not only the time since your last one, so a repeat still shows what is overdue and what is coming up. Items that arrived since your last brief carry a **New** mark. Say "brief me since my last update" if you only want the new things.

**How do I get only what is new since my last brief?**
Say "brief me since my last update". The card header then reads "since your last brief" with the time it counts from, and the verdict, tables and Needs you list cover only that stretch.

**What happens when I tap an Ask next button?**
It types that question into Jarvis and sends it, exactly as if you had asked it yourself, and starts Jarvis first if it was off. The answer comes in the normal way (a table, a chart or a spoken line).

**What is in the Download PDF and does it count as hearing the brief?**
The same brief as the card, built again at that moment with every row, no buttons and no Ask next. The file is named brief-and the date. Downloading it does not mark the brief as heard, so the dashboard card stays until you ask Jarvis to brief you or tap Dismiss.

**Why is a call from last year not under Needs you?**
Needs you lists calls that went overdue in the last 180 days, newest first. An older call that still shows money outstanding is usually a ledger nobody closed, not this morning's chase, so the brief counts those in one **Data issues** line ("12 older calls … still show money outstanding") and asks you to close them if they will not be collected.

**Why does a portfolio company that stopped reporting years ago not show as late?**
The Portfolio table marks a company late when its latest KPI report is one to four quarters behind the last quarter end. A company silent for longer has most likely been exited or written off, and repeating "28 quarters late" every morning would hide the companies that are actually late.

**Can I make Jarvis's cards and tables roomier or tighter?**
Yes: they follow the **Layout** choice in Settings (Easy, Comfy or Compact), like every other table and card in CapHive. Key numbers are drawn as the same stat cards as the dashboards.

**Why does Jarvis say only a few things and not read the tables?**
A table read aloud is a minute of numbers you can read in seconds. Jarvis says the verdict, the top needs and the good news, then says the rest is on screen. Every amount it says is one the card shows.

**What does Dismiss on the briefing card do?**
It marks everything up to the newest item as heard for you, silently. Other people at the firm keep their own card. If you had never used Jarvis, a placeholder sitting is created to carry that marker and counts once towards your daily sessions.

**Do I have to mark the deck reviewed before downloading it?**
No. **Download PowerPoint** and **Print / PDF** work on a draft too. **Mark reviewed** records that you checked the slides, with your name and the time, and the deck page shows it. Changing a slide title after that sets the deck back to Draft, so the mark always means the slides as they are now were checked. Only the person who built the deck can review or edit it.

**Which answers go into the deck?**
Every table, comparison, chart and set of tiles Jarvis drew in this sitting, in the order it drew them, up to 12 slides; an answer drawn twice the same way is one slide. To pick only some, say which ("just the late table and the chart"). With no answer on screen Jarvis refuses rather than make one up.

**Why does stage mode refuse my firm?**
CapHive has to allow each firm on stage, because the screen is built for audiences. Ask CapHive support to switch it on; it is recorded as a security event.

**Why did Jarvis say "I can't open that for you."?**
The record was not one it returned in this sitting, or your own access to it has changed. "I can't open that kind of record." means it is not one of the six openable types. Jarvis never opens a page from a name alone.

**Why did the chart appear all at once?**
Reduced motion is set in your browser, **Speak answers** is off, or no spoken label matched; the timer finishes the reveal by 6 seconds anyway.

**Why did my review say "Reviews need the firm's Gemini key."?**
A review only ever runs on Gemini 3.8 Flash with the firm's own Gemini key. Add the key in Entity Settings. Other keys (Anthropic, OpenAI) and the model a firm picked for deep answers are not used for reviews, and CapHive's own key is never a fallback.

**Why is a finding marked "Not checked"?**
CapHive compares every figure and date in a finding with the facts it cites. If a figure does not match, or the finding cites nothing or a fact that does not exist, it is still shown but marked **Not checked**, and it is never spoken. Treat it as a lead, not a result. The facts the review was written from are listed at the bottom of the card.

**Why does a review separate "paid but not verified" from "not paid"?**
A remittance stays Pending until the fund team verifies it, whatever money was recorded. So "paid nothing" counts remittances with no payment recorded, and "payments recorded but not verified" counts those with money recorded and no verification yet. The fix for the second is Verify on the call, not a reminder to the investor.

**What happens if a call has more than 500 remittances?**
The review reads the first 500 (by investor name) and says "Only 500 of M remittances were read" as a low flag and a fact. Totals cover only those 500; it never adds up rows it did not read.

**Can a review send reminders or change anything?**
No. It only reads. The next steps it suggests are for a person to do; the Outbox drafting tools are separate and still need your approval.

**Why does Jarvis say "units not recorded" after a figure?**
The company's report did not record a unit for that KPI, so Jarvis cannot tell whether 9,300 is rupees, lakhs or a count. It says the plain number and that the unit is missing rather than guess a currency; set the unit on the KPI mapping and it will be said in full next time.

**Why did Jarvis not ask which fund I meant when I said "fund one"?**
A name that matches one fund exactly (Fund 1) is taken as that fund, even if "Showcase Fund I" looks similar. Jarvis asks only when two funds match the name equally, and if you are on one of their pages it picks that one.

**Why does the note say "Not checked" on a paragraph?**
CapHive compares every figure and date in a paragraph with the facts it cites, exactly as for a review. A paragraph that does not match is still shown, marked **Not checked**, and is left out of what **Copy** takes, so an unchecked figure is not copied into an email by accident.

**Why did Jarvis ask me to ask questions first?**
A note is written only from what was looked up in this conversation; it never reads anything new, and answers expire after 15 minutes. Ask for the figures you want in it (for example the KPIs by company and quarter), then ask for the note. An investor note also needs an answer Jarvis may use for investors (KPIs, valuations, holdings, fund NAVs or ratios).

**What is the difference between a note for investors and an internal one?**
An investor note is plain and factual and leaves out what is internal: it uses only KPI, valuation, holding and fund answers about one fund, never names another investor or shows their amounts, has no data-quality notes, and has no questions or next steps. An internal note adds the points to chase (who has not reported and how many days behind, rows with no value), questions to ask and next steps. Neither recommends an investment decision or promises anything.

**Why is there no total or ranking in my note?**
Totals, highest / lowest and KPI changes are given only when every row of the answer was read; an internal note says "Only N of M rows were read" instead of working from part of a list. Totals are added only for amounts that can be added (not NAV, prices or to-date columns), one currency and one status at a time (pending is never counted as collected), and KPI changes only compare consecutive periods of the same kind, unit and currency.

**Why does the copied text have fewer paragraphs than the card?**
Paragraphs marked **Not checked** (a figure no fact backs, or wording that forecasts, promises or recommends) stay on the card but are left out of Copy; the card says how many.

**What does "Data as of" mean on a note?**
The date of the figures themselves: the newest KPI period, or the valuation or NAV date, not the day Jarvis read them. When the answers differ, each date is shown with its answer.

## Related Guides

- [Entities](entities_user_guide) — the Admin panel entity form and Entity settings.
- [AI Features](ai_features_user_guide) — the other AI tools in CapHive.
- [Security Events](security_events_user_guide) — where "Jarvis switched on" is recorded, and the screen Jarvis activity is modelled on.
- [Audit Trail](audit_trail_user_guide) — where allowance changes are recorded.
