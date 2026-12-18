# Jarvis (Voice Questions) — Admin Guide

Jarvis lets a fund manager ask a question out loud on any page (press **Alt+J**) ("Who is late on Call 4?", or on a call's own page "who hasn't paid on this call?"), or type it, and hear the answer while the matching table, comparison, chart or headline figures appear on screen. Every lookup runs as the person asking, read-only, so Jarvis never shows more than that person could already open. This guide is for CapHive support and super admins who switch Jarvis on for a firm and set its allowances. Jarvis is a staging spike for now: it is off for every firm until CapHive switches it on.

> **Where to find it:** Switching on and allowances are in the CapHive Admin panel: [**Admin → Entities**](/admin/entities) → the firm → **Edit**. The switch is the **Enable jarvis** tick in Permissions; the four limits are under Entity settings. Only CapHive super admins and support users can open the Admin panel, and only a **super admin** can change the limits. The firm's people use Jarvis from the **Jarvis** card on the dashboard, or by pressing **Alt+J** on any page. Company admins of a firm with Jarvis on also find **Jarvis house rules** and **Jarvis activity** in the Settings menu.

## Switching Jarvis on for a firm

1. Open [**Admin → Entities**](/admin/entities), pick the firm and click **Edit**.
2. Under Permissions, tick **Enable jarvis**, and make sure the firm's AI integration (MCP) is on too. Save.
3. In the same form's Entity settings, add the firm's own **Gemini API key** and the roles allowed to use AI clients. CapHive's own key is never used.
4. Ask the firm's GP user to open the dashboard: the **Jarvis** card appears for them, and a small microphone button sits at the bottom right of every other page. Investors and users who are not GP users never see it.

Switching Jarvis on records a security event and alerts the firm's admins by email and bell, so it cannot be done quietly. Switching it off records nothing and takes effect at the next lookup: a session already open is refused on its next call.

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

Under the talk button is a **Type a question** box: **Enter** sends, **Shift+Enter** adds a line, at most 500 characters. Space typed there is a space; it does not open the microphone. The **Speak answers** switch turns Jarvis's voice off for the sitting: it still answers in captions and on screen. Typed turns are recorded as typed.

## Jarvis house rules

A company admin opens [**Settings → Jarvis house rules**](/jarvis_house_rules/edit) to choose how Jarvis says amounts (always crore and lakh, always million and billion, or by currency), the decimals (0 to 2), whether it always answers in English, and up to ten short preferences ("Say drawdown, not capital call", 200 characters each). Jarvis never reads PAN, bank account or address details whatever is written here. A change applies from the next Jarvis session; a session already open keeps the rules it started with. The page lists who changed what and when.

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
No. It uses a fixed list of read-only lookups; nothing is created, edited or sent.

**Why did I get "Only super admins can change Jarvis limits."?**
Allowances are commercial, so the Admin form refuses any change to them unless you are a super admin. Save without touching the four boxes, or ask a super admin.

**How does a user open Jarvis on a page?**
Press **Alt+J** with the cursor outside a text field. On the dashboard it starts the Jarvis card; on any other page a small panel opens at the bottom right and starts listening (the microphone button there does the same). Hold **Space** to talk. Press **Alt+J** again, or **Esc**, to end it; the panel closes. If the browser blocks the microphone, the panel stays open and says so.

**What does "this" mean when I ask a question?**
Jarvis is told which page you are on. On a capital call's page "who hasn't paid on this call?" means that call; on a fund's page "summarise this fund" means that fund. On a list (for example all capital calls) it only knows the screen's name, so name the record. Jarvis is told this when the session starts, so if you open another page the session ends and you press Alt+J again there.

**Why did Jarvis not know which record I was on?**
The record is looked up again for the person asking, so a record they may not open, or a page type Jarvis has no lookup for, is left out and Jarvis says it cannot look that up rather than guessing. Nothing is read from what is on the screen.

**Why does Alt+J do nothing?**
It is ignored while the cursor is in a text field, and it does not exist for investors, RMs, or CapHive support using "Login as". A key combination the browser or system keeps for itself may also swallow it; use the microphone button instead.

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
It can only look things up and show them. Ask it for an action and it says so and names the screen where the action is done.

**Why did a house rule change not apply to my open session?**
A session keeps the rules it started with so its answers stay consistent. Start a new Jarvis session to use the new rules.

## Related Guides

- [Entities](entities_user_guide) — the Admin panel entity form and Entity settings.
- [AI Features](ai_features_user_guide) — the other AI tools in CapHive.
- [Security Events](security_events_user_guide) — where "Jarvis switched on" is recorded, and the screen Jarvis activity is modelled on.
- [Audit Trail](audit_trail_user_guide) — where allowance changes are recorded.
