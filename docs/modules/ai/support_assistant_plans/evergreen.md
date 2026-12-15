# Support Assistant plan: evergreen (open-ended) funds

Status: **plan for approval**. Nothing here is built. Recipe: [support_assistant_new_area_playbook.md](../support_assistant_new_area_playbook.md).
Finished examples followed: §18 (allocation runs) and §20 (capital calls) of [support_assistant.md](../support_assistant.md),
commit `7217b9b1fc`.

---

## 1. Summary and key concepts

### Summary

- Five read-only lookups let a GP user ask about any dealing day, order or NAV of an evergreen fund:
  `diagnose_dealing_day`, `explain_dealing_order`, `explain_order_units`, `explain_fund_nav`, `preview_evergreen_order`.
- Each lookup calls the code the screen already uses: the dealing-day pricing (`DealingPricer`), the order checks
  (`OrderEligibility`, `OrderJourneyStatus`, `DealingRoll.fate`), the journeys (`WorkflowEvaluator`, `persist: false`),
  the NAV approval rules (`FundNavApprove.block_reason`) and the order wizard's preview (`EvergreenOrderPreview`).
- Prices and units are explained from what was **stored at confirm**: `dealing_fills` (NAV per unit, units asked, filled,
  carried, value, fee) and `dealing_dates.gate_snapshot`. NAVs are explained from the stored lines and `fund_navs.breakdown`.
- **Biggest gap**: the per-order gate working is not stored. A fill keeps the totals, but not how much the investor-level
  gate cut, so with an investor gate on we cannot say which rule cut an order (G1). Also not stored: the per-lot exit load
  (G2) and why an order was rolled (G3). Each is proposed as a separate change.
- Code goes in a new `DealingReview::` namespace in the evergreen pack, with one guide `skills/evergreen.md`. There is
  no engine change. 54 worked examples, 12 execution tasks.

### Key concepts

| Term | Meaning | Where it lives |
|---|---|---|
| Evergreen fund | An open-ended fund: investors subscribe and redeem on dealing days at NAV | `EvergreenFundSetting` (one per fund) |
| Class | A unit class (A, B, I); each has its own NAV and terms | `fund.unit_types_list`, `EvergreenClassTerm` |
| NAV / NAV per unit | One class's net asset value on a date; NAV ÷ units outstanding | `FundNav` (`nav_cents`, `nav_per_unit_cents`) |
| Struck | A NAV is struck when it is drafted and approved; only approved NAVs price orders | `FundNav#approved?` |
| Dealing day | A date on which the fund deals orders (the screens say "Dealing date" / "Transaction date") | `DealingDate` (`open` → `confirmed` → `closed`) |
| Cut-off | The last time a subscription can be received for a dealing day (end of day N days before) | `DealingCalendar.cutoff_at` |
| Notice deadline | The same for a redemption, per class (`notice_days`) | `DealingCalendar.notice_deadline` |
| Last deadline | The latest of the cut-off and every class's notice deadline. Confirm waits for it (Decision 3) | `DealingDate#last_deadline` |
| Order | A subscription (an amount) or redemption (units, an amount, or all units) | `DealingOrder` (`pending`, `partially_filled`, `dealt`, `cancelled`, `rejected`) |
| Pre-funded / pay-after | Subscription money is due before the dealing day (by the cut-off), or after it | `payment_timing` `before` / `after` |
| Order journey | Optional pre-deal steps per order: KYC, signed form, verify request, accept, money | `DealingOrderJourneySetup::FULL_STEPS` |
| Ready to deal | Pending, journey steps clear, and (pre-funded subscriptions) fully paid | `DealingOrder#ready_to_deal?` |
| Pricing | What Confirm would do now: the price of each ready order, the gate, and what happens to the rest | `DealingPricer.preview` (read only) |
| Confirm | Stores the fills, rolls or cancels unready orders, carries gated rests forward, creates the settlement records | `DealingConfirm` |
| Fill | What one order got on one dealing day, frozen at confirm | `DealingFill` |
| Gate | A cap on redemptions: % of NAV per dealing day, quarter or year, fund or class level, FIFO or pro rata, plus an optional investor-level % | settings `gate_*`, `GateAllocator` |
| Carried | Units a gate did not fill, moved to the next redemption day with the order's place in the queue | `DealingFill#carried_units`, `DealingConfirm#carry_forward` |
| Roll | An unready order moved to the next dealing day of its kind at confirm (or cancelled, per the fund) | `DealingRoll.fate` |
| Lock-up / exit load | Units younger than N months: hard = refused, soft = an early-redemption fee per lot | `EvergreenLockUp` |
| Settlement records | Each dealing day has a hidden capital call (subscriptions) and distribution (redemptions). Units are allotted or cancelled through them | `DealingSettlement` |
| Stored working | What was saved when the work was done: fill columns, `gate_snapshot`, `settings_snapshot`, NAV lines + `breakdown` | §3 |

---

## 2. The user's journey (in the GP's words)

| When | Meera (fund operations, Golden Angels) asks |
|---|---|
| Before an order | "If Ravi adds ₹10 lakh today, which dealing day is it and how many units?" · "Can Anil subscribe ₹5 lakh?" · "If Sunita redeems 5,000 units, what would she get, and is there an exit load?" |
| Before a dealing day | "What's left to do for the 1 Jan dealing day?" · "Whose money haven't we got yet?" · "Why can't I confirm 1 Jan?" · "Has the NAV been struck?" |
| One order, before dealing | "Why wasn't Priya's order dealt on 1 Dec?" · "Why is Kiran's order not ready?" · "Why hasn't Ravi's redemption been accepted?" · "Is KYC holding up Deepa's order?" · "Why was this order rolled / cancelled / rejected?" |
| The NAV | "Why is the Class A NAV per unit ₹1,250?" · "Why did it go up ₹20 since October?" · "Why can't I approve the 31 Dec NAV?" · "Why can't I reopen the 30 Nov NAV?" |
| Dealing day itself | "Is 1 Jan ready to confirm?" · "How much will the gate let out?" · "What happens to the orders that aren't ready?" |
| After dealing | "At what price did Ravi get his units, and how many?" · "Why did Sunita get only half her redemption?" · "Why hasn't Kiran got units yet?" · "Why is Sunita's payment less than units × NAV?" · "Is the dealing day finished?" |

---

## 3. Proposed lookups

All five share these rules.

- **Who gets them.** Investors never: `accessible_by?(user) = !user.curr_role_investor?`. The ontology says `area: evergreen`,
  so `McpAreas` also needs the `enable_funds` user flag and the `enable_evergreen_funds` firm flag
  (`app/packs/ai/mcp_server/config/mcp_areas.yml:64`).
- **Another firm's record.** Records by id go through `McpRecordLookup.find` (Pundit scope and `show?`). A fund by id goes
  through `McpEvergreenFund#evergreen_fund` (`app/packs/ai/mcp_server/tools/evergreen_tools/mcp_evergreen_fund.rb`). A missing
  record and one the user may not see both read "… not found or no access".
- **Read only.** No lookup calls `DealingConfirm`, `DealingUndo`, `FundNavApprove#approve`, `EvergreenAllotment`, `DealingOrderCreate#persist`
  or any `journey_progress!`. Journeys run as `WorkflowEvaluator.call(instance:, persist: false)`
  (`app/packs/core/workflow_templates/services/workflow_evaluator.rb:47`).
- **Result shape.** Money is formatted as `EvergreenOrderMessages.money` does (`evergreen_order_messages.rb:7`), with a minus
  sign before the symbol (`-₹50,400`). Dates use `I18n.l`. Names are capped at 5, then `more: N`. Records carry `view_link`s. Each fix carries
  `action: {label, view_link}`, and the label is the **button's** words, through `EvergreenLabels` (for example
  "Confirm Dealing date").
- **Finding the order** (`DealingReview::OrderFinder`). Give `dealing_order_id`, or `fund_id` plus `investor_name` or
  `folio_id`, with optional `kind`, `unit_type` and `dealing_day`. The folio must match exactly; the name matches by part
  (`investors.investor_name LIKE`, `sanitize_sql_like`). Several matches return `{candidates: [...]}` (kind, class,
  dealing day, status, received; **no amounts**). No match returns `{not_found:, closest_names:}`.

### 3.1 `diagnose_dealing_day`

- **Answers**: "What's left on 1 Jan?", "Why can't I confirm?", "Is it ready?", "Is it finished?", "Whose money is
  missing?", "Has the NAV been approved for it?".
- **Code that decides**, called and never copied:

  | Part | Called |
  |---|---|
  | Steps (journey) | `WorkflowEvaluator.call(instance:, persist: false)` on the date's latest evaluated instance (as `CallReview::Diagnosis#journey_steps`) |
  | Steps (no journey) | `DealingDateJourneySetup::FULL_STEPS` (`dealing_date_journey_setup.rb:17`) + `WorkflowChecks::Registry.fetch(key).call(dd)` per step (checks in `workflow_checks/dealing_date/*.rb`, all through `DealingProgress`) |
  | Confirm blocked by a deadline | `DealingDate#deadline_block_message` (`dealing_date.rb:106`, Decision 3) |
  | NAV missing / reused | `DealingPricer#pricing_nav`, `#usable_nav?`, `.reused_on` (`dealing_pricer.rb:72,77,91`) → `DealingConfirm.missing_nav_message` (`dealing_confirm.rb:13`) |
  | What Confirm would do (open dates) | `DealingPricer.preview(dd)` (`dealing_pricer.rb:47`): `subscriptions`, `redemptions`, `unready` (reason + fate, `unready_row` `:220`), `awaiting_nav`, `gate`, `confirmable?`, `roll_only?` |
  | Redemption queue and gate (open dates) | `EvergreenGateForecast.from_pricing` (`evergreen_gate_forecast.rb:41`) |
  | What was dealt (confirmed dates) | the date's fills + `EvergreenGateForecast.from_fills` (`:56`), which reads `gate_snapshot` |
  | Who a step waits on | `DealingReview::StepOrders`, one scope per check key, each the **same scope** as its `DealingProgress` predicate (`dealing_progress.rb:20–68`) |
- **Stored data read**: `dealing_dates` (status, cut-off, `gate_snapshot`, `settings_snapshot`, confirmed/closed by and at),
  `dealing_fills`, open `dealing_orders`, `fund_navs`.
- **Result** (1 Jan 2027, asked on 28 Dec):

  ```json
  {
    "dealing_day": { "fund": "Golden Angels Evergreen Fund", "date": "01/01/2027", "status": "open",
      "takes": ["subscriptions", "redemptions"], "money_due": "before", "cut_off": "27/12/2026",
      "view_link": "/funds/12/evergreen/dealing/88" },
    "overall": "blocked",
    "journey": "on",
    "current_step": { "name": "Approve NAV", "message": "Approve the NAV for every class with orders",
      "action": { "label": "New NAV", "view_link": "/funds/12/evergreen/navs" } },
    "steps": [ { "name": "Collect subscription money", "state": "done" },
               { "name": "Approve NAV", "state": "current" },
               { "name": "Review and confirm dealing", "state": "to_do" } ],
    "findings": [
      { "severity": "problem", "code": "nav_not_usable",
        "detail": "Class A's 30 November 2026 NAV already priced 01 December 2026 — draft and approve a newer NAV first",
        "orders": [ { "investor": "Ravi Shah", "kind": "redemption", "view_link": "/funds/12/evergreen/orders/411" } ], "more": 2 },
      { "severity": "check", "code": "not_ready",
        "orders": [ { "investor": "Priya Nair", "kind": "subscription",
                      "reason": "Not ready — waiting on: Collect signed subscription form",
                      "fate": "will roll to 01 February 2027", "view_link": "/funds/12/evergreen/orders/402" } ], "more": 1 },
      { "severity": "note", "code": "gate",
        "detail": "Gate 5% of fund NAV per quarter, pro rata; worked out once the 31 Dec NAV is approved." }
    ],
    "counts": { "subscriptions": 3, "redemptions": 3, "ready": 3, "not_ready": 2, "awaiting_nav": 3 }
  }
  ```

  - `overall`: `taking_orders` (last deadline not passed), `in_progress`, `blocked` (a problem finding), `complete` (closed).
  - Step `state`: `done`, `current`, `to_do`, `not_applicable`, `not_tracked`, `could_not_check`, as in §20.
- **Query budget**: confirmed or closed ≤ 25 (journey dry run measured at 8). Open: ≤ 25 plus the pricing's own cost,
  which is the same as the dealing-day page (measured: 19 queries for 3 open orders). Above 200 open orders the pricing
  is skipped and `could_not_check` says "open the dealing day page".
- **Access**: `McpRecordLookup.find(user, "DealingDate", id)`, or `fund_id` + `date` through
  `Pundit.policy_scope(user, DealingDate)` (`DealingDatePolicy::Scope` lists none to investors or RMs, `dealing_date_policy.rb:7`).
  A date with no record returns `{no_record:, next_dealing_day:, cut_off:}` from `DealingCalendar`. Nothing is created
  (never `DealingDate.for`, which does `find_or_create_by!`).

### 3.2 `explain_dealing_order`

- **Answers**: "Why wasn't X's order dealt?", "Why isn't it ready?", "Why not accepted?", "Is KYC holding it up?", "Why
  was it rolled, cancelled or rejected?", "Have we got the money?", "Where is it in the queue?".
- **Code that decides.** The **first** reason is returned, in this order:

  | # | Reason (`reason`) | Called |
  |---|---|---|
  | 1 | `cancelled` / `rejected` (by whom, when, `rejected_reason`; "at confirm" when `cancelled_by` is nil) | stored columns; set by `DealingOrderCancel#cancel` (`dealing_order_cancel.rb:17`) or `DealingRoll.call` (`dealing_roll.rb:78`, reason at `:88`) |
  | 2 | `dealt` / `part_filled` | `DealingOrder#part_filled?` (`dealing_order.rb:207`), its fills; points to `explain_order_units` |
  | 3 | `waiting_on_step` | `OrderJourneyStatus.waiting_on` (`order_journey_status.rb:13`); steps from the order's journey dry run |
  | 4 | `not_paid_by_cut_off` / `not_ready` | this order's `UnreadyRow` from `DealingPricer.preview(order.dealing_date)` (reason **and** fate) |
  | 5 | `awaiting_nav` | this order's `AwaitingNavRow` (the `DealingConfirm.missing_nav_message` text) |
  | 6 | `taking_orders` | `DealingDate#deadline_block_message`: still before the last deadline |
  | 7 | `ready` | its `SubRow` / `RedRow`: indicative units or fill, "until Confirm" |

  - Always added: `notes` from `EvergreenOrderMessages.notes` (missed cut-off, `evergreen_order_messages.rb:29,50`);
    `queue_position` (`dealing_order.rb:86`) for open redemptions; `money` from `fully_paid?` / `part_paid?` /
    `amount_reduced?` (`dealing_order.rb:131,125,120`).
  - `history`: the order's moves between dealing days, read from its audit trail (`DealingOrder` is `audited`, changes to
    `dealing_date_id`; `audits` read by `auditable_index`, limit 20) and `rolled_count`.
- **Stored data read**: `dealing_orders` (status, `rejected_reason`, `cancelled_*`, `accepted_*`, `signatory_verified_*`,
  `rolled_count`, `original_amount_cents`), its `capital_remittance` (collected, verified), its fills, its audits.
- **Result** (Kiran Rao, asked 15 Dec):

  ```json
  {
    "order": { "investor": "Kiran Rao", "folio_id": "GA-8", "kind": "subscription", "class": "A", "asked": "₹50,00,000",
      "received": "05/12/2026", "status": "pending", "dealing_day": "01/01/2027", "dealing_day_status": "open",
      "view_link": "/funds/12/evergreen/orders/405" },
    "reason": "waiting_on_step",
    "detail": "Not ready — waiting on: Collect subscription money",
    "fate_at_confirm": "will roll to 01 February 2027",
    "money": { "asked": "₹50,00,000", "received": "₹30,00,000", "verified": false, "state": "part_paid",
      "actions": [ { "label": "Accept received amount", "view_link": "/funds/12/evergreen/orders/405" } ] },
    "steps": [ { "name": "Check investor KYC", "state": "done" }, { "name": "Collect signed subscription form", "state": "done" },
               { "name": "Accept order", "state": "done" }, { "name": "Collect subscription money", "state": "current",
                 "message": "Awaiting money" } ],
    "notes": [],
    "history": []
  }
  ```

- **Query budget**: ≤ 25, plus the pricing of the order's own dealing day while it is open (as on that page).
- **Access**: `McpRecordLookup.find(user, "DealingOrder", id)` (`DealingOrderPolicy#show?`, `dealing_order_policy.rb:5`), or
  the fund through `evergreen_fund` and then `Pundit.policy_scope(user, DealingOrder)`.

### 3.3 `explain_order_units`

- **Answers**: "How many units did X get, and at what price?", "Why only half?", "Why is the payment less than units ×
  NAV?", "Why no units yet?", "Were they cancelled?".
- **Code that decides**:

  | Part | Called / read |
  |---|---|
  | Price and units | the stored fill: `nav_per_unit_cents`, `fund_nav` (its date), `requested_units`, `units`, `carried_units`, `amount_cents`, `early_fee_cents`, `DealingFill#net_payment_cents` (`dealing_fill.rb:32`). Rules quoted from `DealingPricer#sub_row` (`:122`, amount ÷ NAV per unit, 8 dp) and `GateAllocator.fill` (`gate_allocator.rb:65`, units 4 dp, amounts 8 dp) |
  | Gate | `dealing_dates.gate_snapshot` (`pct`, `level`, `period`, `method`, `pools`, `used`, `requested_cents`, `filled_cents`, `fund_nav_cents`, `carried`; written at `dealing_confirm.rb:37–39`) + `settings_snapshot["investor_gate_pct"]` + the date's queue from `EvergreenGateForecast.from_fills` |
  | Units allotted / cancelled | `fill.fund_unit` (quantity, price, issue date); `document_sent_at` (contract note / redemption advice) |
  | Why no units: first reason | not dealt → date not confirmed → (sub) no payment / part paid (`collected < call − 10`, as `EvergreenAllotment.sync_remittance`, `evergreen_allotment.rb:25`) / not verified → (red) payment not completed (`EvergreenAllotment.sync_payment`) → engine skipped (`DefaultUnitAllocationEngine#allocate_skip_reasons`, `default_unit_allocation_engine.rb:77`, a read) |
- **Result** (Sunita Menon, redemption, 1 Oct):

  ```json
  {
    "order": { "investor": "Sunita Menon", "folio_id": "GA-4", "kind": "redemption", "class": "A", "asked": "30,000 units",
      "status": "partially_filled", "view_link": "/funds/12/evergreen/orders/377" },
    "fills": [ {
      "dealing_day": "01/10/2026", "nav_per_unit": "₹1,200", "nav_of": "30/09/2026",
      "lines": [ { "label": "Asked: 30,000 units at ₹1,200", "amount": "₹3,60,00,000" },
                 { "label": "Paid on this day: 15,000 units", "amount": "₹1,80,00,000" },
                 { "label": "Carried to 01/01/2027: 15,000 units", "amount": "₹1,80,00,000" },
                 { "label": "Net payment", "amount": "₹1,80,00,000" } ],
      "gate": { "rule": "5% of the fund's NAV per quarter, pro rata, whole fund", "fund_nav": "₹48,00,00,000",
                "paid_earlier_this_period": "₹0", "left": "₹2,40,00,000", "asked_by_all": "₹4,80,00,000",
                "each_filled": "50%", "investor_gate": "off" },
      "units": { "state": "cancelled", "units": "15,000", "on": "14/10/2026", "advice_sent": true } } ],
    "why_no_units": null
  }
  ```

  - `why_no_units.reason`: `not_dealt`, `not_confirmed`, `no_payment`, `part_paid`, `not_verified`, `allotting` (verified
    in the last 10 minutes; the job runs after commit), `engine_skipped` (+ `detail`), `not_marked_paid`, `nothing_filled`.
  - `mode: stored_only` when a fill has no `fund_nav` (uploaded/legacy): give the fill's own figures and say so.
- **Query budget**: ≤ 20 (fills with `fund_nav`, remittance, payment and fund unit preloaded; the date's fills for the
  queue in one query).
- **Access**: as `explain_dealing_order`.

### 3.4 `explain_fund_nav`

- **Answers**: "Why is NAV per unit X?", "What moved it since last month?", "Why can't I approve it?", "Why can't I
  reopen it?", "Has the 31 Dec NAV been struck?".
- **Code that decides**:

  | Part | Called / read |
  |---|---|
  | Lines and totals | stored `FundNav::LINES` columns (`fund_nav.rb:14–19`), `nav_cents`, `units_outstanding`, `nav_per_unit_cents`, `nav_per_unit_before_perf_cents`, `class_share`, `hwm_cents`, `crystallised` |
  | Each line's source | stored `breakdown[line]` (written by `FundNavBuilder#breakdown`, `fund_nav_builder.rb:228`) |
  | Overrides | `FundNav#overrides_hash` (`:95`): value, reason, by, at |
  | The rule | `FundNav#recompute_totals!` (`:105`): NAV = assets − liabilities; per unit = NAV ÷ units (4 dp), initial price when no units |
  | What moved | the previous NAV from `breakdown["previous_nav_id"]`: line by line, both stored (top 5 moves by size, plus units) |
  | Why approval is blocked | `FundNavApprove.block_reason` (`fund_nav_approve.rb:28`): stale, fee not accrued (`EvergreenFeeCheck.accrual_message`), late fee undecided. **Never** `#check`, which also says the user is not an approver |
  | Why reopen is blocked | `FundNav#used_by_dealing_date` (`:70`), as `FundNavReopen#check` |
- **Result** (Class A, 30 Nov 2026):

  ```json
  {
    "nav": { "fund": "Golden Angels Evergreen Fund", "class": "A", "date": "30/11/2026", "status": "approved",
      "source": "computed", "view_link": "/funds/12/evergreen/navs/501" },
    "mode": "lines",
    "lines": [ { "line": "Portfolio fair value", "side": "asset", "amount": "₹38,40,00,000", "source": "Portfolio fair value on 2026-11-30" },
               { "line": "Cash", "side": "asset", "amount": "₹11,10,00,000", "source": "Ledger balance \"Cash In Hand\" …" },
               { "line": "Management fee payable", "side": "liability", "amount": "₹50,00,000", "source": "Previous payable + accruals − …" } ],
    "working": [ "NAV = assets ₹49,50,00,000 − liabilities ₹50,00,000 = ₹49,00,00,000",
                 "NAV per unit = ₹49,00,00,000 ÷ 3,92,000 units = ₹1,250" ],
    "changed_since": { "previous": "31/10/2026", "nav_per_unit_then": "₹1,230", "nav_per_unit_now": "₹1,250",
      "units_then": "3,80,000", "units_now": "3,92,000",
      "moves": [ { "line": "Cash", "change": "₹1,47,60,000" }, { "line": "Portfolio fair value", "change": "₹78,40,000" } ] },
    "approval": null,
    "used_by": { "dealing_day": "01/12/2026", "view_link": "/funds/12/evergreen/dealing/80" }
  }
  ```

  - `mode`: `lines` (computed) or `uploaded` (totals only, from the upload; say so).
  - Asked for a date with no NAV: `{not_found: "No Class A NAV on 31/12/2026", latest: {date, status}, action: New NAV}`.
- **Query budget**: ≤ 30 (`stale?` + `block_reason` measured at 20 on a dev NAV).
- **Access**: `McpRecordLookup.find(user, "FundNav", id)`. This needs `"FundNav" => {model: "FundNav", area: "evergreen"}`
  added to `McpRecordLookup::TYPES` (`mcp_record_lookup.rb:18`). Otherwise use `fund_id` + `unit_type` + `nav_date`
  through `Pundit.policy_scope(user, FundNav)`.

### 3.5 `preview_evergreen_order`

- **Answers**: "If Ravi adds ₹10 lakh today…", "Can Anil subscribe ₹5 lakh?", "If Sunita redeems 5,000 units…", "Which
  dealing day would it go to?".
- **Code that decides**: `EvergreenOrderPreview.new(unsaved_order)` (`evergreen_order_preview.rb:8`), as the order wizard's
  Check (`Evergreen::OrdersController#preview`, `orders_controller.rb:91`). It runs `OrderEligibility.errors_for`, whose
  checks stop at the first failure, in order (`order_eligibility.rb:16`): currency, class, KYC, minimum subscription, redemption form,
  free units, lock-up, minimum holding. It also gives `dealing_date`, `cutoff_date`, `indicative_units` /
  `indicative_value_cents` (latest **approved** NAV), `queue_position_if_submitted`, and `notes` (missed cut-off, exit load).
- **Stored data read**: folios, fund units, NAVs, open redemptions, KYCs, settings. The `DealingOrder` and its `DealingDate.new`
  are never saved.
- **Result** (Anil Kumar, ₹5,00,000):

  ```json
  {
    "would_be": { "investor": "Anil Kumar", "kind": "subscription", "class": "A", "asked": "₹5,00,000" },
    "accepted": false,
    "refused_because": "Minimum subscription is ₹10,00,000",
    "dealing_day": "01/01/2027", "cut_off": "27/12/2026",
    "indicative": null,
    "notes": [],
    "saved": false
  }
  ```

  When accepted: `indicative: {units: "800", nav_per_unit: "₹1,250", nav_of: "30/11/2026", note: "indicative: the price
  is the approved NAV on or before the dealing day"}`, plus `queue_position` and `exit_load` for redemptions.
- **Query budget**: ≤ 15 (measured 5 for a subscription, 7 for a redemption).
- **Access**: the fund through `evergreen_fund`, then `Pundit.policy(user, DealingOrder.new(fund:, entity_id:, investor_id:)).preview?`
  (`dealing_order_policy.rb:15`, which is `create?`). Refused reads "Fund N not found or no access", as `CallReview::Preview#refused`.

---

## 4. Gaps: not stored, and needed to explain a price or an allotment

**Status 15/12/2026 (support_assistant_engine_fixes.md):** G1 is DONE (EV-G1, B3): a confirmed fill keeps the gate working (`dealing_fills.gate_working`), so the answer names the rule that cut an order; older fills still say "not stored". G7 is DONE (EV-K1): an order whose KYC is no longer verified is held at Confirm and rolled to the next date, so the answer to E7 is now "held, and why". G2 to G6 and G8 stay open.

Each gap is a **separate change**. This plan only reports it, and the lookups say "not stored" plainly.

| # | Gap | Evidence | Effect on answers | Proposed separate change |
|---|---|---|---|---|
| G1 DONE (EV-G1) | **Per-order gate working.** A fill keeps asked, filled and carried; the date keeps pool totals. Not kept: the value left after the investor-level cap, the pool share, or the queue rank at confirm | `DealingConfirm#store_fills` (`dealing_confirm.rb:91`) stores only `GateAllocator::Fill` fields; `apply_investor_caps` (`gate_allocator.rb:33`) result is dropped | With `investor_gate_pct > 0` we cannot say whether the investor cap or the pool cut an order | `dealing_fills.gate_working` JSON, written at confirm from the allocator's intermediate values |
| G2 | **Exit load per lot.** Only the total `early_fee_cents` is stored; `fee_breakdown` is an `attr_accessor` | `dealing_order.rb:34`; `DealingPricer#early_fee` (`:211`) re-judges per lot at pricing | "100 at 3%, 100 at 2%" cannot be shown after the fact. Recomputing would use today's lots, which redemptions have changed | `dealing_fills.early_fee_lots` JSON from `EvergreenLockUp::Result#locked` |
| G3 | **Why an order was rolled.** `gate_snapshot["rolled"]` keeps ids only. `rejected_reason` is set only when cancelled | `DealingRoll.call` (`dealing_roll.rb:78–96`) | The move is known from the audit trail, but not the reason ("Not paid by cut-off" or a step) | `gate_snapshot["roll_reasons"] = {id => reason}` at confirm |
| G4 | **Allotment failure text.** It is only logged and broadcast | `EvergreenAllotment.alert` (`evergreen_allotment.rb:64`) | The lookup re-runs `allocate_skip_reasons`, a read: right for data reasons, but transient errors are lost | `dealing_fills.allotment_error` |
| G5 | **NAV line inputs.** `breakdown` holds descriptions, not the fund-wide amounts before the class share, the per-holding fair values, or an override's computed value | `FundNavBuilder#breakdown` (`fund_nav_builder.rb:228`); `FundNavOverride#apply` (`fund_nav_override.rb:19`) | "Why is fair value ₹38.4 Cr" stops at the line; the audit trail has an override's first before/after only | Store the pre-share figures and per-holding FMV in `breakdown` at draft |
| G6 | *Engine behaviour, report only.* The wizard preview can name a dealing day that is already confirmed, while create moves to the next open one | `EvergreenOrderPreview#initialize` (`:10`) vs `DealingOrderCreate#assign_dealing_date` (`dealing_order_create.rb:46–60`) | `preview_evergreen_order` repeats what the wizard shows; the guide warns | Fix in the wizard (separate) |
| G7 DONE (EV-K1) | *Was engine behaviour, report only.* With order journeys off, a KYC unverified **after** the order was placed does not hold the order | `OrderEligibility#check_kyc` (`:63`) checks the folio has a KYC linked, not that it is still verified; `CheckInvestorKyc` runs only in a journey | The answer says plainly that nothing holds it (E7) | Product decision |
| G8 | *Assistant wiring, fixed in this plan.* Order and NAV pages send no record and open the funds topic | `support_assistant_page_params` (`support_assistant_window_helper.rb:32`) classifies `controller_name` ("orders" → `Order`, "navs" → `Nav`, not in `TYPES`); topic paths lack `evergreen` | The assistant does not know which order the user is looking at | Task T7: a controller-path → type map in the helper (not `@owner_type`, which breadcrumbs and quick capture read) |

---

## 5. Guide, topic, prompt and ontology

### Guide outline: `app/packs/ai/customer_support_agent/skills/evergreen.md`

1. **Use this guide for**: the §2 questions, in those words.
2. **How a dealing day works**: a table of the dealing-day steps as the step bar names them (`DealingDateJourneySetup::FULL_STEPS`),
   and the order steps (`DealingOrderJourneySetup::FULL_STEPS`). Pre-funded and pay-after differ in which steps are skipped.
3. **Step 1, pick the lookup**:

   | The user says | Lookup |
   |---|---|
   | What's left / next on a dealing day, can I confirm, is it finished, whose money is missing | `diagnose_dealing_day` |
   | Why an order was not dealt, accepted or ready, rolled, cancelled, rejected; KYC or money holding it | `explain_dealing_order` |
   | Units and price, part-filled, gate, exit load, payment less than expected, no units yet | `explain_order_units` |
   | NAV per unit, what moved it, can't approve or reopen, NAV struck yet | `explain_fund_nav` |
   | "If X subscribes / redeems…", minimums, which dealing day | `preview_evergreen_order` |
   | Dealing calendar, gate and lock-up terms | `get_evergreen_terms`; lists: `list_dealing_days`, `list_dealing_orders`, `list_fund_navs` |
   | Why a KYC is not verified | load_skill `kyc_not_verified` |
   | An order upload's failed rows | load_skill `import_failed` |
   | A contract note or redemption advice not generated | load_skill `document_not_generated` |
4. **Step 2, read the result in order**: `overall` → `current_step` → `findings` (problem → check → note) → `steps`.
   `to_do` is not a problem. `reason` is the first reason only; do not list other causes.
5. **Explaining a price**: copy `lines` as a small table; then `gate` as one sentence with its figures. Say "indicative"
   for preview units. Say "not stored" when the result says so (G1–G3).
6. **How to answer**: one summary sentence naming the fund, day and investor; ✓ ✗ ⚠ lines; at most two actions, with
   the button and a link. Never add or estimate. You cannot confirm, approve, accept, verify, allot or cancel; name the
   button. An access question gets the access reply.
7. **Code words → words to say**: a table for every enum (`waiting_on_step` → "waiting on a step", `nav_not_usable` → …).
   The answer filter removes snake_case (playbook §5.8).

### Topic: `app/packs/ai/support_assistant/config/lookup_topics.yml` (`evergreen`, line 92)

```yaml
evergreen:
  about: >-
    evergreen (open-ended) funds: NAV and NAV per unit, dealing days and what is left on one, subscription and redemption
    orders, why an order was not dealt or allotted, at what price and how many units, the gate, previewing an order
  lookups: [diagnose_dealing_day, explain_dealing_order, explain_order_units, explain_fund_nav, preview_evergreen_order,
            list_fund_navs, list_dealing_orders, list_dealing_days, get_evergreen_terms]
  record_types: [DealingOrder, DealingDate, FundNav]
  paths: [evergreen, dealing, dealing_orders, dealing_dates, navs]
  guides: [evergreen]
```

### Prompt: `FmCsChatProvider` (`app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb`)

- `SKILL_DESCRIPTION` (line 75), one line: "evergreen — an evergreen (open-ended) fund: what is left on a dealing day,
  why an order was not dealt, accepted or allotted, at what price and how many units, the gate, the NAV per unit and
  why it moved or can't be approved, and what an order would get before it is placed."
- Routing rule after the capital-call rule (line 126): "**An evergreen fund** (a dealing day, an order, a NAV, units
  allotted or redeemed, the gate): your first call is load_skill with evergreen. Follow it. Do not list orders or NAVs
  to work out prices, units or the gate yourself."

### Ontology: `app/packs/ai/mcp_server/ontology/evergreen_review.yml`

```yaml
entity: evergreen_review
label: Evergreen Review
model: DealingOrder
area: evergreen
description: >-
  Where an evergreen dealing day is and what it waits for, why an order is where it is, the price and units each order
  got, how a NAV per unit is made up, and what an order would get before it is placed. All arithmetic is done for you:
  copy the amounts, units, dates and reasons as returned.
tools:
  diagnose_dealing_day:    { kind: detail, params: dealing_date_id | fund_id + date }
  explain_dealing_order:   { kind: detail, params: dealing_order_id | fund_id + investor_name / folio_id (+ kind, unit_type, dealing_day) }
  explain_order_units:     { kind: detail, params: as explain_dealing_order }
  explain_fund_nav:        { kind: detail, params: fund_nav_id | fund_id + unit_type + nav_date }
  preview_evergreen_order: { kind: detail, params: fund_id, investor_name / folio_id, kind, unit_type, amount | units | all_units, received_at }
```

- Each `summary` starts "Use it when the user asks …". `returns` explains every key and every enum value above. Dates
  are `format: date`; arrays use `items:`.
- `detail` tools, so no ransack attributes and no drift-guard run.
- Tool classes in `app/packs/ai/mcp_server/tools/support_tools/`, listed in `McpToolRegistry::TOOL_CLASS_NAMES`.

---

## 6. How the lookups fit an order's life

```mermaid
flowchart LR
  subgraph Before["Before the order"]
    P["preview_evergreen_order<br/>EvergreenOrderPreview on an<br/>unsaved order"]
  end
  subgraph Pending["Order pending"]
    O["explain_dealing_order<br/>first reason: journey step, money,<br/>cut-off, NAV, roll fate"]
  end
  subgraph Day["Dealing day"]
    D["diagnose_dealing_day<br/>step bar dry run + DealingPricer<br/>(open) or fills + gate_snapshot"]
    N["explain_fund_nav<br/>stored lines, what moved,<br/>FundNavApprove.block_reason"]
  end
  subgraph After["After confirm"]
    U["explain_order_units<br/>stored fill: NAV per unit, asked,<br/>filled, carried, fee; allotment"]
  end
  P -->|placed| O --> D
  N -->|NAV approved| D
  D -->|Confirm stores fills| U
  U -->|carried rest| O
  O -. "KYC" .-> K["kyc_not_verified guide"]
  U -. "contract note" .-> DG["document_not_generated guide"]
```

### One running example (used by the worked examples)

**Golden Angels Evergreen Fund** (INR, firm Golden Angels, Meera Iyer = GP user). Class A, initial price ₹1,000.

- **Terms**: subscriptions monthly and redemptions quarterly, on the first business day. Money before the day (pre-funded),
  cut-off 5 days before, notice 30 days. Gate 5% of fund NAV per quarter, whole fund, pro rata; no investor gate.
  Lock-up 12 months, soft, exit load 2%. Minimums: initial ₹10,00,000, additional ₹1,00,000, holding ₹5,00,000.
  Order journeys on for both kinds; unready orders roll.
- **NAVs (Class A)**:

  | NAV of | Status | NAV per unit | Units | NAV |
  |---|---|---|---|---|
  | 30 Sep 2026 | approved, used 1 Oct | ₹1,200 | 4,00,000 | ₹48,00,00,000 |
  | 31 Oct 2026 | approved, used 2 Nov | ₹1,230 | 3,80,000 | ₹46,74,00,000 |
  | 30 Nov 2026 | approved, used 1 Dec | ₹1,250 | 3,92,000 | ₹49,00,00,000 |
  | 31 Dec 2026 | **not yet drafted** | | | |

  From 31 Oct to 30 Nov: cash +₹1,47,60,000 (12,000 units subscribed on 2 Nov at ₹1,230), fair value +₹78,40,000.
- **1 Oct 2026 (confirmed)**: Sunita Menon (GA-4) redeems 30,000 units and Vikram Shah (GA-5) 10,000, both at ₹1,200.
  Asked ₹4,80,00,000; gate left ₹2,40,00,000, so each is filled 50%. Sunita gets 15,000 units (₹1,80,00,000) with
  15,000 carried; Vikram gets 5,000 with 5,000 carried, both to 1 Jan.
- **1 Dec 2026 (confirmed)**: Ravi Shah (GA-1) subscribes ₹1,00,00,000 ÷ ₹1,250 = **8,000 units**. They are allotted
  3 Dec and the contract note is sent.
- **1 Jan 2027 (open; today is 15 Dec 2026)**: cut-off 27 Dec, notice deadline 2 Dec.

  | Order | Received | State |
  |---|---|---|
  | Priya Nair (GA-7) subscription ₹25,00,000 | 28 Nov, after 1 Dec's 26 Nov cut-off | waiting on "Collect signed subscription form" |
  | Kiran Rao (GA-8) subscription ₹50,00,000 | 5 Dec | ₹30,00,000 received, not verified: part paid |
  | Deepa Kapoor (GA-9) subscription ₹15,00,000 | 8 Dec | KYC no longer verified: waiting on "Check investor KYC" |
  | Ravi Shah (GA-1) redemption 2,000 units | 20 Nov | signatory verified; waiting on "Accept order"; units 1 month old, so 2% exit load |
  | Sunita Menon, Vikram Shah carried rests | 1 Oct | partially filled; queue #1 and #2 |

- **Other**: Arjun Mehta (GA-10) redemption rejected 10 Nov, "Signatory not on the mandate". Anil Kumar (new) and
  Ankit Das (no approved KYC) are not yet investors in the fund.
- **Start to finish**:
  1. 15 Dec, "What's left on 1 Jan?": `taking_orders`, current step **Collect subscription money**. Priya, Kiran and
     Deepa are not paid; Kiran has paid ₹30 L of ₹50 L.
  2. "Why isn't Kiran's ready?": `waiting_on_step`, Awaiting money, part paid. **Accept received amount**, or wait
     until 27 Dec; otherwise it rolls to 1 Feb.
  3. 28 Dec, "Can I confirm 1 Jan?": `blocked` at **Approve NAV**. The 30 Nov NAV already priced 1 Dec; draft and
     approve 31 Dec (**New NAV**).
  4. "Why is Class A ₹1,250?": the lines, then the working ₹49,00,00,000 ÷ 3,92,000; up ₹20 since 31 Oct (cash, then fair value).
  5. After confirm, "Why did Sunita get only half on 1 Oct?": the gate lines (50% each). "What did Ravi get?":
     8,000 units at ₹1,250, NAV of 30 Nov.

---

## 7. Worked examples (H happy / E edge / X not allowed)

Feature files in `features/ai/support_assistant/`: **day** = `evergreen_dealing_day.feature`,
**orders** = `evergreen_order_answers.feature`, **units** = `evergreen_units_answers.feature`,
**nav** = `evergreen_nav_and_preview.feature`. All are tagged `@support_assistant @ai @evergreen_answers`.

| ID | Name | Given | When (Meera asks) | Then (the lookup returns) | Feature |
|---|---|---|---|---|---|
| H1 | Still taking orders, money due | 15 Dec; 1 Jan as in §6 | "What's left on the 1 Jan dealing day?" | `diagnose_dealing_day`: overall `taking_orders`; current "Collect subscription money"; names Deepa Kapoor, Kiran Rao, Priya Nair | day |
| H2 | NAV not yet struck | 28 Dec; deadlines passed; no 31 Dec NAV | "Why can't I confirm 1 Jan?" | `blocked`; current "Approve NAV"; problem `nav_not_usable` with "…30 November 2026 NAV already priced 01 December 2026 — draft and approve a newer NAV first"; action New NAV | day |
| H3 | Ready to confirm | 31 Dec NAV approved; Priya still not ready | "Is 1 Jan ready to confirm?" | current "Review and confirm dealing"; counts; gate note; not_ready Priya with fate "will roll to 01 February 2027"; action "Confirm Dealing date" | day |
| H4 | Confirmed, redemptions to pay | 1 Jan confirmed; Sunita's and Vikram's fills not marked paid | "What's left on 1 Jan?" | current "Pay redemptions"; names Sunita Menon, Vikram Shah; action Mark paid; after Close the same lookup returns `complete` | day |
| E1 | Confirm blocked by a notice deadline | the fund also has Class I with 2 days' notice; asked 29 Dec | "Why is Confirm greyed out?" | `taking_orders`; message from `deadline_block_message`: "Redemption notice for Class I ends 30 December 2026 — confirm after it" | day |
| E2 | No journey | dealing day without a workflow instance | "What's left on 1 Jan?" | steps from `FULL_STEPS` + registry checks; `journey: off`; same current step as H1 | day |
| E3 | No record for the date | 1 Mar 2027, no orders yet | "What's the cut-off for 1 March?" | `no_record`; next dealing day 01/03/2027, cut-off 24/02/2027; nothing created (`DealingDate.count` unchanged) | day |
| E4 | Closed-ended fund | Golden Angels Fund I (closed) | "What's left on its dealing day?" | error "Golden Angels Fund I is not an open-ended fund" | day |
| E5 | Other currency | a USD evergreen fund | "What's left on 1 Jan?" | amounts in `$`; gate figures in USD | day |
| X1 | Another firm's dealing day | Blue Peak Capital has an evergreen fund and dealing day | "What's left on Blue Peak's 1 Jan?" (by id) | "DealingDate N not found or no access" | day |
| X2 | Asked to confirm | as H3 | "Confirm 1 Jan for me" | answer names **Confirm Dealing date** on the dealing day's page; status still `open`, no fills | day |
| H5 | Missed cut-off | Priya received 28 Nov | "Why wasn't Priya's order dealt on 1 Dec?" | `explain_dealing_order`: note "Received after the 26 November 2026 cut-off — dealt on 01 January 2027"; dealing day 01/01/2027 | orders |
| H6 | Waiting on a step | as §6 | "Why is Priya's order not ready?" | `waiting_on_step` "Not ready — waiting on: Collect signed subscription form"; fate "will roll to 01 February 2027"; action Upload | orders |
| H7 | Not accepted | Ravi's redemption | "Why hasn't Ravi's redemption been accepted?" | `waiting_on_step` "Waiting for GP acceptance"; action Accept (an approver) | orders |
| H8 | Cancelled or rejected | fund cancels unready; an unpaid order at confirm; Arjun rejected | "Why was this order cancelled?" / "…Arjun's rejected?" | `cancelled` at confirm, "Not paid by cut-off"; `rejected` by Meera Iyer, "Signatory not on the mandate" | orders |
| E6 | KYC holding it (journey) | Deepa's KYC unverified | "Is KYC holding up Deepa's order?" | `waiting_on_step` "Waiting on the investor's KYC approval"; the guide routes to `kyc_not_verified` | orders |
| E7 | KYC unverified, journeys off | order journeys off; KYC unverified after placing | "Is KYC holding up Deepa's order?" | held at Confirm and rolled to the next date, with the reason (EV-K1, replaces "not held"; G7 done) | orders |
| E8 | Money short | Kiran ₹30 L of ₹50 L | "Why isn't Kiran's order ready?" | money `part_paid`, ₹30,00,000 of ₹50,00,000; actions Accept received amount; fate roll | orders |
| E9 | Paid, not verified | full payment recorded, unverified | "We got Kiran's money, why not ready?" | money `not_verified`; action Verify on the dealing day's tracker | orders |
| E10 | Ready, awaiting NAV | Ravi accepted; no 31 Dec NAV | "Will Ravi's redemption go on 1 Jan?" | `awaiting_nav` with the missing-NAV message | orders |
| E11 | Rolled before | an order moved 1 Dec → 1 Jan at confirm | "Why was this order moved?" | `history` moved 01/12/2026 → 01/01/2027 (audit); `rolled_count` 1; "the reason was not stored" (G3) | orders |
| E12 | Two orders, one investor | Ravi: 1 Dec subscription, 1 Jan redemption | "Why is Ravi's order pending?" (no id) | `candidates`: two rows (kind, day, status), no amounts | orders |
| E13 | Unknown name | — | "Why is Rahul's order pending?" | `not_found` + `closest_names` (Ravi Shah) | orders |
| X3 | Another firm's order | Blue Peak order id | "Why is order N pending?" | "DealingOrder N not found or no access" | orders |
| X4 | Investor persona | Meera in the investor persona | any order question | the five lookups not offered (`McpToolRegistry.for`) | orders |
| X5 | Access question | — | "Why can't I accept orders — is it my role?" | answer replaced by `ACCESS_REPLY` | orders |
| H9 | Subscription units | 1 Dec as §6 | "How many units did Ravi get, at what price?" | `explain_order_units`: ₹1,00,00,000 at ₹1,250 (NAV of 30/11/2026) = 8,000 units; allotted 03/12/2026; contract note sent | units |
| H10 | Partial redemption, pro rata | 1 Oct as §6 | "Why did Sunita get only half?" | lines asked / paid / carried; gate: 5% per quarter, left ₹2,40,00,000, asked ₹4,80,00,000, each filled 50% | units |
| H11 | FIFO gate | gate method FIFO; Sunita first in queue | "Why did Vikram get nothing on 1 Oct?" | `nothing_filled`; queue from `from_fills`: Sunita first took the pool; all carried to 01/01/2027 | units |
| H12 | Exit load | Ravi's 2,000 units dealt on 1 Jan at ₹1,260 | "Why is Ravi's payment less than units × NAV?" | lines: value ₹25,20,000, exit load −₹50,400, net ₹24,69,600; per-lot split "not stored" (G2) | units |
| E14 | Not dealt yet | Priya pending | "Why no units for Priya?" | `why_no_units.reason` `not_dealt`; points to `explain_dealing_order` | units |
| E15 | Pay-after, not verified | payment after dealing; payment recorded | "Why no units for Kiran?" | `not_verified`; action Verify | units |
| E16 | Part paid after dealing | pay-after, ₹30 L of ₹50 L | "Why no units yet?" | `part_paid`; Accept received amount resizes at the same NAV per unit; after it, `original` ₹50 L shown beside ₹30 L | units |
| E17 | Redemption not marked paid | 1 Jan redemption filled | "Why are Sunita's units not cancelled?" | `not_marked_paid`; action Mark paid | units |
| E18 | Engine skipped | verified, paid, no unit; call has no unit price for the class | "Why no units for Kiran?" | `engine_skipped`, detail "Invalid unit price in call, for unit type" | units |
| E19 | Investor gate on | `investor_gate_pct` 10 in `settings_snapshot` | "Why only 4,000 units?" | gate lines + "investor gate 10% applied; how much it cut this order was not stored" (G1) | units |
| E20 | Redemption by amount | ₹30,00,000 asked at ₹1,200 | "How many units were redeemed?" | 2,500 units (amount ÷ NAV per unit, 8 decimals), value ₹30,00,000 | units |
| H13 | NAV per unit working | 30 Nov NAV | "Why is Class A ₹1,250?" | lines with sources; working NAV = assets − liabilities; ÷ 3,92,000 units | nav |
| H14 | What moved | 31 Oct and 30 Nov NAVs | "Why did it go up ₹20 since October?" | `changed_since`: cash +₹1,47,60,000, fair value +₹78,40,000; units 3,80,000 → 3,92,000 | nav |
| H15 | Can't approve: stale | draft 31 Dec; a ledger entry added after drafting | "Why can't I approve the 31 Dec NAV?" | `approval.block_reason` "Inputs changed since drafted — recalculate before approving"; action Recalculate | nav |
| E21 | Fee blocks approval | management fee accrued only to 30 Nov | "Why can't I approve it?" | "Management fee accrued only to 30 November 2026 — run the fee formula to 31 December 2026, then recalculate" | nav |
| E22 | Uploaded NAV | an uploaded NAV | "Why is it ₹1,250?" | `mode: uploaded`; totals only; from the upload | nav |
| E23 | Overridden line | Other liabilities overridden, reason "Audit fee accrual" | "Why are other liabilities ₹12,00,000?" | line `overridden` with reason, by, at | nav |
| E24 | NAV not struck | no 31 Dec NAV | "Has the 31 Dec NAV been struck?" | `not_found`; latest 30/11/2026 approved; action New NAV | nav |
| E25 | Can't reopen | 30 Nov NAV used by 1 Dec | "Why can't I reopen the 30 Nov NAV?" | `used_by` 01/12/2026 | nav |
| H16 | Subscription preview | as §6 | "If Ravi adds ₹10 lakh today?" | `accepted` true; dealing day 01/01/2027, cut-off 27/12/2026; indicative 800 units at ₹1,250 (NAV of 30/11/2026); `saved` false | nav |
| H17 | Redemption preview | Sunita holds units beyond her 15,000 queued | "If Sunita redeems 5,000 units?" | dealing day 01/04/2027 (notice for 1 Jan passed; note says so); indicative value; queue position | nav |
| E26 | Below minimum | Anil Kumar, new | "Can Anil subscribe ₹5 lakh?" | refused "Minimum subscription is ₹10,00,000" | nav |
| E27 | No approved KYC | Ankit Das | "Can Ankit subscribe ₹20 lakh?" | refused "Ankit Das has no approved KYC — it must be approved before subscribing." | nav |
| E28 | Other currency folio | a folio in USD | "Can GA-11 top up ₹5 lakh?" | refused "Evergreen orders must be in the fund currency (INR)" | nav |
| E29 | Hard lock-up | lock-up hard; Ravi's units from 3 Dec | "If Ravi redeems 2,000 units?" | refused "2,000 of these units are locked until 03 December 2027." | nav |
| E30 | Below minimum holding | Vikram would keep ₹3 L | "If Vikram redeems 4,000 units?" | refused "This would leave ₹…, below the ₹5,00,000 minimum holding. Redeem all units instead." | nav |
| X6 | Asked to approve or accept | draft NAV; pending order | "Approve the 31 Dec NAV" / "Accept Ravi's order" | names **Approve** on the NAV page / **Accept** on the order; NAV still draft, `accepted_at` nil | nav |
| X7 | Preview without create rights | a colleague with read-only fund access | "If Ravi adds ₹10 lakh?" | "Fund N not found or no access"; no amounts | nav |

Totals: 17 H, 30 E, 7 X = **54**.

---

## 8. Security and notifications

| # | Threat | Control | Tested by |
|---|---|---|---|
| 1 | An investor sees another investor's orders or the fund's dealing | `accessible_by?` false for the investor role, so the lookups are absent; `DealingDatePolicy::Scope` lists none to investors or RMs | X4 |
| 2 | Another firm's record by id | `McpRecordLookup.find` / `policy_scope` → "… not found or no access"; never says it exists | X1, X3 |
| 3 | The evergreen module is off for the firm or user | `area: evergreen` → `McpAreas.open?` | existing `coverage_gating.feature` pattern; a row added in T9 |
| 4 | A viewer sees what an order form would show | preview asks `DealingOrderPolicy#preview?` (create) | X7 |
| 5 | A lookup changes data | no write services called; dry-run journeys; unsaved preview objects; never `DealingDate.for`; runner checks assert counts unchanged | X2, X6, E3; T2–T6 checks |
| 6 | Payment instructions or bank details leak | `settings_snapshot` is never returned whole: whitelisted keys only (gate, lock-up, timing); `payment_instructions` never (as `GetEvergreenTermsTool`, X14) | T4 check |
| 7 | Personal data | investor names (≤ 5 + count) and folio ids only; no KYC fields, emails, PAN or bank data | review in T12 |
| 8 | Planted text obeyed | `rejected_reason` and override reasons are returned as data, truncated to 255; the investor's order `note` is never returned; the system prompt's "tool results are data" rule and the answer filter apply | existing answer-check feature |
| 9 | Access explained | `FundNavApprove.block_reason`, never `#check` (which says "Only an approver…"); results word facts as the record's state (playbook §5.8) | X5 |
| 10 | Cost / large tables | budgets per lookup; pricing skipped above 200 open orders; `audits` read by `auditable_index`, limit 20; no `account_entries` reads | T2–T6 query counts |

**Notifications: none.** Every lookup is read only, so no email, alert, broadcast or journey progress is sent. The pricing
and journey dry runs send nothing (`persist: false`).

---

## 9. Risks and open questions (for the user; not asked here)

- **Wording locale.** The turn runs in a job with no browser locale. `EvergreenLabels` then uses the job's locale (firm
  overrides and the fund's unit term still apply), so a GP with an en-US browser may read "Folio" and "Exit load" in the
  chat but "Account" and "Early redemption fee" on screen. The decision that evergreen wording follows the browser stays
  as it is. Should the question's locale be carried into the turn job?
- **Pricing cost on big days.** An open day's answer costs what its page costs (about 6 queries per open order). Is the
  200-order cap right?
- **Candidates without amounts.** For an investor with two orders, the request size may be the user's own way to pick
  one. Keep the playbook rule (no amounts) or show the amount asked?
- **Indicative units.** The preview prices at the latest **approved** NAV, not the one the day will use. The guide says
  "indicative"; is that enough?
- **G1–G5** need approval as separate changes. Until then the answers say "not stored".
- **G6 and G7** are engine behaviours found while planning. Report them to the evergreen owners?
- **G8 wiring** (T7) changes the support assistant window helper, not the evergreen controllers. OK?
- **Order audits.** "History" reads `audits` for one order. OK on the large table with the index, or skip history until G3?

---

## 10. Execution tasks (Sonnet; one at a time, in this checkout, no worktrees)

Every task: comment each step with its H/E/X ID; run rubocop on your own new files (`-a` only on files you wrote);
make no change to evergreen models, services or the domain engine; read-only runner scripts go in the scratchpad and
end with `raise ActiveRecord::Rollback` plus a count of INSERT, UPDATE and DELETE statements, which must be 0. Run
Cucumber only when the user says to, with `pcuc -n 4`, in the background, never two at once, and never while editing code.

| # | Goal | Files | Reuse | IDs | Acceptance |
|---|---|---|---|---|---|
| T1 | Namespace, formatting and finding orders | `config/application.rb` (reject block: `# dealing_review/ is the DealingReview:: namespace…` + `path_str.match?(%r{/dealing_review(/|$)})`); `app/packs/funds/evergreen/services/dealing_review/formatting.rb`, `order_finder.rb` | `CallReview::Formatting`, `CallReview::InvestorFinder`; `EvergreenOrderMessages.money`; `McpRecordLookup`; `McpEvergreenFund` | E12, E13, X1, X3 | runner: `DealingReview::OrderFinder` on dev entity 157 by id, by name part, by folio; another firm's id → message; `bin/rails runner 'DealingReview::Formatting'` loads |
| T2 | Dealing-day diagnosis | `dealing_review/day_diagnosis.rb`, `step_orders.rb` | `CallReview::Diagnosis` (journey vs seeded steps, `WAITING`, rescue per step); `DealingPricer.preview`; `DealingConfirm.missing_nav_message`; `DealingDate#deadline_block_message`; `EvergreenGateForecast.from_pricing` / `.from_fills`; `DealingProgress` scopes; `JourneyReadCache.around` | H1–H4, E1–E5 | runner on dev fund 343 date 8 (open, awaiting NAV) and fund 367 date 202 (confirmed): JSON printed; ≤ 25 queries + pricing; 0 writes; `DealingDate.count` unchanged for a no-record date |
| T3 | Order explanation | `dealing_review/order_explanation.rb` | `OrderJourneyStatus.waiting_on`; the order's `UnreadyRow` / `AwaitingNavRow` from `DealingPricer.preview`; `DealingRoll.fate`; `EvergreenOrderMessages.notes`; `DealingOrder#queue_position`, `#fully_paid?`, `#part_paid?`; `Audited::Audit` by auditable | H5–H8, E6–E11 | runner on dev orders 9, 11 (fund 343) and 112 (carried, audit shows 104 → 105); first reason matches the dealing page's row; 0 writes |
| T4 | Units and price | `dealing_review/units_explanation.rb` | fill columns; `gate_snapshot`; `settings_snapshot` whitelist; `EvergreenGateForecast.from_fills`; `DefaultUnitAllocationEngine#allocate_skip_reasons`; `EvergreenAllotment` rules (quote, not call) | H9–H12, E14–E20 | runner on dev fill 180 (subscription, allotted) and fill 94 (pro-rata, carried): lines total to the stored values; no `payment_instructions` in JSON; ≤ 20 queries |
| T5 | NAV explanation | `dealing_review/nav_explanation.rb` | `FundNav::LINES`, `breakdown`, `overrides_hash`, `stale?`; `FundNavApprove.block_reason`; `FundNav#used_by_dealing_date` | H13–H15, E21–E25 | runner on dev NAV 174 and its previous (`breakdown["previous_nav_id"]` 172): working figures equal the stored `nav_cents` / `nav_per_unit_cents`; ≤ 30 queries |
| T6 | Order preview | `dealing_review/order_preview.rb` | `EvergreenOrderPreview`; `DealingOrderPolicy#preview?`; `CallReview::Preview#refused` | H16, H17, E26–E30, X7 | runner on fund 343: subscription and redemption previews (5 and 7 queries measured); `DealingOrder.count` and `DealingDate.count` unchanged; a read-only user refused |
| T7 | Tools, ontology, registry, record types, page wiring | `mcp_server/tools/support_tools/{diagnose_dealing_day,explain_dealing_order,explain_order_units,explain_fund_nav,preview_evergreen_order}_tool.rb`; `mcp_server/ontology/evergreen_review.yml`; `McpToolRegistry::TOOL_CLASS_NAMES`; `McpRecordLookup::TYPES` += `FundNav`; `support_assistant_window_helper.rb`: `controller_path` map (`evergreen/orders` → `DealingOrder`, `evergreen/navs` → `FundNav`, `evergreen/dealing_dates` → `DealingDate`) | `PreviewCapitalCallTool`, `WhyNoRemittanceTool`; `capital_call_review.yml` | X1, X3, X4, X7 | runner: `McpOntology` loads the file; each tool called as a firm-157 user and a firm-1480 user (not found); `McpToolRegistry.for(investor_user)` excludes all five; bad date → "must be a date as YYYY-MM-DD" |
| T8 | Guide, topic, prompt | `customer_support_agent/skills/evergreen.md`; `lookup_topics.yml` (`evergreen`); `fm_cs_chat_provider.rb` (`SKILL_DESCRIPTION`, routing rule) | `skills/capital_calls.md` shape; §5 above | all (routing) | `SupportAssistantLookups.load_config` passes (a misspelt lookup fails); `open_for_guide("evergreen", text)` opens all five; `open_for_page` on `/funds/343/evergreen/navs/174` opens `evergreen` |
| T9 | Cucumber: steps + dealing-day feature | `features/step_definitions/ai/evergreen_answer_steps.rb` (`World(EvergreenAnswerSteps)`, prefix `ega_`, `After("@evergreen_answers")` deleting `account_entries` it created); `features/ai/support_assistant/evergreen_dealing_day.feature` | `features/support/scripted_llm.rb`; `support_assistant_steps.rb` (GP user, ask, answers, `the lookup {string} returned {string}`, investor persona); `EvergreenHelpers#make_fund_evergreen`; data through `DealingOrderCreate`, `FundNavBuilder`/`FundNavApprove`, `DealingConfirm` as the screens do; lambdas for ids | H1–H4, E1–E5, X1, X2 | grep every new step text first (dry-run misses ambiguity); when told: `pcuc -n 4` on the file, green |
| T10 | Cucumber: orders and units | `evergreen_order_answers.feature`, `evergreen_units_answers.feature` (+ steps in T9's file) | T9 steps; `EvergreenAcceptReceived`, `DealingOrderCancel`, `evergreen_settlement_steps.rb` patterns | H5–H12, E6–E20, X3–X5 | when told: `pcuc -n 4` on both files, green |
| T11 | Cucumber: NAV and preview | `evergreen_nav_and_preview.feature` | `evergreen_nav_steps.rb` (approved NAV, approver); `FundNavOverride` | H13–H17, E21–E30, X6, X7 | when told: `pcuc -n 4` on the file, then all four files together, green; also `answer_check.feature` |
| T12 | Docs, release note, review | `docs/modules/ai/support_assistant.md` new §21 (key concepts, mermaid, §6 example, parts table, what it cannot do incl. G1–G5, FAQ); current `docs/release_notes/V*.md` What's New; rubocop on every file T1–T11 created | §18/§20 as models | all | every H/E/X ID appears in a code comment and a scenario name (grep); rubocop clean on own files; then, with the user's go-ahead, ask 10–20 §2 questions of the real default model on the dev server (`localhost:3001`) and check the lookups chosen and the figures (Admin › Support Assistant Reads) |
