# Brief me — the morning brief (design note)

Owner, 19 Dec 2026, from the Brief me mock ("Looks good, build it").

## The problem

"Brief me" read only the briefing inbox: the four kinds of news the 15-minute sweep notes (call overdue, KYC expired,
large payment, documents added), only kinds the firm switched on, only what is new since the last brief. A fund manager
opening the day heard one sentence ("Call 5 … is overdue, with 3.4 crore outstanding from two investors. There are no
other briefings on screen.") with no names, no dates, nothing coming up, nothing to do next and nothing good. On a quiet
night they heard "Nothing new since …" even while a call was still overdue.

## What Brief me now does

It builds the brief **live, as the user** (every query through `Pundit.policy_scope!(user, …)`, the firm is
`user.entity_id`), and shows it as a card in the same layout as a review (`jarvis/_review_layout`):

1. **Verdict** — "3 things need you today: …. ₹4.25 cr came in since yesterday." Tone bad/warn/good.
2. **Key numbers** (≤ 6 tiles): Overdue · Money in since last brief · KYCs expired · Due in the next 7 days ·
   New documents · KPI reports this quarter. A tile with nothing to say is left out.
3. **Needs you** (flags, kind `issue`, ranked high/medium/low, who acts, ≤ 2 buttons):
   - overdue capital call (due_date < today, collected < called): high; names the top 2 unpaid investors and amounts
   - expired KYC of an investor who is in a call not yet fully paid: high; other expired KYCs (last 90 days): medium
   - distribution past its date with payments not `completed`: medium
   - compliance duty overdue (due_on < today, done_on nil): high; due within 2 days: medium
   - documents waiting for a signature (e_signatures status requested/sent/sequenced): low
4. **Tables**: "Coming up — next 7 days" (date · what · fund · amount · comment) from calls due, distributions dated,
   KYCs expiring, compliance duties due, calendar events (`events`); "Money moved since your last brief"
   (when · who · what · fund · amount) from capital remittance payments created since the marker.
5. **Portfolio**: a third table, "Portfolio — KPI reports" (company · last report · status · comment): reports
   submitted since the marker, and companies whose latest KPI report (`as_of`) is a quarter or more behind the last
   quarter end ("2 quarters late"). Left out when the firm has no portfolio companies.
6. **Going well** (kind `good`): calls that became fully collected since the marker; money in.
7. **Data issues** (kind `data`): payments entered since the marker but dated more than
   `JarvisBriefingKinds::BACKDATE_DAYS` before entry ("check it is not a duplicate").
8. **Ask next**: up to 5 one-tap questions built in Ruby from the top items ("Who hasn't paid Call 5?",
   "Review Call 5", "Draft reminders for Call 5" only when the firm's outbox is on, "What's due next week?").
9. **Spoken**: Jarvis says it in about 20 seconds: the verdict, the top 3 needs, and the good news. The model gets
   a compact hash (below), never the whole card.
10. Footer: Download PDF (`/jarvis_briefing.pdf`, every row, nothing folded, no buttons).

**Window (owner change, 19 Dec 2026).** Brief me is NOT only "since your last brief": that made a second brief always say nothing
changed. `JarvisBrief.for(user, session: nil, window: "week")` takes `window` = `"week"` (default, the last 7 days) or `"last_brief"`
(the marker below). Everything that was "since the marker" (Money moved, Going well, Data issues, KPI reports submitted, New documents)
uses the window start. Under "week", items that arrived after the marker carry `"new" => true` on the flag and the word "New" in the
table row's comment cell. Open items (overdue, expired, coming up) are always live and unaffected. Tile label: "Money in this week" /
"Money in since last brief"; verdict: "came in this week" / "came in since your last brief". Contract additions: `"window"` and
`"window_words"` ("this week" | "since your last brief, <stamp>"); `"since"` is the formatted window start.

"Since your last brief" (window `last_brief`) is the existing marker (`JarvisBriefingInbox.since_for`, at most 7 days back). Reading the
brief moves the marker forward to now (`mark_heard`), as before. The dashboard card (news since last brief, Dismiss)
is unchanged.

Why live and not from the sweep's events: an overdue call is still a problem tomorrow even though it is not news, and
the events table only holds four kinds. The sweep stays for the dashboard card. Why the firm's briefing switches do
not hide sections of Brief me: the switches decide what is pushed at the user unasked; Brief me is asked for.

## Contract between the builder (data) and the card (view)

`JarvisBrief.for(user, session: nil) → Hash` (string keys, all values already formatted strings — money via
`JarvisReviewFormat.money`, dates via `JarvisReviewFormat.date`):

```ruby
{
  "since"   => "18 Dec 2026 18:20",          # the window start, formatted
  "window"  => "week",                       # "week" | "last_brief"
  "window_words" => "this week",             # | "since your last brief, 18 Dec 2026 18:20"
  "through" => "2026-12-19T09:02:00+05:30",  # now, iso8601 (what mark_heard moves the marker to)
  "firm"    => "Demo Capital 2",
  "layout"  => { "verdict" => {...}, "tiles" => [...], "tables" => [...], "trends" => [] },  # JarvisReviewLayout#to_h
  "flags"   => [ { "id", "severity", "section", "text", "kind", "who", "actions" => [{"label","path"}], "key" } ],
  "ask_next"=> ["Who hasn't paid Call 5?", "Review Call 5", ...],          # ≤ 5, each ≤ 80 chars
  "spoken"  => { "verdict" => "...", "needs" => ["...", "...", "..."], "good" => ["..."],
                 "money_in" => "₹4.25 cr", "more_on_screen" => 4 },
  "empty"   => false                          # true when there is nothing at all: the card says "All clear"
}
```

`layout` and `flags` use exactly the shapes `JarvisReviewLayout` and `JarvisReviewPack::Builder#flag` already
produce, so `jarvis/_review_layout` draws them unchanged (`review` local = this hash).

## Where things live

- `app/packs/ai/jarvis/services/jarvis_brief.rb` (+ `jarvis_brief/*.rb` one file per section) — the data.
- `app/packs/ai/jarvis/views/jarvis/_brief_card.html.erb` — header, `_review_layout`, Ask next chips, footer.
- `JarvisBriefingTool` — `read_briefing` returns `screen_html` (the card, slot `deep`) and the spoken hash.
- `jarvis_controller.js` — `askNext` action (a chip types its question and sends it, as Brief me does).
- `JarvisBriefingsController#show` with `format.pdf` — the PDF (`WithTrustedPdfHost#render_pdf`).

## Large tables

`capital_remittances`, `capital_distribution_payments`, `documents` are large: aggregate in SQL (`sum`, `count`,
`group`), `limit` every list, `select`/`pluck` only needed columns, `exists?` not `present?`.

## Built (data half) - decisions the design did not cover

- `JarvisBrief` is a **module** (not a class): inside a class `class JarvisBrief::Context` would reopen a top-level `Context` if one ever
  exists. `config/application.rb` excludes `/jarvis_brief/` from the autoload roots (like `jarvis_review_pack/`), otherwise every file
  in it would be expected to define a top-level constant.
- Compliance duties have no `fund_id`, so the policy scope alone shows every fund of the firm; `JarvisBrief::Context#duties` also keeps
  only funds in `ComplianceAccess.fund_ids(user)`. A user without the compliance module sees none.
- "Draft reminders" is offered only when `entity.permissions.enable_agent_outbox?` (the check `JarvisToolAllowlist` uses).
- "Going well" finds calls from the window's payments (ids only), then keeps those now fully collected.

## Tuned on real data (19 Dec 2026)

Built for two firms on the dev copy of production before hand-over:

- **Overdue calls**: Needs you lists calls overdue within the last 180 days (`OverdueCalls::RECENT_DAYS`), newest first. Older
  calls still short (one firm had 53 from 2018–2020) are one Data issues line: an unclosed ledger, not a morning chase.
  Repeated call names ("Drawdown 1" in two funds) carry the fund name.
- **Going well** names at most 3 calls, then "N more calls fully collected".
- **Late KPI reports**: 1–4 quarters behind only (`Portfolio::LATE_QUARTERS`); a company silent for longer is most likely exited.
- The review-only "What changed since your last review" strip is hidden on the brief (`"brief" => true`); New badges do that job.
- On screen each table shows `JarvisReviewLayout::CARD_ROWS` and "See all N in the PDF"; the PDF has every stored row.

## Corrected and extended (22 Dec 2026)

This section replaces the rules above where they differ. Background: [40 CFO and operations questions](jarvis_40_cfo_ops_questions.md).

| Part | Rule now |
|---|---|
| Overdue calls | `CapitalRemittance.late`: approved calls only, and unverified money is not owed. The tile covers every late call; those over 180 days late are one Data issues line with the amount |
| Money moved, Going well | By `payment_date`. "Since your last brief" takes payments entered since then and paid no more than `BACKDATE_DAYS` before it |
| Expired KYC | High only if the investor still owes on an approved call |
| Distributions | Amount still to pay is shown. Older than 90 days: one Data issues line |
| Received, not verified (`UnverifiedMoney`) | Medium, with the amount and the investors |
| Side letters and register items (`Deadlines`) | High when past the date, one flag for each kind. Those ahead are in Coming up. Source: `FundDeadlines` |
| Approvals and tasks (`MyWork`) | Medium. Approvals only for an approver, by the rule of `list_approvals` |
| Coming up | A call not approved yet says so |
| Ask next | Each section's own question first, then the further ones; still at most five |

## Look

Jarvis output follows the user's Layout setting (Settings › Layout → `[data-density]`, `custom/layout.scss`): tables are the
app's `.table`, cards the theme's `.card-body`, and the review/brief layout's own gaps and paddings are CSS variables keyed to
the same attribute. Key numbers are `NumberStatsComponent` stat cards, coloured by tone.
