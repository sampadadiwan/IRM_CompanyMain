# Opportunity (IO) and Interest (EOI) screens: review

- **Status:** review and mocks only. No app code changed. Mocks: [mocks.html](mocks.html).
- **Read on:** 2026-12-29, branch `spv_phase0`, base `c310883e84` plus the uncommitted work of other sessions. Line numbers may move as they edit.
- **How checked:** code reading, plus the pages of firm 157, opportunity 2, rendered as a firm admin and as an investor on a database connection that refuses writes.

## Key terms

| Term | Meaning |
|---|---|
| Opportunity (IO) | A deal the firm offers to chosen investors |
| Interest (EOI) | An investor's request to put in an amount |
| Raise | The opportunity's Fund Raise Amount |
| Approved | The firm accepts the interest. Only approved interests share the raise |
| Verified | A manual tick for the firm's own checks. It changes no amount |
| Allocation | What the investor gets. **Allocate** works it out; staff can also set it by hand |
| RM | Relationship manager: submits interests for clients |

**Paths:** `C/` = controllers, `M/` = models, `P/` = policies, `S/` = services, `IO/` = views/investment_opportunities, `EOI/` = views/expression_of_interests, all under `app/packs/funds/investment_opportunities/`.

**Size:** S = under half a day, M = about a day, L = two to three days. These are developer-day guesses, not measured.

**Evidence:** *Seen* = reproduced on the rendered page or by running it. *Code* = read in the code only.

## 1. Broken or misleading (fix first)

| # | Screen | Problem | Where | Evidence | Fix | Size |
|---|---|---|---|---|---|---|
| 1 | Interests: Approve | If the save is refused (for example the minimum ticket was raised later), the result is ignored. The row still shows **Yes** and the page says "successfully approved" | `C/expression_of_interests_controller.rb:85-99`, `S/eoi_approve.rb:2-10` | Code | Check the result; reload the record; show the reason in the row | S |
| 2 | Finalize Allocations | Ticking **Approved** in the row form needs no Approver role, and skips the RM steps (no investor created, KYC not moved). The user guide documents this | `P/expression_of_interest_policy.rb:80-82` against `:73-75`; `C/…interests_controller.rb:113-117`; `EOI/allocation_form.html.erb:15` | Code | **Decision D1** | S |
| 3 | Finalize Allocations | The search box always gives a 404: there is a route but no action | `IO/finalize_allocation.html.erb:16-23`, `config/routes/fund.rb:395` | Seen: 404 | Use the list's own search; drop the route | S |
| 4 | Interest page | An investor sees **Delete** on their own unapproved interest, but may not delete it, so the click is refused | `EOI/show.html.erb:152-155` against `P/expression_of_interest_policy.rb:65-67` | Code | Show Delete by `destroy?`. Withdrawing is **decision D3** | S |
| 5 | Interests: data room | Data room access cannot be given or removed once the interest is approved, because it goes through `update?` | `EOI/_expression_of_interest.html.erb:31`, `P/…interest_policy.rb:43-45` | Seen: 14 approved interests in the dev data have no access and no button | Separate action and policy rule for the firm, allowed when approved | M |
| 6 | Finalize Allocations | An approved interest cannot have its allocation set by hand, yet only approved ones share the raise. Staff must unapprove, set, approve again, and that re-sends the approval email | `P/…interest_policy.rb:80-82`, `M/expression_of_interest.rb:160-166` | Seen: no Edit on approved rows | **Decision D2** | S |
| 7 | Interest page: KYC | After approval there is no way to attach a KYC: Edit and New KYC both need `update?` | `EOI/show.html.erb:152-158` | Code. 9 approved interests in the dev data have no KYC | Let the firm link a KYC after approval | M |
| 8 | Preview: Copy link | Clicking the icon inside **Copy** copies nothing (the script reads the clicked element, which is the icon). A successful copy says nothing either: its notice is hidden | `IO/_preview_header.html.erb:27-33`, `app/javascript/controllers/confirm_controller.js` `copy` | Code | Read the button, not the icon; show "Link copied, works for 7 days" | S |
| 9 | Interests: cards | The cards count the filtered rows. Click **Approved** and Unapproved becomes 0 | `EOI/_stats.html.erb:20`, `helpers/io_helper.rb` `eoi_stat_counts`, `C/…interests_controller.rb:11` | Code | Count before the filter; mark the chosen card | S |
| 10 | Interests: full page | The five cards show twice | `EOI/index.html.erb:2` and `EOI/_index.html.erb:1` | Seen | Remove the first | S |
| 11 | Interests: Unapprove | The message is always "successfully approved", also after unapproving | `C/…interests_controller.rb:96` | Code | Two messages | S |
| 12 | Finalize cards | **Valuation** shows 0.00: the form has no Valuation field | `IO/_stats.html.erb:39-40`; `IO/_form.html.erb` has none | Seen: 1 of 17 dev opportunities has a value | Add the field; hide the card when blank | S |
| 13 | JSON | Listing or showing an interest as JSON fails: the template asks for `InvestmentOpportunity_id` | `EOI/_expression_of_interest.json.jbuilder:1` | Seen: 500 | `investment_opportunity_id` | S |

## 2. Permissions

| # | Problem | Where | Fix | Size |
|---|---|---|---|---|
| 14 | Opportunity search filters by firm only, not by the user's access rights, so staff without access to an opportunity can find it by name. No screen in use links to it, but the address works | `C/investment_opportunities_controller.rb:22-34` | Search inside `policy_scope`, or remove it | S |
| 15 | Delete on the opportunity is shown to anyone who may update, though deleting needs its own right | `IO/_show.html.erb:139-144` against `P/investment_opportunity_policy.rb:34-36` | Ask `destroy?` | S |
| 16 | Investors see firm-only fields on their interest: Verified and Show Data Room, as bare Yes/No | `EOI/show.html.erb:88-104` | Hide Verified; say "Data room: open / not open yet" | S |
| 17 | Investors see an allocation as soon as it is worked out, before the firm sends "allocated" | `EOI/show.html.erb:106-122` | **Decision D4** | S |

## 3. Popups

The project standard is the "Immediate Actions" cards. The builder already exists: `spv_action_summary` in `app/packs/funds/spv/helpers/spv_helper.rb`. **Lock Allocations** and **Use Calculated** already use it.

| # | Action | Today | Where | Cards should say | Size |
|---|---|---|---|---|---|
| 18 | Approve / Unapprove | No popup at all, although approving emails the investor | `EOI/_expression_of_interest.html.erb:22-28` | Approved total before and after; who is emailed; for an RM, the investor that is created; what stays | S |
| 19 | Lock / Unlock EOIs | "Are you sure?" | `IO/_show.html.erb:159-165` | Nobody can add, staff included; existing ones stay; nobody is notified | S |
| 20 | Allocate | One line, "please be patient" | `IO/_show.html.erb:167-171` | Approved share the raise; hand-set kept; nobody notified; how long the result stays | S |
| 21 | Delete opportunity | "Permanently delete this item" | `IO/_show.html.erb:143` | Every interest, content block, access right and the data room go too (`M/investment_opportunity.rb:14-20`) | S |
| 22 | Delete interest | "Permanently delete this item" | `EOI/show.html.erb:154` | Amount removed; allocation gone; opportunity stays | S |
| 23 | Send open / allocated | "Send email to all LPs", which is not who gets it: contacts of investors with access do | `IO/_show.html.erb:206-245` | Number of contacts and investors; sent at once; cannot be recalled; earlier sends are not checked | M |
| 24 | Show / Hide Data Room | One line | `EOI/_expression_of_interest.html.erb:33-45` | What the investor can open; nobody notified | S |

## 4. Ease of use, screen by screen

| # | Screen | Problem | Where | Fix | Size |
|---|---|---|---|---|---|
| 25 | Opportunities list | Closed opportunities look the same as open ones. All 8 in the demo firm are past their last date, with nothing to show it | `IO/_card_long.html.erb` | Status badge (Open / Closing soon / Closed / Locked), days left, raised so far | M |
| 26 | Opportunities list | No search, no filter, no order. The table view exists only by typing `?view=row`. A tag filter cannot be cleared | `IO/_index.html.erb:3-41`, `C/investment_opportunities_controller.rb:12-20` | Open / Closed / All, search, Cards / Table switch, newest first | M |
| 27 | Opportunities list | Nothing shown when there are none, for staff or investors | `IO/_index.html.erb:12` | `empty_state` with a next step | S |
| 28 | Opportunity page | Opens with everything hidden: the details card is closed, there are no figures, and Documents is the first tab. Staff cannot see how the raise is going | `IO/_show.html.erb:1`, `IO/_details.html.erb:17` | Stats cards on top; Interests first | M |
| 29 | Opportunity page | Nothing says what to do next, though the order matters: approve, lock, allocate, lock allocations, tell investors | `IO/_show.html.erb:138-251` | One "next step" line worked out from the record | M |
| 30 | Opportunity page | No icons or tooltips on the buttons; menu names are unclear ("Send Investment Opportunity Open : To LPs") | `IO/_show.html.erb:141-246` | Icons; plain names; greyed items say why | S |
| 31 | Interests and Finalize | Same rows on two screens with different columns and different actions. Approve is on one, Verified and Comment on the other | `EOI/_index.html.erb`, `IO/finalize_allocation.html.erb` | One shared row, same columns and menu on both | L |
| 32 | Interests | Three Yes/No columns. A "No" in amber looks like a fault. Allocation Amount is cut off at 1400 px | `EOI` list columns, `M/expression_of_interest.rb:69-78` | One Status badge; asked, allocated and share side by side | M |
| 33 | Interests | Approve is greyed out for an RM's interest without a KYC, with no reason | `EOI/_expression_of_interest.html.erb:21-27` | Tooltip: "Needs a KYC first" with a link | S |
| 34 | Finalize Allocations | No totals: allocated, left to allocate, over-subscribed. The chosen filter is not marked. The allocation % has no % sign | `IO/finalize_allocation.html.erb:7-14`, `EOI/_final_expression_of_interest.html.erb:15` | Cards that total the columns; marked filter; % sign | M |
| 35 | Finalize Allocations | The page is called "Finalize", but nothing is finalized there. **Allocate** and **Lock** are on another page | `IO/finalize_allocation.html.erb:5` | Title "Allocations"; put both buttons here | S |
| 36 | Interest page | No Approve, Verify or data room button; staff must go back to the list. No icons. The firm's Comment is saved but never shown | `EOI/show.html.erb:151-166` | Actions row from `capital_calls/show`; show Comment to the firm only | M |
| 37 | Interest page | Nothing explains why Edit is missing after approval | `EOI/show.html.erb:152` | Greyed Edit with the reason | S |
| 38 | Interest form (staff) | The first investor is already chosen, so a quick Save records the interest for the wrong one | `EOI/_form.html.erb:25` | Start blank: "Select investor" | S |
| 39 | Interest form (staff) | No KYC choice when adding: it shows only once an investor is saved | `EOI/_form.html.erb:44-54` | Load that investor's KYCs when one is chosen | M |
| 40 | Interest form | Gives the minimum but not the maximum. The error reads "Amount Should be greater than …" though the exact minimum is accepted | `EOI/_form.html.erb:59`, `M/expression_of_interest.rb:109-113` | Show both limits; "must be at least" and "must be at most" | S |
| 41 | Opportunity form | One long column. Currency is free text. Switches and Tags have little or no help | `IO/_form.html.erb:52-80` | Three sections; currency list; `ios` toggles as in `users/_form` | M |
| 42 | Investor preview | When interest is closed the button vanishes with no reason, leaving an investor at a dead end | `IO/_preview_header.html.erb:20`, `IO/_preview.html.erb:57` | "Closed on …" or "Not taking interest now" | S |
| 43 | Investor preview | The investor's own interest is at the very bottom, under all content, and names and amounts break mid-word | `IO/_preview.html.erb:89-100`, `EOI/_card.html.erb` | Put it at the top right, with steps | M |
| 44 | Investor preview | An empty Thesis card shows when there is no text; "Documents 0" shows an empty column | `IO/_preview.html.erb:21-54` | Hide when empty | S |
| 45 | Investor interest page | Same 15-row staff table. Does not say what happens next | `EOI/show.html.erb` | Steps: Sent, Approved, Allocated; one plain line under them | M |
| 46 | All | Amounts carry a dollar icon, also for rupees; colours differ from the theme rule (`warning`, `indigo`, `amber`) | `IO/_card_long.html.erb:41`, `IO/_stats.html.erb`, `IO/_card_table2.html.erb` | `ti-coin`; success / info / danger / secondary | S |
| 47 | All | "Expression Of Interests", "UnApprove", "Interest", "EOI" and "Stakeholder" are mixed | many | "Interest" on screen, "Expression of interest" once in the title; "Investor" | S |

## 5. Speed

| # | Page | Finding | Fix | Size |
|---|---|---|---|---|
| 48 | View Who Gets Notified | **420 queries** on opportunity 2, about one per investor (326 investors): `C/investment_opportunities_controller.rb:154-159`. It also has no title, no investor name and no way back | Load contacts for all investors in one query, and count from the same query for the popup (23) | M |
| 49 | Send notification | The same loop runs in the web request: `M/investment_opportunity.rb:89-103`, `S/investment_opportunity_sender.rb:6-14` | Same query, in a job | M |
| 50 | Interest form (staff) | Loads every investor in full for the list: `EOI/_form.html.erb:22-25` | `pluck(:investor_name, :id)` | S |
| 51 | Interest form | `investor_kycs.present?` loads the rows, against the project rule: `EOI/_form.html.erb:44` | `exists?`, or load once and reuse | S |
| 52 | Preview | One query per content block for its text (4 on opportunity 2): `ci_widgets/_preview_widgets2` | `with_rich_text_details` | S |

Checked and fine: opportunities list 15 queries, opportunity page 30, interests tab 15, Finalize 16, interest page 21, investor preview 25. No row repeats a query in the interests list. These are on a firm with 8 opportunities and 5 interests.

**Budget for the new screens:** the counts above, plus at most 3 for the stats cards and next step. No query inside a row.

## 6. Missing functions

| # | Gap | Note |
|---|---|---|
| 53 | Nobody at the firm is told that a new interest arrived (`M/expression_of_interest.rb:104` only grants access) | **Decision D5** |
| 54 | An investor cannot withdraw an interest | **Decision D3** |
| 55 | Only firms with the SPV feature can lock allocations; others can only unlock (`IO/_show.html.erb:173-185`) | Show Lock to all; the server already allows it. Size S |
| 56 | Dead code: `trigger_adhoc_notification` route with no action; `generate_documentation?` is always false | Remove both, or leave until documents are wanted. Size S |
| 57 | The user guide is wrong about the preview: it lists valuation, approved total and close date in places that do not show them | Fix with the build. Size S |

## 7. Decisions needed

| # | Question | Recommended |
|---|---|---|
| D1 | Should approving in the allocation row need the Approver role? | **Yes.** Remove the tick there and use one Approve action everywhere. Staff without the role lose a route they have today |
| D2 | May staff set an allocation by hand on an approved interest? | **Yes**, while allocations are unlocked. It avoids a second approval email |
| D3 | May an investor withdraw an unapproved interest while the opportunity is open? | **Yes**, with a popup |
| D4 | When does an investor see the allocation? | **When allocations are locked**; until then "Being worked out". Today it shows at once |
| D5 | Tell the firm when an interest arrives? | **Yes, bell alert only**. No mailer change |

Findings 1, 3, 5 and 7-13 need no decision.

## 8. Security, for the build

| Rule | How |
|---|---|
| Server decides, not the button | Each new action has its own policy rule: data room, KYC link, withdraw |
| Investor cannot set firm fields | Keep `permitted_attributes`; `features/security/eoi_workflow_flags.feature` must stay green |
| SPV freeze and allocation lock still hold | New rules go through `unless_spv_frozen` / `unless_allocations_locked` |
| Firm-only words stay firm-only | Comment, Verified and "Set by hand" never reach an investor page |

## 9. Build order

```mermaid
flowchart LR
  A[1 Fix what is broken] --> B[2 Popups] --> C[3 One interests table] --> D[4 Firm pages] --> E[5 Investor pages] --> F[6 Forms and guide]
```

| Step | What | Findings | Waits for |
|---|---|---|---|
| 1 | Broken and misleading behaviour, permissions | 1, 3-5, 7-16, 55, 56 | Nothing |
| 2 | Popups, with the contact count | 18-24, 48, 49 | Nothing |
| 3 | One shared interests row; allocation totals | 2, 6, 31-35 | D1, D2 |
| 4 | Opportunities list, opportunity page, interest page (staff) | 25-30, 36, 37, 46, 47 | Step 3 |
| 5 | Investor preview and interest page | 17, 42-45, 52-54 | D3, D4, D5 |
| 6 | Forms, user guide | 38-41, 50, 51, 57 | Nothing |

- Steps 1 and 2 touch the files other sessions are editing now, so start after they finish.
- Each step ends with a screenshot next to the reference screen and a query count.
