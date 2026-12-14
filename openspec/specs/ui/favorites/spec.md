# ui/favorites Specification

## Purpose
Lets users keep shortcuts to pages and saved reports in the top bar's Favorites menu, rename and remove them, and lets
company admins pin favorites that every employee of the firm sees.

## Requirements

### Requirement: Favorite any page, including filtered lists
Every page that shows the Filter bar SHALL show the heart in the Filter bar's header, beside the collapse button,
and not in the page header. Every other page with the page-header heart SHALL keep it, so no page shows two. Clicking an empty heart SHALL save the page,
with its filters, as a favorite of the user and show "Favorited!". Saving a page already in the user's favorites
SHALL show "Already in favorites." A favorite's title SHALL default to the report's name on a report page, and to the
page's title otherwise. A page's link of any length SHALL be saved.

#### Scenario: Heart on a report page
- **WHEN** Meera opens the report "Big tickets — Fund II" and clicks the heart in the Filter bar
- **THEN** she sees "Favorited!" and her Favorites menu lists "Big tickets — Fund II"

#### Scenario: Only one heart on a page
- **WHEN** a user opens a fund page, which has breadcrumbs and no Filter bar
- **THEN** the page shows exactly one heart button, in the page header

#### Scenario: Heart in the Filter header on a filtered list with breadcrumbs
- **WHEN** a user opens the filtered KYC list, which has breadcrumbs and a Filter bar
- **THEN** the page shows exactly one heart button, in the Filter bar's header beside the collapse button

#### Scenario: Already a favorite
- **WHEN** Meera clicks the heart on a page that is already her favorite, from a stale page
- **THEN** she sees "Already in favorites." and no second favorite is saved

#### Scenario: Long filtered link
- **WHEN** a user favorites a filtered list whose link is 1,500 characters long
- **THEN** the favorite is saved and opens the same filtered list

#### Scenario: Report page saved before report favorites
- **WHEN** Meera saved the report "Big tickets — Fund II" page as a favorite before this release, and opens the report
- **THEN** the heart shows it as her favorite (a click removes it), and favoriting the report again shows "Already in favorites."

### Requirement: Report favorites follow the report
A favorite made on a report page whose filters equal the report's saved filters SHALL open the report's current
link each time, so later edits to the report apply. Page number and sort order SHALL NOT count as a change of
filters. A favorite made after the user changed the filters SHALL open the link the user saw. Deleting a report
SHALL delete its favorites. Opening a report favorite whose report the user can no longer see SHALL show "This
report is no longer available." and open the favorites list.

#### Scenario: Report edited after favoriting
- **WHEN** Meera favorites "Big tickets — Fund II" unchanged and the report's filter later changes from Committed above 1 Cr to above 2 Cr
- **THEN** opening the favorite shows only commitments above 2 Cr

#### Scenario: Changed filters saved as a link
- **WHEN** Sam adds Investor = Farah Ali to the report's filters, favorites the page, and the report is edited later
- **THEN** opening Sam's favorite shows his filters, not the edited report

#### Scenario: Page two is still the report
- **WHEN** Meera favorites the report while on page 2 of its results
- **THEN** the favorite follows the report

#### Scenario: Report deleted
- **WHEN** the report "Big tickets — Fund II" is deleted
- **THEN** no user's Favorites menu lists it

#### Scenario: Report no longer visible
- **WHEN** a user opens a report favorite while signed in with a role the report is not saved for
- **THEN** they see "This report is no longer available." on the favorites list

### Requirement: Edit and remove favorites
Favorites › View All SHALL list the favorites the user sees, with Title, Shown to ("Only me" or "Everyone"), By,
Created and Actions. Edit and Delete SHALL appear only on rows the user may change. Editing SHALL let the user change
the title; saving SHALL show "Favorite updated.", and a blank title SHALL be refused with "Title can't be blank".
On a page that is already the user's own favorite the heart SHALL show filled, and clicking it SHALL remove that
favorite with "Removed from favorites."

#### Scenario: Rename
- **WHEN** Meera edits her favorite "Big tickets — Fund II", changes the title to "Big tickets" and saves
- **THEN** she sees "Favorite updated." and the menu lists "Big tickets"

#### Scenario: Blank title refused
- **WHEN** Meera clears the title and saves
- **THEN** she sees "Title can't be blank" and the favorite keeps its old title

#### Scenario: Filled heart removes
- **WHEN** Meera opens a page that is her favorite and clicks the filled heart
- **THEN** she sees "Removed from favorites." and the heart is empty

### Requirement: Favorites pinned for everyone
A company admin SHALL be able to pin a favorite they created for every employee of the firm, using "Pin for
everyone in <firm>" on the edit form, and to unpin it the same way. The option SHALL be shown only to company admins
and only on favorites they created. A pinned favorite SHALL appear in the Favorites menu of every user signed in as
an employee of that firm, under "Pinned for everyone", before the user's own favorites. Only company admins of the
firm SHALL be able to rename or delete a pinned favorite; other employees SHALL see no Edit or Delete, and a direct
request to change it SHALL be refused. A pinned favorite SHALL be refused for a report that is an AI draft. Only one
pinned favorite per page or report SHALL exist per firm. Users signed in as investors, and users of other firms,
SHALL never see the firm's pinned favorites. A newly pinned, renamed or removed favorite SHALL show in every
employee's menu on their next page load.

#### Scenario: Admin pins a favorite
- **WHEN** Meera, a company admin, ticks "Pin for everyone in Horizon Capital" on "Big tickets" and saves
- **THEN** Sam's Favorites menu shows "Big tickets" under "Pinned for everyone" on his next page load

#### Scenario: Employee cannot change a pinned favorite
- **WHEN** Sam opens Favorites › View All
- **THEN** "Big tickets" has no Edit or Delete, and a direct request to delete it is refused

#### Scenario: Option hidden from employees
- **WHEN** Sam edits his own favorite
- **THEN** the form has no "Pin for everyone" option, and a request that sends it leaves the favorite as "Only me"

#### Scenario: Another admin removes a pinned favorite
- **WHEN** Priya, another company admin of Horizon Capital, deletes "Big tickets"
- **THEN** it disappears from every employee's menu

#### Scenario: Same page pinned twice
- **WHEN** Priya tries to pin a favorite of the same report Meera already pinned
- **THEN** she sees "Already in favorites." and only one pinned favorite exists

#### Scenario: AI draft report not pinnable
- **WHEN** Meera tries to pin a favorite of her AI draft report
- **THEN** the favorite stays "Only me"

#### Scenario: Investors and other firms never see it
- **WHEN** Farah, signed in as an investor, or a user of another firm opens the Favorites menu
- **THEN** "Big tickets" is not listed, and opening its link directly is refused

#### Scenario: Many pins keep mine in the menu
- **WHEN** the firm has 10 pinned favorites and Meera has her own favorite "My funds"
- **THEN** her Favorites menu lists the latest 10 pins under "Pinned for everyone" and "My funds" under "Mine"

### Requirement: Favorites belong to a firm
Every favorite SHALL belong to the firm the user was signed in to when it was made, and users SHALL see only the
favorites of the firm they are signed in to. Favorites that exist before this change SHALL belong to their creator's
firm at release time and stay "Only me". A favorite's link SHALL be a page inside CapHive; any other link SHALL be
refused when saving and never opened.

#### Scenario: Existing favorites kept
- **WHEN** the release is deployed
- **THEN** every existing favorite is listed for its creator as "Only me"

#### Scenario: Switching firms
- **WHEN** a support user who made favorites in Horizon Capital signs in to Acme Ventures
- **THEN** their Horizon Capital favorites are not listed until they switch back

#### Scenario: Outside link refused
- **WHEN** a request saves a favorite whose link is "https://example.com/x" or "//example.com/x"
- **THEN** the favorite is not saved
