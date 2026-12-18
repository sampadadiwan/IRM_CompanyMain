# Jarvis (Voice Questions) — Admin Guide

Jarvis lets a fund manager ask a question out loud on any page (press **Alt+J**) ("Who is late on Call 4?", or on a call's own page "who hasn't paid on this call?") and hear the answer while the matching table appears on screen. Every lookup runs as the person asking, read-only, so Jarvis never shows more than that person could already open. This guide is for CapHive support and super admins who switch Jarvis on for a firm and set its allowances. Jarvis is a staging spike for now: it is off for every firm until CapHive switches it on.

> **Where to find it:** Switching on and allowances are in the CapHive Admin panel: [**Admin → Entities**](/admin/entities) → the firm → **Edit**. The switch is the **Enable jarvis** tick in Permissions; the four limits are under Entity settings. Only CapHive super admins and support users can open the Admin panel, and only a **super admin** can change the limits. The firm's people use Jarvis from the **Jarvis** card on the dashboard, or by pressing **Alt+J** on any page.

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

## Related Guides

- [Entities](entities_user_guide) — the Admin panel entity form and Entity settings.
- [AI Features](ai_features_user_guide) — the other AI tools in CapHive.
- [Security Events](security_events_user_guide) — where "Jarvis switched on" is recorded.
- [Audit Trail](audit_trail_user_guide) — where allowance changes are recorded.
