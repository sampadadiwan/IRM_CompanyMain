# US SPV Bank Account and Wire to the Company — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Mocks](mocks.html) · [Spec](specs/funds/spv-bank-and-wires/spec.md) · [Rules](business-rules.md) · [LLD](lld.md)
> **Planning only — no code changes.** Based on reading the code on `spv_phase0`; nothing was run.

**Small changes to existing code need your approval: [table](#changes-to-existing-code-needs-approval).**

## Contents

- [1. The idea](#1-the-idea): [What this adds](#what-this-adds) · [What exists today](#what-exists-today) · [Picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names): [Picture](#picture) · [Boxes](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box): [①](#-bank-details) · [②](#-second-person) · [③](#-company-link) · [④](#-wire) · [⑤](#-proof) · [⑥](#-purchase) · [⑦](#-screen)
- [4. Reference](#4-reference): [Class diagram](#class-diagram) · [Schema](#data-model-and-schema-changes) · [Existing code](#changes-to-existing-code-needs-approval) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

## 1. The idea

### What this adds

- Two records: bank details and wires. Both need a second person.
- A link from the SPV to its portfolio company, and from the wire to the existing purchase record.
- It follows the KYC bank-change control (`BankDetailChange`) and the Filings proof upload (`SpvFilingEvidence`).

### What exists today

| Need | In the code today | Used here |
|---|---|---|
| Send money | **Nothing does.** Payout files are written for the user to upload at the bank; the Plaid link asks for transactions only (`plaid_client.rb:40`) | CapHive records; the bank sends |
| Fund's bank account | Only `payout_file_formats.offset_account_number`, an optional file setting | Left alone |
| Routing number check | `AbaRouting` | Reused |
| Second person on bank changes | `BankDetailChange`, tied to an investor's KYC | Pattern copied, not the table |
| Second person on approvals | Maker–checker, for calls and distributions, off unless the firm switches it on | Rule copied, always on ([D3](#d3-always-two-people)) |
| Purchase record | `PortfolioInvestment` and its New form | Reused unchanged |
| Target company | Text in `spv_settings.target_company` | Kept, plus a real link |
| Cash in the books | Derived from the purchase, not from a payment | Unchanged: a wire writes no ledger entry |

### The idea in one picture

```mermaid
flowchart LR
    A["① Bank details<br/>SPV's and company's"]
    B["② Second person<br/>checks and confirms"]
    C["③ Company link<br/>who we are buying"]
    D["④ Wire<br/>amount, approved"]
    E["⑤ Proof<br/>sent, received"]
    F["⑥ Purchase<br/>the shares bought"]
    G["⑦ Bank & Wires<br/>screen and next step"]
    A -- "waiting" --> B
    B -- "confirmed<br/>details" --> D
    C -- "pays only<br/>this company" --> D
    B -- "approves" --> D
    D -- "sent at<br/>the bank" --> E
    E -- "paid for" --> F
    F -- "what is left<br/>to do" --> G
```

### Key concepts

```mermaid
flowchart TB
    S["SPV"] --> O["Own account"]
    S --> T["Target company"]
    T --> P["Company's account"]
    O --> W["Wire"]
    P --> W
    W --> X["Proof"]
    W --> Q["Purchase"]
    T --> Q
```

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| US SPV | `Fund#us_spv?` | Northstar SPV I | `funds.vehicle_type`, `market` |
| Target company | An `Investor` of category Portfolio Company | Northstar Robotics | `spv_settings.portfolio_company_id` |
| Own account | Where members pay in and wires leave from | ••4410 | `spv_bank_accounts`, purpose `own` |
| Company's account | Where the wire goes | ••7025 | `spv_bank_accounts`, purpose `company` |
| Wire | One payment to the company | #1, $1,940,000 | `spv_wires` |
| Bank reference | The bank's trace number | 20270121HARB000482 | `spv_wires.bank_reference` |
| Proof | The bank's receipt | PDF | `documents`, owner the wire |
| Purchase | What was bought | 97,000 shares | `portfolio_investments` |
| Left | Received − live wires − paid back to members | $60,000 | Not stored |
| Live wire | Not cancelled, not sent back | #1 | From `status` |

#### Two-person check

- **What:** the maker enters; a checker, another person with the Approver role, confirms. **Why:** a wire can't be recalled.

| Kind | Maker | Checker does | Example |
|---|---|---|---|
| New or changed bank details | Priya | Phones a known number, ticks the box, confirms | New account for Northstar |
| Wire | Priya | Compares with the agreement, approves | $1,940,000 |

- **Does not cover:** the payment typed at the bank, or two people acting together.

```mermaid
sequenceDiagram
    participant P as Priya, maker
    participant C as CapHive
    participant D as Dev, checker
    P->>C: enter
    C-->>D: please check
    C--xP: may not confirm own entry
    D->>C: confirm or reject
```

- **Rules:** the maker is the real person, so support signed in as a client can't confirm. No exception for a firm with one approver ([Q1](#risks-and-open-questions)).

### Walkthrough: one example, start to finish

Northstar SPV I holds $2,000,000. ✓ done, ● we are here (not done yet), ○ later, ↺ went back.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Jan 5, 2027 | Priya enters both accounts and picks Northstar | Bank details (①) save as waiting; the company link (③) is set | **● Confirm bank details**<br>○ Approve wire<br>○ Send wire<br>○ Link purchase |
| 2 | Jan 6 | Dev phones and confirms both | The second person (②) turns them on | ✓ Confirm bank details<br>**● Approve wire**<br>○ Send wire<br>○ Link purchase |
| 3 | Jan 18 | Priya prepares $1,940,000 | The wire (④) keeps the ids of both accounts | Same as row 2 |
| 4 | Jan 19 | An email gives "new" details; Priya enters them | Bank details (①) add a waiting row; the wire (④) can't be approved | **↺ Confirm bank details**<br>○ Approve wire<br>○ Send wire<br>○ Link purchase |
| 5 | Jan 19 | Dev phones, it is a fraud, he rejects | The second person (②) keeps the old row | ✓ Confirm bank details<br>**● Approve wire**<br>○ Send wire<br>○ Link purchase |
| 6 | Jan 20 | Dev approves | The wire (④) is approved | ✓ Confirm bank details<br>✓ Approve wire<br>**● Send wire**<br>○ Link purchase |
| 7 | Jan 21 | Priya sends it at the bank and saves the receipt | Proof (⑤) stores date, reference, file | ✓ Confirm bank details<br>✓ Approve wire<br>✓ Send wire<br>**● Link purchase** |
| 8 | Jan 22 | Northstar confirms; Priya records 97,000 shares and links them | The purchase (⑥) is an ordinary one | ✓ all four |

**What to notice:** nothing was edited, only added; the fraud stopped at row 5; books and valuations start from the ordinary purchase in row 8.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Add, never edit | Old details stay in use until new ones are checked | [①](#-bank-details) |
| Two people, always | Not a firm setting | [②](#-second-person) |
| Record, don't pay | CapHive holds approval and proof | [⑤](#-proof) |
| One purchase record | The existing one | [⑥](#-purchase) |

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse `BankDetailChange`? | It needs an investor's KYC and keeps only the last 4 digits. A wire needs the full number |
| Why not a payout file? | Payout files pay investors of a distribution by ACH. This is one wire to a company |

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① SpvBankAccount<br/><i>own and company</i>"]:::new
    B["② SpvMoneyAccess<br/>+ policies<br/><i>maker is not checker</i>"]:::new
    C["③ SpvSetting<br/><i>portfolio_company_id</i>"]:::mod
    D["④ SpvWire<br/>+ SpvWirePrepare<br/><i>status and amount</i>"]:::new
    E["⑤ SpvWireEvidence<br/><i>reference, receipt</i>"]:::new
    F["⑥ PortfolioInvestment<br/><i>existing purchase</i>"]:::reuse
    G["⑦ SpvMoneyController<br/>+ SpvMoneySummary<br/><i>cards and next step</i>"]:::new
    A -- "waiting" --> B
    B -- "confirmed<br/>details" --> D
    C -- "pays only<br/>this company" --> D
    B -- "approves" --> D
    D -- "sent at<br/>the bank" --> E
    E -- "paid for" --> F
    F -- "what is left<br/>to do" --> G
```

Green new, amber modified, grey reused. New code sits in the existing pack `app/packs/funds/spv`.

### What each box does

| # | Box | What it does | When | What it decides | Details |
|---|---|---|---|---|---|
| ① | `SpvBankAccount` | Holds one set of details | Entered, confirmed, rejected | Are they usable | [→](#-bank-details) |
| ② | `SpvMoneyAccess` and policies | One rule for who may check | Every confirm and approve | Is this a second person | [→](#-second-person) |
| ③ | `SpvSetting` | Links SPV to company | Once | Whom a wire may pay | [→](#-company-link) |
| ④ | `SpvWire`, `SpvWirePrepare` | The payment and its approval | Each payment | May it be sent | [→](#-wire) |
| ⑤ | `SpvWireEvidence` | Reference, receipt, arrival | After the bank | Is the proof complete | [→](#-proof) |
| ⑥ | `PortfolioInvestment` | The purchase, as today | After sending | Does it fit the wire | [→](#-purchase) |
| ⑦ | `SpvMoneyController`, `SpvMoneySummary` | Cards, next step, list | On view | What is left to do | [→](#-screen) |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    actor D as Dev
    participant C as SpvWiresController
    participant W as SpvWire
    participant K as Bank website
    participant I as Purchase form
    P->>C: prepare 1,940,000
    C->>W: create with both account ids
    C-->>D: wire needs approval
    D->>C: approve
    C->>W: approved, details unchanged
    P->>C: show bank details
    C-->>P: full number, look is logged
    P->>K: sends the wire, outside CapHive
    P->>C: mark as sent, with receipt
    P->>C: mark as received
    P->>I: record purchase, prefilled
    P->>C: link purchase
```

### Lifecycles

**Bank details**

```mermaid
stateDiagram-v2
    [*] --> waiting: entered
    waiting --> confirmed: second person
    waiting --> rejected: with reason
    waiting --> replaced: newer entry
    confirmed --> replaced: change<br/>confirmed
```

**Wire**

```mermaid
stateDiagram-v2
    [*] --> waiting: prepared
    waiting --> approved: second person
    waiting --> cancelled: with reason
    approved --> cancelled: with reason
    approved --> sent: receipt
    sent --> received: arrived
    sent --> returned: sent back
```

| State | Counts in "Left" | Allowed next |
|---|---|---|
| waiting, approved | Yes | Cancel, and the next step |
| sent, received | Yes | Link purchase |
| cancelled, returned | No | Nothing |

### What users see

| Place | Before | After | Mock |
|---|---|---|---|
| SPV page › Cash Flows | Calls, Distributions | Plus **Bank & Wires** | [1](mocks.html#screen) |
| Bank details popups | None | Add, check | [2](mocks.html#bank) |
| Company popup, SPV details card | Typed name | Choose, link | [3](mocks.html#company) |
| Wire page and its popups | None | New | [4](mocks.html#wire) |
| New purchase form | As is | As is, opened prefilled | [5](mocks.html#purchase) |
| Call notice | Text typed in the template | Optional bank fields | [6](mocks.html#notice) |

```
SPVs › Northstar SPV I › Cash Flows · Bank & Wires
① Next: Send wire #1 at your bank, then mark it as sent.        [Prepare wire]
② cards: Received | Wires | Paid back | Left
③ SPV's bank account            Target company
④ table: # | To | Amount | Date | Status | Purchase | Actions
```

| Step | The user… | They see |
|---|---|---|
| ① | reads the next step | who must act, and why a button is missing |
| ② | checks the money | what CapHive counts, with help text |
| ③ | adds or checks details | who entered, who checked, when |
| ④ | opens a wire | its page |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Bank & Wires | Tab | `spv_offerings/show` (Filings tab) | As the SPV page | Under Cash Flows (`layouts/_dropdown_tab`) | Lazy frame, reloads after a popup | 4; "Wires" equals the live rows below | None: an SPV has a handful | Buttons | ⓘ on cards and titles | As the page |
| Wire page | Show | `spv_filings/show`, `_show` | SPVs › SPV › Wire #1 | None | Detail frame | None | None | Buttons | ⓘ on terms | `container-fluid mw-100` |
| Entry popups | Form | `spv_filings/_modal`, `new_evidence` | — | — | Modal frame, refusal in place | — | — | Save | Line under fields | — |
| Check and approve popups | Confirm | `_verify_bank_change_modal`, `spv_action_summary` | — | — | Modal frame | — | — | Confirm, Reject | Cards | — |

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | One table for both kinds of bank details | Same fields, same check |
| D2 | A change is a new row | Nothing in use can be swapped silently |
| D3 | Always two people | Not left to a setting that is off by default |
| D4 | Record the wire, don't send it | No code or licence to move money |
| D5 | Use the existing purchase form | Its rules and valuations stay in one place |
| D6 | Warn when money is short, don't block | CapHive is not the bank |

#### D1 One table

- **Problem:** the SPV's and the company's details need the same encryption, check and history.
- **Decision:** `spv_bank_accounts` with `purpose` own or company.
- **Why:** one rule to test.
- **Not chosen:** columns on `spv_settings` (no history) or on `investors` (a core model every fund uses).
- **Where:** ①.

#### D2 Add, never edit

- **Problem:** an edited account number would change a wire already approved.
- **Decision:** values are read-only once saved. A wire points at the rows it was approved with.
- **Why:** the approver's picture can't change afterwards.
- **Not chosen:** edit plus "withdraw approval", as calls do. It needs change tracking for no gain.
- **Where:** ① ④.

#### D3 Always two people

- **Problem:** the firm's maker–checker setting is off by default and covers calls and distributions only.
- **Decision:** the check here ignores it.
- **Why:** this is the largest single payment an SPV makes.
- **Not chosen:** the "only approver" exception KYC changes have. See [Q1](#risks-and-open-questions).
- **Where:** ②.

#### D4 Record, don't send

- **Problem:** "outgoing wire" could mean CapHive pays.
- **Decision:** the user sends it at the bank. Buttons say "Mark as sent", never "Send".
- **Why:** no payment code exists. Sending needs a bank partner.
- **Not chosen:** a wire file for the bank. Formats differ by bank, for one payment per SPV.
- **Where:** ④ ⑤.

#### D5 Existing purchase form

- **Problem:** a purchase also creates a cost price, a holding and checks custom fields.
- **Decision:** open `portfolio_investments/new` with company, date and amount filled in through its URL, then link the result.
- **Why:** no change to portfolio code.
- **Not chosen:** creating the purchase from a popup. It would miss the firm's own required fields.
- **Where:** ⑥.

#### D6 Warn, don't block

- **Problem:** a deposit may be at the bank but not yet matched in CapHive.
- **Decision:** both people see the shortfall and may go on.
- **Why:** blocking a closing over a bookkeeping delay costs the deal.
- **Not chosen:** a hard stop, or the bank feed's balance (it holds deposits only, `plaid_feed_sync.rb` skips outgoing).
- **Where:** ④ ⑦.

**FAQ**

| Question | Answer |
|---|---|
| Can a wire be sent before approval? | At the bank, yes: CapHive can't stop it. The screen refuses to mark it sent, and shows no account number |
| Does the bank feed confirm the wire? | No. Outgoing rows are skipped today. A later change could match them |

## 3. One card per box

### ① Bank details

`SpvBankAccount` is one set of details, for the SPV or the company.

| Owns | Reads | Produces |
|---|---|---|
| Values, status, who and when | `AbaRouting` | The confirmed row per purpose |

- `live_key` allows one waiting and one confirmed row per SPV and purpose, even on a double click.
- A newer entry replaces a waiting one. The confirmed one is replaced only on confirm.
- `SpvWireInstructions` is a small reader for call notices: bank, routing, account name, account number, SWIFT, phone. With no confirmed row it raises "Confirm the SPV's bank account first", and the notice job already reports such errors.

**Worked examples:** H1, H3, H8, E1, E5, E6, X1, X12. **FAQ**

| Question | Answer |
|---|---|
| Is this the payout file's account? | Not linked. That is a file setting; this change leaves it alone |
| A change waits: what do notices print? | The confirmed account |

### ② Second person

`SpvMoneyAccess` answers who may look, edit and check. The policies ask it.

| Owns | Reads | Produces |
|---|---|---|
| The rule | `SpvFilingAccess.fund_viewable?`, `fund_editable?`, Approver role, the maker | Yes or no |

| Role | See | Enter, prepare, mark sent | Confirm, approve | See the full number |
|---|---|---|---|---|
| Can edit the SPV | Yes | Yes | No | Approved wire only |
| Can edit + Approver, not the maker | Yes | Yes | Yes | While checking it; approved wire |
| Read-only staff | Yes | No | No | No |
| Support signed in as a client | Yes | Yes | No | No |
| Investor, adviser, other firm | No | No | No | No |

- The checker needs every digit to compare on the phone. Each view is recorded as a security event.

**Worked examples:** X2, X3, X13, X14. **FAQ**

| Question | Answer |
|---|---|
| May the person who confirmed the account approve the wire? | Yes. Each step still has two people |

### ③ Company link

`spv_settings.portfolio_company_id` points at the portfolio company. The typed `target_company` stays: it is set before the company record exists.

| Owns | Reads | Produces |
|---|---|---|
| The link | The firm's portfolio companies | A link on the SPV page; the only allowed payee |

- "Create company" opens the existing new-company form, as the purchase form does today.
- Changing the company replaces its bank details; refused while a live wire exists.

**Worked examples:** H2, X9. **FAQ**

| Question | Answer |
|---|---|
| Is it linked by matching the name? | No. A person picks it |

### ④ Wire

`SpvWirePrepare` locks the SPV's row, checks both accounts and creates the wire. `SpvWire` moves between states.

| Owns | Reads | Produces |
|---|---|---|
| Amount, date, account ids, status | ① ③ | An approved wire |

```mermaid
flowchart TD
    A["Both accounts<br/>confirmed?"] -- "no" --> X["Refused"]
    A -- "yes" --> B["No change<br/>waiting?"]
    B -- "no" --> X
    B -- "yes" --> C["Amount above 0?"]
    C -- "no" --> X
    C -- "yes" --> D["Wire created,<br/>warn if short"]
```

- The first two checks run again at approval, on the wire's own account ids.
- The purchase agreement can be attached. If not, the approver sees "No agreement attached".

**Worked examples:** H4, E3, E8, E10, X4–X6, X10, X11. **FAQ**

| Question | Answer |
|---|---|
| Wrong amount? | Cancel and prepare again |
| Details change after approval? | The number is hidden. "Mark as sent" stays, in case it already went |

### ⑤ Proof

`SpvWireEvidence` stores the sent date, reference and receipt, as `SpvFilingEvidence` does for filings.

| Owns | Reads | Produces |
|---|---|---|
| File checks: PDF, PNG, JPG up to 20 MB | The file's real type | `sent`, then `received` or `returned` |

- Receipts sit in a folder of their own, not under the SPV's folder, because sharing that folder with an investor would share them too (same reason as `SpvFiling#folder_path`).

**Worked examples:** H5, H6, E4, X7. **FAQ**

| Question | Answer |
|---|---|
| Who confirms arrival? | A person, naming who at the company said so |

### ⑥ Purchase

The existing `PortfolioInvestment`. The wire stores its id; the purchase knows nothing of the wire.

| Owns | Reads | Produces |
|---|---|---|
| The fit check | Fund, company, buy not sell, not a what-if | Linked wire; difference in amount |

- The link list offers purchases of this SPV and company, with one of the same amount chosen first.
- A deleted purchase counts as not linked.

**Worked examples:** H7, E2, E7, E11, X8. **FAQ**

| Question | Answer |
|---|---|
| Does the wire post to the books? | No. The ledger already derives cash out from the purchase; a second entry would double it |

### ⑦ Screen

`SpvMoneySummary` works out the cards and the next step in a few queries.

| Owns | Reads | Produces |
|---|---|---|
| Four figures, the next step | ①–⑥ | Tab and wire page |

| Card | Figure |
|---|---|
| Received | Verified money from members (`capital_commitments.collected_amount_cents`) |
| Wires | Live wires |
| Paid back | Completed distribution payments, net |
| Left | Received − Wires − Paid back |

**Worked examples:** H4, E3, E4, E9, E10, E12. **FAQ**

| Question | Answer |
|---|---|
| Why can "Left" differ from the bank? | Fees and costs paid at the bank are not in it. The card says so |

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Records {
        class SpvBankAccount {
            <<model>>
            +confirm!(by)
            +reject!(by, reason)
            +masked_number()
        }
        class SpvWire {
            <<model>>
            +approve!(by)
            +cancel!(by, reason)
            +live?()
        }
        class SpvSetting {
            <<model>>
            +portfolio_company
        }
    }
    namespace Work {
        class SpvWirePrepare {
            <<service>>
            +call(fund, params, user)
        }
        class SpvWireEvidence {
            <<service>>
            +call(wire, params, user)
        }
        class SpvMoneySummary {
            <<service>>
            +figures()
            +next_step()
        }
        class SpvWireInstructions {
            <<reader>>
        }
    }
    namespace Web {
        class SpvMoneyController
        class SpvBankAccountsController
        class SpvWiresController
        class SpvMoneyAccess {
            <<rule>>
            +viewer?()
            +editor?()
            +checker?()
        }
    }
    namespace Existing {
        class PortfolioInvestment
        class CapitalRemittanceDocGenerator
    }
    SpvWire --> SpvBankAccount : from and to
    SpvWire --> PortfolioInvestment : paid for
    SpvWiresController --> SpvWirePrepare
    SpvWiresController --> SpvWireEvidence
    SpvWiresController --> SpvMoneyAccess
    SpvBankAccountsController --> SpvMoneyAccess
    SpvMoneyController --> SpvMoneySummary
    CapitalRemittanceDocGenerator --> SpvWireInstructions
    SpvWireInstructions --> SpvBankAccount
    SpvWirePrepare --> SpvSetting
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o{ spv_bank_accounts : has
    funds ||--o{ spv_wires : has
    funds ||--o| spv_settings : has
    investors |o--o{ spv_settings : "target of"
    spv_bank_accounts ||--o{ spv_wires : "from, to"
    portfolio_investments |o--o{ spv_wires : "paid by"
    spv_bank_accounts {
        string purpose
        string routing_number
        string account_number
        string status
        string live_key
    }
    spv_wires {
        integer number
        decimal amount_cents
        string status
        string bank_reference
        bigint portfolio_investment_id
    }
```

**`spv_bank_accounts`** is new: one row per set of details ever entered.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | New | Firm and SPV |
| `purpose` | New | own or company |
| `portfolio_company_id` | New | Whose account it is; blank for own |
| `account_name` | New | Name on the account; banks compare it |
| `bank_name`, `routing_number` | New | Where the money goes |
| `account_number` | New, encrypted | Needed in full once, to send |
| `swift_code` | New, optional | Members wiring in from abroad |
| `contact_name`, `contact_phone` | New | The known number to call |
| `status` | New | waiting, confirmed, rejected, replaced |
| `live_key`, unique | New | One waiting and one confirmed per purpose |
| `created_by_id` | New | The maker |
| `checked_by_id`, `checked_at`, `reject_reason` | New | The checker's answer |
| timestamps; index on `fund_id` | New | History order; lookup |

**`spv_wires`** is new: one row per payment to the company.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | New | Firm and SPV |
| `number`, unique with `fund_id` | New | "Wire #1" |
| `from_account_id`, `to_account_id` | New | The exact details approved |
| `portfolio_company_id` | New | Payee, for the purchase check |
| `amount_cents`, `currency` | New | What is sent |
| `planned_on`, `note` | New | When and why |
| `status` | New | See [Lifecycles](#lifecycles) |
| `form_token`, unique | New | A double click makes one wire |
| `created_by_id`, `approved_by_id`, `approved_at` | New | Two people |
| `sent_on`, `bank_reference`, `sent_by_id` | New | Proof of sending |
| `received_on`, `received_from`, `received_by_id` | New | Proof of arrival |
| `closed_reason`, `closed_by_id`, `closed_at` | New | Why cancelled or sent back |
| `portfolio_investment_id`, index | New | The purchase; two wires may share it |
| `document_folder_id` | New | Agreement and receipt |
| timestamps | New | Order |

**`spv_settings`** changes to hold a real link beside the typed name.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `portfolio_company_id`, index | Added, nullable | The company record; blank on existing SPVs |

#### Changes to existing code (needs approval)

| Where | Change | Effect on other funds |
|---|---|---|
| `SpvSetting` | One association and its same-firm check | None: SPVs only |
| `spvs/_details` | Target company becomes a link when set | None |
| `funds/_owner_fund_details` | One item in the Cash Flows menu, US SPVs only | None |
| `CapitalRemittanceDocGenerator` | One extra template key, `spv_bank`, US SPVs only | None: key absent |
| `SpvConversionUndo` | Refuses once a wire was approved | None |
| `SecurityEventCatalogue` | One kind: full bank details viewed | None |
| Log filter, `DevPiiScrubber` | Cover the new account number | None |

`Fund`, `Investor`, `PortfolioInvestment`, payout files, matching, ledger and mailers are not changed.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | row and its maker | the rule never writes |
| ① ③ → ④ | ids of confirmed rows, company id | a wire never copies or edits details |
| ④ → ⑤ | an approved wire | proof can't approve |
| ⑤ → ⑥ | purchase id | portfolio code knows nothing of wires |
| ① → call notice | read-only reader | US SPVs only |

### Notifications

New `SpvWireNotifier` and its own small mailer, copied from `SpvFilingNotifier`. Existing mailers are untouched.

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Bank details need checking | Entered | Other approvers who can edit the SPV (`PayoutApprovers.for`) | Email, in-app | No | On | Per entry |
| Bank details confirmed or rejected | Checked | The maker | Email, in-app | No | On | Per entry |
| Bank account changed | A change is confirmed | Company admins | Email, in-app | No | On | Per change |
| Wire needs approval | Prepared | Other approvers | Email, in-app | No | On | Per wire |
| Wire approved, cancelled or sent back | State changes | The preparer and approver, except the person who did it | Email, in-app | No | On | Per change |

- **Investors:** nothing is sent. An email saying "our bank account changed" is what fraudsters send. The check popup says how many notices went out with the old account, so the manager can call ([Q4](#risks-and-open-questions)).
- Messages carry the last 4 digits only.

### Cross-cutting concerns

#### Transactions and errors

- Prepare, confirm and approve lock the SPV's fund row, then the record, re-check, and save in one transaction.
- A refusal shows in the open popup, which keeps what was typed. Other errors roll back and are reported with ids only.

#### Performance

| Page / job | Rows | Query budget | Preloads / grouped | Per-row avoided |
|---|---|---|---|---|
| Bank & Wires tab | 50 wires | ≤ 15 | People, accounts and purchases preloaded; three sums | Names and purchase per wire |
| Wire page | 1 | ≤ 15 | People, accounts, documents | — |
| SPV page | 1 | +1 | Company | — |
| Call notices | 100 members | +1 per run | Reader kept per run | A lookup per notice |

#### Architecture and design patterns

| # | Pattern | How applied | Existing example | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Inside `funds/spv` | SPV conversion | all |
| 2 | Thin controllers | Services with a result | `SpvFilingEvidence` | ④ ⑤ |
| 3 | Single responsibility | Rule, records and figures apart | `SpvFilingAccess` | ② ⑦ |
| 4 | Reuse first | `AbaRouting`, `WithFolder`, `PayoutApprovers` | — | ① ⑤ |
| 5 | Configuration as data | N/A — no settings | — | — |
| 6 | State machines | Allowed moves in one table per model | `PayoutBatch` | ① ④ |
| 7 | Append-only | Bank details never edited | `BankDetailChange` | ① |
| 8 | Background work | Emails only | `PayoutNotifyJob` | ⑦ |
| 9 | Notifications | Notifier with fixed text | `SpvFilingNotifier` | — |
| 10 | UI | Named screens copied, no new CSS | Screen standards | ⑦ |
| 11 | Queries, money | `_cents`, sums in SQL | — | ⑦ |
| 12 | AI | Not used: no AI may fill bank details | — | — |
| 13 | Rollout | US SPVs of `enable_spv` firms | SPV changes | all |
| 14 | YAGNI / DRY | One payee, one currency | — | ④ |

#### Security

| # | Item | How met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Records through `policy_scope`, then a policy method per action | ② | X13 |
| 2 | Tenant isolation | `entity_id`, `fund_id` copied from the SPV, read-only; company and purchase checked for firm and SPV | ① ③ ⑥ | X8, X13 |
| 3 | Mass assignment | Typed fields only; never status, maker, checker or account ids | controllers | X4, X13 |
| 4 | No code from data | None evaluated | — | N/A |
| 5 | Injection | Bound values, escaped views | — | X1 |
| 6 | Background jobs | Email job takes ids | — | H4 |
| 7 | Files | Real type and size checked; staff-only folder | ⑤ | X7 |
| 8 | AI | N/A — no AI and no assistant lookup tool | — | — |
| 9 | Webhooks, tokens | `form_token` only stops repeats; it grants nothing | ④ | E8 |
| 10 | Rate and cost | N/A — no costly call | — | — |
| 11 | Audit | Every state change audited, account number redacted | ① ④ | H1, H4 |
| 12 | Verification | Brakeman, bundler-audit, security feature | — | X13 |
| 13 | Merge fields | `spv_bank` is a small reader with six fields, not a record | ① | H8 |
| 14 | File names | N/A — not used as paths | — | — |
| 15 | Hosts and URLs | Emails use the existing safe link helper | — | N/A — reused |
| 16 | Enforce at endpoint | Same policy for button and action; state checked in the model | ② ④ | X4, X11, X13 |
| 17 | Impersonation | Support can't confirm, approve or view numbers; the real person counts as maker | ② | X14 |
| 18 | Second person on money | Always, no exception | ② | X2, X3 |
| 19 | Approval flags | Never accepted from a form | controllers | X13 |
| 20 | Security events | Viewing a full number, while checking or for a wire, is recorded | ② ④ | H1, H5 |
| 21 | PII and secrets | `encrypts`, masked, filtered from logs, scrubbed in dev copies | ① | H1 |
| 22 | Emails with access | Signed-in links, last 4 only | — | H4 |
| 23 | Front end | Escaped; no HTML built in JS | views | N/A — standard escaping |
| 24 | Inbound / switch-on | N/A — nothing inbound | — | — |

### Worked examples

The cases, with figures, are in [business-rules.md](business-rules.md): H1–H8, E1–E12, X1–X14.

### Testing

- Cucumber only, through the real screens, reusing `spv_steps.rb`. Each scenario and the code behind it carry the ID.

### Risks and open questions

| Risk | Mitigation |
|---|---|
| People tick "checked by phone" without calling | The popup shows the number to call and records the name; nothing in software can prove the call |
| A wire is sent at the bank without approval here | Ask the bank for two-person approval; the guide says so |
| One-approver firms can't use it | Q1 |

| # | Decision needed | Recommendation |
|---|---|---|
| Q1 | Allow a firm with only one approver to confirm its own entries, with a warning, as KYC bank changes do? | No. Add a second approver, such as the fund administrator |
| Q2 | Is recording the wire enough, with the user sending it at the bank? | Yes for now; sending needs a bank partner |
| Q3 | US banks and the target company only in the first version? | Yes; lawyers' and manager's payments later |
| Q4 | When the SPV's own account changes, should CapHive tell members? | No; show the count and let the manager call |
| Q5 | Warn, not block, when a wire is more than the money left? | Yes |
| Q6 | Approve the [changes to existing code](#changes-to-existing-code-needs-approval)? | Yes; none acts outside US SPVs |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| two-approvers | production_us | Check each SPV firm has two people with SPV edit rights, one or more an Approver | Otherwise nothing can be confirmed | Answer recorded per firm |
| qa | staging_in | Run [qa-checklist.md](qa-checklist.md) | Money feature | Signed off |

**FAQ**

| Question | Answer |
|---|---|
| Does this need a backfill? | No. The company link and accounts stay blank until someone fills them |
| Can it be switched off? | It shows only for US SPVs of `enable_spv` firms |

## Approval (2026-12-29)

Approved by the user with the recommended answers to the open questions. Build after the current tests and review fixes are committed.

One change to the recommendations: when the SPV bank account changes, members who still owe money ARE told (guards against wire fraud). This overrides any text above saying members are not told.
