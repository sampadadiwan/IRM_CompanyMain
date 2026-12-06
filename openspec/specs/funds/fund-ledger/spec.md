# funds/fund-ledger Specification

## Purpose
Lets a fund optionally add a derived ledger to its financial statements: CapHive works out the
other side of every transaction it already records, so the Balance Sheet balances without the
fund uploading balance-sheet figures by hand.

## Requirements

### Requirement: Availability per client
The system SHALL offer the fund ledger only to entities with the Fund ledger permission, which
only CapHive support can switch on and which is off by default. Without it, no ledger screen,
pill or action SHALL be shown, and any direct ledger request SHALL be refused.

#### Scenario: Client without the permission
- **WHEN** a fund admin of an entity without Fund ledger opens Financial Statements
- **THEN** no Ledger pill is shown and a direct request to the ledger settings page is refused

#### Scenario: Permission switched on
- **WHEN** CapHive support ticks Fund ledger for the entity
- **THEN** every fund of the entity shows a Ledger pill with "Ledger: Off" and no statement figure changes

### Requirement: Ledger mode per fund
Each fund SHALL be in statements-only mode (default) or ledger mode from a go-live date. A
statement set whose end date is before the go-live date, and every statement set of a fund in
statements-only mode, SHALL be computed exactly as without this capability.

#### Scenario: Statements-only fund unchanged
- **WHEN** Beta Fund (ledger off) generates Q1 FY27 statements
- **THEN** every figure equals the figure computed without the ledger capability

#### Scenario: Statement before go-live
- **WHEN** Alpha AIF I went live on 1 Apr 2026 and Q4 FY26 (ending 31 Mar 2026) is regenerated
- **THEN** it is computed statements-only

### Requirement: System accounts
Each ledger fund SHALL assign each system account to one of its own statement accounts of the system account's type:
Bank, Drawdown receivable and Investments at cost and FV adjustment (asset); Contributions and
Distributions (capital); Realised gain and Change in unrealised gain (gain/loss); TDS payable and
Fee payable (liability). Fee payable and TDS payable SHALL be required only when a settles-against
rule or a recipe uses them.

#### Scenario: Wrong account type
- **WHEN** a user assigns the Bank system account to "Professional fees" (an expense account)
- **THEN** the system refuses with "Bank must be an asset account"

#### Scenario: Account of another fund
- **WHEN** a request assigns a system account to an account belonging to another fund
- **THEN** the system refuses it

### Requirement: Settles-against rule
Every income and expense account of a ledger fund SHALL have a settles-against account (an asset
or liability account of the same fund), defaulting to the Bank system account's account. For every mapped
entry of such an account the system SHALL add an equal and opposite leg on the settles-against
account, dated as the entry, in the account's natural sign after any flip-sign setting.

#### Scenario: Expense paid from the bank
- **WHEN** "Non Deal Expense · Audit Fees" 2.00 dated 30 Jun 2026 maps to Professional fees, which settles against Bank
- **THEN** Professional fees shows 2.00 and Bank falls by 2.00 in Q1 FY27

#### Scenario: Expense owed
- **WHEN** the Management fee account settles against Fee payable and a 4.72 fee entry is dated 30 Jun 2026
- **THEN** Management fee shows 4.72 and Fee payable shows 4.72 at 30 Jun 2026

#### Scenario: Flipped sign
- **WHEN** a fund stores expenses as negatives with flip sign on and uploads Audit Fees −2.00
- **THEN** Professional fees shows 2.00 and Bank falls by 2.00

#### Scenario: Missing rule
- **WHEN** "Directors' fees" has no settles-against account and 0.80 is mapped to it
- **THEN** the Balance check fails and names "Directors' fees: 0.80 has no 'settles against' rule"

#### Scenario: Excluded entries
- **WHEN** "Portfolio Allocation" entries are excluded in the mapping
- **THEN** no leg is added for them

### Requirement: Calls and collections
For each capital call of the fund the system SHALL add Drawdown receivable + and Contributions +
for the called amount on the call's due date; for each remittance payment it SHALL add Bank + and
Drawdown receivable − for the paid amount on its payment date.

#### Scenario: Partly collected call
- **WHEN** a call of 100.00 is due 1 Apr 2026 and 95.00 is paid on 15 Apr 2026
- **THEN** at 30 Jun 2026 Drawdown receivable is 5.00, Contributions rose by 100.00 and Bank rose by 95.00

#### Scenario: Payment in a later quarter
- **WHEN** a call is due 25 Jun 2026 and paid 3 Jul 2026
- **THEN** at 30 Jun 2026 the whole call is in Drawdown receivable and Bank is unchanged by it

### Requirement: Fees inside drawdowns
Each ledger fund SHALL choose how fees called with capital are treated: "part of investors'
capital" (default: the whole called amount is a contribution) or "collected for the manager"
(the fee part of each call goes to Fee payable instead of Contributions).

#### Scenario: Fees part of capital
- **WHEN** a call of 100.00 includes a 4.00 fee and the fund uses "part of investors' capital"
- **THEN** Contributions rise by 100.00

#### Scenario: Fees collected for the manager
- **WHEN** the same call is made with "collected for the manager"
- **THEN** Contributions rise by 96.00 and Fee payable rises by 4.00

### Requirement: Distributions
For each distribution payment the system SHALL add, on its payment date, Distributions − for the
gross amount, Bank − for the net amount paid, TDS payable + for the tax withheld and Contributions +
for any amount reinvested.

#### Scenario: Distribution with TDS
- **WHEN** a payment of gross 50.00 with 2.00 tax withheld is paid on 25 May 2026
- **THEN** Distributions show −50.00, Bank falls by 48.00 and TDS payable rises by 2.00

#### Scenario: Reinvested distribution
- **WHEN** a payment of gross 10.00 has 3.00 reinvested and no tax
- **THEN** Distributions show −10.00, Bank falls by 7.00 and Contributions rise by 3.00

### Requirement: Investments, exits and valuations
For each portfolio purchase the system SHALL add Investments at cost + and Bank − on the investment
date. For each sale it SHALL add Bank + for the proceeds, Investments at cost − for the cost of the
units sold and Realised gain for the difference. At every date the FV adjustment balance SHALL
equal the fair value of the holdings minus their remaining cost, and its change over a period
SHALL be the Change in unrealised gain for that period.

#### Scenario: Purchase
- **WHEN** PortCo A is bought for 120.00 on 2 May 2026
- **THEN** Investments at cost rise by 120.00 and Bank falls by 120.00

#### Scenario: Exit with an earlier paper gain
- **WHEN** PortCo B (cost 40.00, fair value 50.00 at 31 Mar 2026) is sold for 60.00 on 20 May 2026
- **THEN** Bank rises by 60.00, Investments at cost fall by 40.00, Realised gain is 20.00 and the FV adjustment falls by 10.00 with Change in unrealised gain −10.00

#### Scenario: Valuation
- **WHEN** the remaining holdings' fair value rises by 15.00 between 31 Mar and 30 Jun 2026 with no purchases or sales
- **THEN** the FV adjustment rises by 15.00 and Change in unrealised gain for Q1 FY27 is 15.00

### Requirement: Switch on
Switching a fund on SHALL require a go-live date on the first day of the fund's financial year,
every required system account set, every income and expense account with a settles-against account, an
approved opening balance journal dated the day before go-live, and no conflicts. The gap check
SHALL list each system account not set with "Create account" (standard name, editable) and "Use
existing". The conflict check SHALL list each mapping rule that sends entries to a balance-sheet
account (asset, liability or capital) or to the Realised gain or Change in unrealised gain system account's
account, because those are filled only by recipes and journals in ledger mode, with "Use as bank
statement balance" (for a rule feeding the Bank account) or "Exclude". Switching on SHALL be
refused while any locked statement set ends on or after the go-live date.

#### Scenario: Missing system account
- **WHEN** Meera clicks Switch on and the TDS payable system account is unassigned while a recipe needs it
- **THEN** switching on is refused and the gap check lists "TDS payable" with Create account and Use existing

#### Scenario: Conflict with uploaded cash
- **WHEN** "Cash In Hand" is mapped to the Bank account and Meera clicks Switch on
- **THEN** switching on is refused with "Cash In Hand is mapped to Bank, which the ledger now works out" and offers Use as bank statement balance

#### Scenario: Conflict with an uploaded gain
- **WHEN** "Realised Gain" entries are mapped to the account the Realised gain system account points at
- **THEN** switching on lists that rule as a conflict, because the sale recipe already produces the realised gain

#### Scenario: Go-live not at a financial-year start
- **WHEN** the fund's financial year starts in April and Meera picks go-live 1 Oct 2026
- **THEN** the system refuses with "Go-live must be the first day of a financial year (1 Apr)"

#### Scenario: Locked statement after go-live
- **WHEN** Q1 FY27 is locked and Meera picks go-live 1 Apr 2026
- **THEN** switching on is refused until Q1 FY27 is unlocked

#### Scenario: Successful switch on
- **WHEN** every precondition holds
- **THEN** the fund shows "Ledger: On from 1 Apr 2026" and the next statements generated include derived legs

### Requirement: Statement periods around go-live
For a ledger fund the system SHALL refuse to generate a statement set that starts before the
go-live date and ends on or after it. Account entries, records and journal lines dated before the
go-live date (other than the opening balance journal) SHALL NOT count in ledger-mode figures; the
opening balance journal stands in for everything before go-live.

#### Scenario: Period spanning go-live
- **WHEN** go-live is 1 Apr 2026 and Meera generates 1 Jan – 30 Jun 2026
- **THEN** the system refuses with "This period starts before the ledger's go-live (1 Apr 2026). Generate up to 31 Mar 2026, or from 1 Apr 2026."

#### Scenario: Entry dated before go-live
- **WHEN** an Audit Fees entry dated 15 Mar 2026 exists and go-live is 1 Apr 2026
- **THEN** it does not count in Q1 FY27 or later ledger figures, and no Bank leg is added for it

### Requirement: Switch off
Switching a fund off SHALL return it to statements-only mode for every unlocked statement set;
locked sets SHALL keep their frozen figures; system accounts, settles-against rules and journals SHALL be
kept so that switching on again restores them.

#### Scenario: Switch off with a locked quarter
- **WHEN** Q1 FY27 is locked, Q2 FY27 is Draft, and the ledger is switched off
- **THEN** Q1 FY27 keeps its frozen figures and Q2 FY27 regenerates statements-only

### Requirement: Drill-down
For a ledger fund, every statement line SHALL open a list of the legs behind it for the column's
dates (date, source, amount, link to the source record), totalling the line's figure.

#### Scenario: Bank drill-down
- **WHEN** Priya (read-only) clicks Bank 30.23 on Q1 FY27
- **THEN** she sees the opening balance, collection, purchase, exit, distribution, journal, audit fee and bank charge legs totalling 30.23, and no edit actions

### Requirement: Tax type
Income and gain accounts of a ledger fund SHALL accept an optional tax type (Interest, Dividend,
STCG, LTCG, Business income, Not taxable until realised). Each statement set of a ledger fund SHALL
include an Income by tax type summary with the period and year-to-date total per type, untagged
accounts shown as "Not tagged".

#### Scenario: Realised gain tagged LTCG
- **WHEN** Realised gain is tagged LTCG and Q1 FY27 has a realised gain of 20.00
- **THEN** the Income by tax type summary shows LTCG 20.00 for the period

#### Scenario: Untagged account
- **WHEN** Interest income has no tax type and 1.20 of interest is mapped to it
- **THEN** the summary shows "Not tagged 1.20"

### Requirement: Ledger access
Viewing ledger setup, legs and drill-downs SHALL require read access to the fund; changing system accounts,
settles-against rules, fee treatment, go-live and the switch SHALL require update access to the
fund; all of it SHALL be limited to the user's own entity.

#### Scenario: Read-only user
- **WHEN** Priya opens the Ledger pill
- **THEN** she sees the setup and system accounts but no Switch on, Assign or Edit buttons, and a direct request to change a system account is refused

#### Scenario: Other firm's user
- **WHEN** a user of another entity requests Alpha AIF I's ledger page directly
- **THEN** the request is refused
