# compliance/compliance-monitoring Specification

## ADDED Requirements

### Requirement: Review date rules
An explanation SHALL carry a review date after today and at most 12 months ahead, suggested as 90 days ahead.

#### Scenario: Review date rules
- **WHEN** Meera sends an explanation with today's date, or a date 13 months ahead
- **THEN** it is refused with "Choose a review date after today" or "Choose a date within 12 months"

### Requirement: Room left against each limit
A check with one figure and one limit SHALL show how much room is left, or how far over it is, worked out from the stored result. A check against a maximum that passes at 90% or more of a limit above zero SHALL be marked Close to limit. Room SHALL NOT change a result or open an item.

#### Scenario: Room is shown
- **WHEN** Acme Foods is ₹72.00 cr against a 25% limit of ₹270.00 cr
- **THEN** the check shows "₹4.50 cr over"; room is shown in the limit's own currency

#### Scenario: Close to limit
- **WHEN** Nila Foods is 24.07% against 25%
- **THEN** the check still passes, is marked Close to limit and shows "₹2.50 cr left"; 22.50% is marked, 22.49% is not, and a limit of zero never is

#### Scenario: Minimums are not flagged
- **WHEN** the sponsor has exactly the minimum
- **THEN** the check shows "₹0.00 cr above the minimum" and is not marked

#### Scenario: Room uses the fund's limit
- **WHEN** an approved stricter limit of 24.50% applies
- **THEN** room is worked out against 24.50%

#### Scenario: Checks without room
- **WHEN** a check is per investor, or could not be checked
- **THEN** room shows a dash that says why, or the missing input

### Requirement: Failing names lead to the fix
A register item SHALL list each failing name with its figure, how far short or over it is, whether it is new, worse or accepted, and a link to the record to correct. New names SHALL come first. A link SHALL be offered only to a user who can open that record.

#### Scenario: Failing names link to the fix
- **WHEN** Kavya Rao is accepted and Arun Mehta is new
- **THEN** Arun is listed first as New, short ₹0.40 cr, with "Open commitment"; an investment without its document offers "Upload document"

#### Scenario: Older results
- **WHEN** a result was stored before names were kept, or a named record was deleted since
- **THEN** the page shows the older layout, or the name marked "Deleted since this run" without a link

#### Scenario: Links respect access
- **WHEN** the failing name is a loan and the reader has no loan access
- **THEN** the name is shown without a link

### Requirement: Needs you
Compliance home SHALL list what needs the signed-in user, worked out on each view, at most eight rows, each with the reason and one button: overdue items; reopened or unassigned items; requests to decide; checks that stopped; duties; facts to confirm. It SHALL list only funds the user can see.

#### Scenario: Needs you lists my work
- **WHEN** Rahul, an approver, opens Home
- **THEN** he sees overdue items with whom they are, requests to decide and checks that stopped, in that order; an item assigned to someone else and not overdue is not listed, and a viewer sees only items assigned to them

#### Scenario: Needs you when empty
- **WHEN** nothing needs the user
- **THEN** it says "Nothing needs you" and when the next run is

#### Scenario: Needs you stays short
- **WHEN** twelve things need the user
- **THEN** eight rows are shown, with "See all" links

#### Scenario: Needs you and setup
- **WHEN** setup is not finished
- **THEN** Getting started is shown first, then Needs you

#### Scenario: Needs you respects access
- **WHEN** work exists in a fund Arjun cannot see
- **THEN** nothing about that fund is shown to him

## MODIFIED Requirements

### Requirement: Register lifecycle
A failing result SHALL open one register item per check per fund per breach episode (not one per day). The item SHALL move Open → In progress on assignment; an explanation SHALL be Pending approval until a compliance approver or company admin other than its author approves (Explained) or rejects (back to In progress); if the entity has exactly one eligible user, self-approval SHALL be allowed and labelled "Self-approved — single approver". When a user is deactivated, their assigned items and pending approvals SHALL return to the compliance owner, and the next digest SHALL say so once. An open item for a soft-deleted record SHALL close as "Record deleted". An item SHALL close as Cleared by data when the check passes again, keeping failing and passing figures; an Explained item SHALL reopen when a name that was not accepted fails, when an accepted name becomes worse than when approved, or when its review date is reached. Reopening SHALL say why, keep the date the item was first opened, and set a new fix-by date of the reopening day plus the check's time to fix. An acceptance that has ended SHALL NOT come back by itself. Approved detaching closes items as Pack detached; approved disabling closes them as Disabled.

#### Scenario: Same breach next day
- **WHEN** concentration fails on 5 Nov and again on 6 Nov
- **THEN** there is one item opened 5 Nov and no new digest line on 6 Nov

#### Scenario: Cleared by data
- **WHEN** the sponsor's top-up brings paid-in to ₹2.25 cr and the next run passes
- **THEN** the pro-rata item closes as "Cleared by data" with both runs' figures

#### Scenario: Explanation approved then worsens
- **WHEN** Rahul approves an explanation at 26.67% and a later run shows 27.50%
- **THEN** the item reopens "Worsened since approval"

#### Scenario: Author cannot approve own explanation
- **WHEN** Meera approves her own explanation, including by a direct request
- **THEN** it is refused

#### Scenario: Deactivated approver with a pending request
- **WHEN** Rahul has a pending explanation to approve and is deactivated
- **THEN** the request returns to the compliance owner Meera's queue and the next digest says "1 request from Rahul (deactivated) returned to you" once

#### Scenario: Item for a deleted record closes
- **WHEN** a breach item concerns an investor whose commitment is soft-deleted
- **THEN** the item closes as "Record deleted"

#### Scenario: Assign before explain is optional
- **WHEN** Meera writes an explanation on an Open item without assigning it
- **THEN** the item becomes Pending approval

#### Scenario: New name reopens
- **WHEN** Kavya's shortfall was accepted and Arun Mehta then commits ₹0.60 cr against a ₹1.00 cr minimum
- **THEN** the next run reopens the item with "New: Arun Mehta" and a new fix-by date

#### Scenario: Accepted name worse
- **WHEN** two names were accepted and the one that is not the worst falls further
- **THEN** the item reopens and names the one that is worse

#### Scenario: Unchanged stays accepted
- **WHEN** the accepted names fail again with the same or a better figure
- **THEN** the item stays Explained and nobody is notified

#### Scenario: Review date reopens
- **WHEN** the review date of an Explained item is reached
- **THEN** the item reopens that morning with "Review date reached", once, however often the job runs; the day before it is still Explained

#### Scenario: Reopen restarts the clock
- **WHEN** an item was escalated, accepted and then reopened
- **THEN** it gets a new fix-by date and is escalated again only after that date

#### Scenario: Older acceptances
- **WHEN** an item was accepted before review dates existed
- **THEN** it shows "No review date" and still reopens when a new name fails

#### Scenario: Could not check keeps the item
- **WHEN** an Explained item's check cannot be checked
- **THEN** the item stays Explained and the check is reported as stopped

### Requirement: Fix-by dates and escalation
Each register item SHALL have a fix-by date = first seen + the check's time to fix. After the fix-by date an item that still needs action SHALL be flagged Overdue and the owner and approver emailed, and it SHALL appear in every digest until resolved. An Explained item SHALL NOT be counted as open or overdue, escalated, or shown as a deadline; it SHALL be counted and listed as Explained.

#### Scenario: Overdue on the day after fix-by
- **WHEN** an item first seen 5 Nov has 30 days to fix and is still open on 6 Dec
- **THEN** it is flagged Overdue on 6 Dec (fix-by 5 Dec) and escalated

#### Scenario: Not overdue on the fix-by date
- **WHEN** the same item is open on 5 Dec
- **THEN** it is not yet Overdue

#### Scenario: Accepted is not open
- **WHEN** a firm has one open and one Explained item
- **THEN** every open count shows 1, the register's Explained tab shows 1, and only the open item is a deadline in the fund calendar

#### Scenario: Accepted is not overdue
- **WHEN** an Explained item passes its old fix-by date
- **THEN** it is not Overdue and no overdue notice is sent

### Requirement: Tested continuously or when a record is made
A check tested continuously SHALL be evaluated on every run. A check tested when a record is made SHALL evaluate each new record once, in the first run after it is created, with that day's figures, and later changes MUST NOT reopen it. A breach found when a record was made SHALL stand until it is accepted or that record is deleted; another record passing SHALL NOT close it.

#### Scenario: Record-time check ignores later changes
- **WHEN** a concentration check is tested when a record is made and investable funds fall after the investment
- **THEN** no new breach is opened for that investment

#### Scenario: Continuous check catches a passive breach
- **WHEN** the same check is tested continuously and investable funds fall from ₹200 cr to ₹180 cr with Acme at ₹50 cr
- **THEN** the next run is Breach (50 ÷ 180 = 27.78% > 25%)

#### Scenario: Record-time breach stands
- **WHEN** investment 1 breached when it was made and investment 2 then passes
- **THEN** the item stays open for investment 1; it closes as "Record deleted" if investment 1 is deleted, and an accepted item reopens if a later investment breaches

### Requirement: Grouped results list each failing group
A check over a per-investor or per-investee measure SHALL list every failing investor or investee with its figure. A check whose limit applies to the largest one SHALL also list every investor or investee over the limit. At most 500 names SHALL be listed, with the full count shown.

#### Scenario: Investors below the minimum listed
- **WHEN** two investors have commitments of ₹90 lakh and ₹99,99,999
- **THEN** the minimum-investment breach lists both with their amounts

#### Scenario: Very long lists
- **WHEN** 35 investors fail a check
- **THEN** the item shows 20 rows and "Show all 35"; and where more names fail than can be listed, an accepted item reopens when the count goes above the accepted count

### Requirement: Notifications
The system SHALL notify: assignees on assignment (email and in-app); approvers on requests for explanation, override, disable or detach (email and in-app); requesters on approval, on rejection with its reason, and when a request is no longer needed (in-app); owner and approver on overdue items (email); owners and CapHive support on failed runs (email). Every notice SHALL open the record it is about. No compliance notification SHALL ever go to investors or investor advisors.

#### Scenario: Assignment notified
- **WHEN** Meera assigns the concentration item to Arjun
- **THEN** Arjun gets an email and an in-app notification

#### Scenario: No investor notification
- **WHEN** any compliance event occurs on Growth Fund I
- **THEN** no investor or investor advisor is notified

### Requirement: Daily digest only on change
One digest per day SHALL go to the compliance owners listing new breaches, needs-review items, cleared items, reopened items with the reason, checks that stopped being checked with the reason, checks that became close to their limit, attachments missing a classification, AI-read facts waiting (each with how long it has waited), duties within their reminder window (bulk-created duties grouped in one line), overdue duties and items, new pack versions with overrides to review, and queued documents, grouped by fund. Each line about a record SHALL link to it. Each recipient SHALL receive only lines about funds they can see. A stopped check and a check close to its limit SHALL be reported once, not every day. No digest SHALL be sent on a day with none of these.

#### Scenario: Bulk duties in one line
- **WHEN** 312 new investors created after the from date produce 312 due-diligence duties in one night
- **THEN** the digest shows one line "312 new investors — 312 due-diligence duties"

#### Scenario: Waiting facts show their age
- **WHEN** the Orbit Health IC note facts have been unconfirmed since 27 Oct and the digest is sent on 05 Nov
- **THEN** the line reads "IC note — Orbit Health: facts waiting 9 days"

#### Scenario: Quiet day
- **WHEN** nothing changed overnight and nothing is due or overdue
- **THEN** no digest is sent

#### Scenario: First run digest
- **WHEN** the first run finds 3 breaches, 1 needs review and a duty due in 7 days
- **THEN** the digest reads "3 new breaches, 1 needs review, 1 duty due in 7 days"

#### Scenario: Stopped checks in the digest
- **WHEN** a check that worked yesterday, or a new check on its first run, has no USD rate today
- **THEN** the digest says "Stopped: Minimum investment" with the reason and a link, and does not repeat it the next day

#### Scenario: Digest lines link
- **WHEN** two funds have changes
- **THEN** the digest has a heading per fund and each line opens its record; notices already queued as plain text still send

#### Scenario: Reopened in the digest
- **WHEN** an accepted item reopened because Arun Mehta is new
- **THEN** the digest says "Reopened" and names Arun Mehta

#### Scenario: Close to limit in the digest
- **WHEN** a figure goes from 22.00% to 24.07% of a 25% limit
- **THEN** the digest says "Close to limit: ₹2.50 cr left" once

#### Scenario: Digest respects fund access
- **WHEN** a recipient can see only Growth Fund I
- **THEN** their digest has no line about Growth Fund II

### Requirement: Screens explain themselves and update in place
The compliance screens SHALL use the app's standard layouts: the register filter and its Open / Explained / Closed / All tabs SHALL never disagree; tabs SHALL load lazily like the fund page; row actions SHALL update the row or summary in place with the flash; and every result page SHALL explain its working from the data stored at run time.

#### Scenario: Register filter and tabs agree
- **WHEN** the register is filtered by status = closed and by fund
- **THEN** the grid and its cards list only those items, and a status condition in the filter replaces the tabs with one "Filter results" tab

#### Scenario: Actions update in place
- **WHEN** a user assigns an item, requests or approves an explanation, marks a duty done, confirms facts or clicks Run now
- **THEN** the response replaces that item, row or facts card and shows the flash, without a full page load

#### Scenario: Result explains its working
- **WHEN** a user opens the concentration result of Horizon Growth Fund I (Acme ₹72.00 cr of ₹270.00 cr investable)
- **THEN** it shows the verdict "26.67% of investable funds — above the 25% limit", the numbered steps with their sources, and how to get back within the limit: reduce Acme to ₹67.50 cr (₹4.50 cr less) or raise investable funds to ₹288.00 cr

#### Scenario: Tabs load lazily
- **WHEN** a user opens the register, a pack version or a fund dashboard
- **THEN** each tab's content loads into its own frame when the tab is opened
