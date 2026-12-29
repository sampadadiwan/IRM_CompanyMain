# Jarvis: managing a capital distribution

**In one line:** Jarvis can prepare any step of running a distribution; the person confirms it on screen with their passkey; only then does anything change.

| | |
|---|---|
| Status | Built. Migration not run. Cucumber features pass with mocks |
| Switch | `enable_jarvis` for all of Jarvis, and `jarvis_changes_allowed` for making changes (per firm, off by default; added Dec 27, 2026) |
| Code | `app/packs/ai/distribution_actions/`, `app/packs/ai/jarvis/services/jarvis_distribution_tools.rb`, `app/packs/ai/mcp_server/ontology/capital_distribution_management.yml` |
| Tests | `features/ai/jarvis/jarvis_distribution_management.feature`, `jarvis_distribution_panel.feature` |

## 1. Key concepts

| Term | Meaning |
|---|---|
| **Action** | One thing the distribution page has a button for: approve, mark payments completed, … |
| **Plan** (`DistributionActionPlan`) | For one user and one distribution: each action's state, what it would do, and what is in the way |
| **Proposal** (`DistributionActionProposal`) | A stored "please confirm this": the action, its arguments, the figures shown, and a challenge. Lives 5 minutes. One open proposal per person |
| **Fingerprint** | A hash of the figures the person was shown. Worked out again on confirming; different means nothing is done |
| **Challenge** | Random bytes tied to this proposal. The passkey signs them, so an answer for one proposal is no use for another |
| **Card / popup** | The card sits on the Jarvis panel; its button opens the popup that lists the effects and asks for the passkey |
| **Maker–checker** | A firm's rule that whoever prepared a distribution can't also approve it |

## 2. The picture

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as Jarvis (Gemini)
    participant S as CapHive
    M->>J: "Approve Distribution 3"
    J->>S: propose_distribution_action
    S->>S: allowed? possible now?
    S-->>M: card on the panel (nothing changed)
    S-->>J: "Nothing has been done yet"
    M->>S: opens the card, presses the passkey button
    S->>S: passkey ok? still open? still allowed? same figures?
    S->>S: approve
    S-->>M: "Distribution 3 is approved."
    S-->>J: "Distribution update: Distribution 3 is approved."
```

```mermaid
stateDiagram-v2
    [*] --> proposed
    proposed --> confirmed: passkey, all checks pass
    proposed --> refused: a check fails
    proposed --> superseded: a newer proposal
    confirmed --> [*]
    refused --> [*]
    superseded --> [*]
```

An expired proposal stays `proposed` but can no longer be confirmed.

## 3. What Jarvis can and cannot do

| Action | Same as the page's | When it runs |
|---|---|---|
| `approve` | Approve | At once |
| `request_approval` | Request approval | Emails the approvers |
| `generate_notices` | Generate Documents | Background job |
| `mark_payments_completed` | Mark Payments Completed; all unpaid, or the investors named | Background job |
| `email_investors` | Send Payment Notifications | Background job |
| `redeem_units` | Redeem Units | Background job |
| `recompute_fees` | Recompute Fees | Background job |
| `edit_details` | Edit form, name and date only | At once; a new date also recomputes fees |
| new distribution | New Distribution form | At once; payments are made in the background |

| Left on the page | Why |
|---|---|
| Approving notices | They must be read first |
| Changing amounts, unit prices, fee lines | Too easy to mishear a figure in a saved record |
| Uploading payments | Needs a file |
| Deleting | Never by voice |
| A dealing date's distribution | Managed on the dealing date's page |

## 4. Tools

| Tool | Who has it | Changes anything? |
|---|---|---|
| `list_distribution_work` | MCP clients, Support Assistant, Jarvis | No |
| `list_distribution_payment_gaps` | MCP clients, Support Assistant, Jarvis | No |
| `plan_capital_distribution_actions` | MCP clients, Support Assistant | No |
| `distribution_options` | Jarvis (the same plan, in spoken words) | No |
| `propose_distribution_action` | Jarvis | Writes a proposal only |
| `propose_new_distribution` | Jarvis | Writes a proposal only |

The MCP registry also feeds the Support Assistant, so **no MCP tool writes**. The three read-only lookups are offered to every firm with MCP on (owner, Dec 22, 2026); Jarvis's tools follow `enable_jarvis`.

## 5. Decisions

| Problem | Decision | Why | Not chosen |
|---|---|---|---|
| A misheard "yes" could move money | Jarvis has no confirm tool; a passkey is required | Speech is not proof of who spoke or what they saw | Spoken confirmation |
| Which switch? | `enable_jarvis` | It is the master switch for all of Jarvis (owner, Dec 22, 2026) | A separate flag |
| Rules could drift from the page | The plan asks `CapitalDistributionPolicy` and the journey's own counts | One definition | A second set of rules for Jarvis |
| Figures can move in 5 minutes | Fingerprint, refused if different | "Close enough" is not what was agreed | Applying to today's figures |
| A misheard name | The popup lists who will be marked, with folio and amount | A count alone can't be checked | "Only the ones you named" |
| Emails can't be recalled | The email job is given the exact payments shown | More may be completed before it runs | Everyone completed by then |
| Thousands of payments | Marked in a job, one row lock each | A web request would time out | Marking them in the request |

## 6. Workflow journey

| # | Meera does | She sees | Changed |
|---|---|---|---|
| 1 | "Which distributions need attention?" | Distribution 3: approval, payment | Nothing |
| 2 | "Approve it" | A card: 2 payments, ₹1,00,00,000 | A proposal |
| 3 | Opens the card | What will happen, and any warnings | Nothing |
| 4 | Presses **Approve with passkey** | "Distribution 3 is approved." Jarvis says it too | Approved, in her name |
| 5 | "Mark Arora paid" → confirms | "being marked completed", then an alert when done | Arora's payment completed |
| 6 | "Email the investors" → confirms | "being sent", then an alert | Emails to completed, un-emailed payments |

## 7. Worked examples

Distribution 3 of Demo Fund II: Arora Holdings ₹60,00,000 and Bluepeak Family ₹40,00,000, both unpaid, not approved.

| ID | Happens | Result |
|---|---|---|
| H1 | "Which distributions need attention?" | Distribution 3, waiting for approval and payment |
| H2 | "Who isn't paid yet?" | Arora and Bluepeak, total 2 |
| H3 | "What can I do with it?" | Approve: yes, 2 payments. Email: must be approved first |
| H4 | Approve, then passkey | Approved by Meera; no email sent |
| H5 | "Mark Arora paid" | Only Arora completed |
| H6 | "Mark them all paid" | Both completed |
| H7 | "Distribute 10 lakh, call it Distribution 4" | Created, unapproved, shares by commitment percentage |
| H8 | "Rename it Exit proceeds" | Renamed; still unapproved |
| H9 | The whole of H4 by voice in the panel | Card shows the outcome; Jarvis is told |
| E1 | Email before approval | Refused: "It must be approved first." No proposal |
| E2 | An argument the action doesn't take, or an empty list of names | Refused; never widened to everyone |
| E3 | "Mark both paid" but one was named | The card says the count differs |
| E4 | Edit with nothing to change | Asks for the new name or date |
| E5 | Arora's amount changes before the tap | Nothing done: ask again |
| E6 | A newer proposal replaces it | The old one can't be confirmed |
| E7 | Six minutes later | Expired |
| E8 | Confirmed twice | The second does nothing |
| E9 | Cancel on the passkey prompt | "Cancelled. Nothing was done." |
| E10 | "Mark Arora paid" when Arora Holdings is unpaid and Arora Trust is paid | Asks which Arora |
| E11 | More payments are completed after she confirmed the emails | Only the payments she was shown are emailed |
| X1 | Another firm's distribution | "not found or no access" |
| X2 | An investor user | The lookups are not offered |
| X3 | Jarvis proposes, nobody confirms | Nothing changes |
| X4 | A passkey answer signed for another proposal | Refused |
| X5 | Meera prepared it; the firm needs a second person | Refused: request approval instead |
| X6 | Her Approver role is removed before the tap | Refused |
| X7 | A colleague opens her proposal | "Not found" |
| X8 | `enable_jarvis` switched off | No tools, no instruction text, and an open card can't be confirmed |
| X9 | The browser sends one call twice | One proposal |

## 8. Security

| Threat | Guard |
|---|---|
| The model acts on its own, or is tricked by text in a record | It can only write a proposal; a passkey applies it |
| Someone else at the desk | The passkey requires the person's own verification |
| CapHive support signed in as a user, investors, RMs | `AiSelfGpUser` refuses them |
| Another firm's or colleague's record | Pundit scope on every lookup; proposals scoped to their owner |
| A changed or replayed proposal | Digest, challenge, 5-minute life, row lock, single use |
| Access removed after proposing | Policy asked again on confirming, and again in the payments job |
| Guessing | The confirm path is rate limited with the Outbox's |

## 9. Architecture patterns

| Pattern | Here |
|---|---|
| Propose / confirm | Proposal row, then `DistributionActionConfirm` |
| Single source of rules | `DistributionActionPlan` read by the lookup, card, popup and confirm |
| Reuse of existing operations | `CapitalDistributionCreate`, `CapitalDistributionPaymentUpdate`, the page's jobs |
| Optimistic check | Fingerprint |
| Pessimistic lock | Proposal, then distribution; each payment in the job |
| Idempotency | Call reference replay; single-use proposal; only open payments touched |
| After-commit work | Jobs start once the change is saved |
| Generated tool schema | MCP ontology YAML |
| Feature flag | `enable_jarvis` |
| Authorization | Pundit policies only |
| Audit | Proposal keeps who, how, when, IP and result; model audits carry the user |
| Bounded reads | Counts, sums and narrow plucks; the work list reads at most 200 distributions |
| Failure reporting | A job that can't start, or a payment that fails, is told to the user |
| Test seam | Fake Gemini script, WebAuthn fake client |

## 10. Notifications

| Event | Who is told |
|---|---|
| Proposal made, refused or expired | Nobody but the person on screen |
| Approved | On screen; the same follow-ups as the page's Approve |
| Approval requested | The approvers: the existing email and bell alert |
| Payments marked completed | The person, by alert, with any that failed. No investor email |
| Emails sent, units redeemed, fees recomputed, notices made | The existing jobs' own alerts |

No mailer was added or changed.

## 11. Turning it on

1. Run the migration.
2. Every firm with `enable_jarvis` has it; there is nothing else to switch on.
3. Each person adds a passkey (Profile → Passkeys).

## FAQ

- **Does "Mark completed" pay anyone?** No. It records that the money has gone out.
- **Can I say "yes" instead of using my passkey?** No. Jarvis will say to confirm on the card.
- **The popup says the distribution changed. Why?** A figure or payment moved after the card was shown. Ask again.
- **Why did asking for something else cancel my card?** Only one proposal is open at a time.
