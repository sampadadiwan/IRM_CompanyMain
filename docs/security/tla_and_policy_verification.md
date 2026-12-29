# TLA+ for notifications, exhaustive checks for policies: a beginner's note

**Status:** proposal, 2026-12-29. No app code has changed. The funds and KYC fixes do not need TLA+:
see [the fix plan](../engineering/testing/funds_and_kyc_fix_plan.md). This note stays as background.

## 1. The short answer

| Question | Use | Why |
|---|---|---|
| Can things happen in a **bad order**? (approve, edit, withdraw, email) | **TLA+** | It tries every order |
| Can the **wrong person see** a record? | **Exhaustive policy check** on the real Ruby code | An access rule is a yes/no answer, so we can test every combination |
| Can access **change while something is in flight**? (access removed, email still queued) | **TLA+** | This is about order again |

```mermaid
flowchart LR
    Q{What could go wrong?} -->|"Wrong order or timing"| T["TLA+ model<br/>(checks the design)"]
    Q -->|"Wrong person sees data"| P["Exhaustive policy check<br/>(runs the real code)"]
    T --> C["Each real failure becomes<br/>a Cucumber scenario + a fix"]
    P --> C
```

## 2. Key concepts

| Word | Plain meaning | Capital call example |
|---|---|---|
| **TLA+** | A language for describing how a system can move, step by step | "A call can be approved, edited or notified" |
| **TLC** | The program that reads a TLA+ file and tries every path | Needs only Java and one jar file |
| **Variable** | One fact the model remembers | `approved`, `amount`, `sent` |
| **State** | The value of every variable at one moment | approved = yes, amount = 1, sent = no |
| **Action** | One step that changes the state | `Approve`, `Notify`, `Deliver` |
| **Invariant** | A rule that must be true in every state | "No email leaves while the call is unapproved" |
| **Counterexample** | The exact steps that break a rule | Approve → Notify → Withdraw → Deliver |
| **Policy** | The Pundit class that answers "may this user do this?" | `CapitalRemittancePolicy#show?` |
| **Scope** | The database query that picks which rows a list shows | `CapitalRemittance.for_investor(user)` |
| **Small world** | A tiny set of test data containing every combination that matters | 2 fund houses, 3 LPs, every grant on or off |

**A useful picture:** a Cucumber scenario walks one route through a maze. TLC walks every route and shows you the
shortest one that ends somewhere bad.

## 3. TLA+ in five minutes

### 3.1 Reading the symbols

| Symbol | Read it as |
|---|---|
| `==` | "is defined as" |
| `/\` | and |
| `\/` | or |
| `~` | not |
| `x'` | the value of x **after** this step |
| `UNCHANGED x` | x stays the same in this step |
| `{}` | an empty set |
| `\union` | add to a set |
| `\in` | is one of |
| `=>` | "if the left is true, the right must be true" |

### 3.2 One action, read aloud

```tla
Approve ==
    /\ ~approved
    /\ approved' = TRUE
    /\ UNCHANGED <<amount, contact, sent, queue, got, leaked>>
```

- **Line 1:** this is the step called Approve.
- **Line 2:** it can happen only when the call is not approved.
- **Line 3:** after it, the call is approved.
- **Line 4:** nothing else changes.

## 4. Worked example: a capital call notice

One call and one LP, Meera. The first amount is version 1; editing the figure makes it version 2.

### 4.1 What the model remembers

| Variable | Meaning | In the app |
|---|---|---|
| `approved` | The call is approved | `capital_calls.approved` |
| `amount` | The current version of the amount | the remittance's call amount |
| `contact` | Meera has someone subscribed to call notices | `Investor#notification_users` |
| `sent` | The app says the notice was sent | `capital_remittances.notification_sent` |
| `queue` | Emails waiting to leave | delivery jobs, delayed by up to 5 minutes by default |
| `got` | The amount version last emailed to Meera (0 = none) | not stored in the app |
| `leaked` | An email left while the call was unapproved | not stored; exists only for the check |

```mermaid
stateDiagram-v2
    [*] --> Unapproved
    Unapproved --> Approved: Approve
    Approved --> Unapproved: Withdraw, or a figure is edited
    Approved --> Approved: Notify (puts an email in the queue)
    note right of Unapproved
        A queued email can still leave here.
        That is the first problem the check finds.
    end note
```

### 4.2 The model of today's behaviour

```tla
---- MODULE CallNotice ----
EXTENDS Naturals
CONSTANT MaxAmount
VARIABLES approved, amount, contact, sent, queue, got, leaked

Init ==
    /\ approved = FALSE
    /\ amount = 1
    /\ contact \in BOOLEAN      \* try both: with and without a contact
    /\ sent = FALSE
    /\ queue = {}
    /\ got = 0
    /\ leaked = FALSE

Approve ==
    /\ ~approved
    /\ approved' = TRUE
    /\ UNCHANGED <<amount, contact, sent, queue, got, leaked>>

Withdraw ==
    /\ approved
    /\ approved' = FALSE
    /\ UNCHANGED <<amount, contact, sent, queue, got, leaked>>

\* With maker-checker on, editing a figure withdraws the approval
EditFigure ==
    /\ amount < MaxAmount
    /\ amount' = amount + 1
    /\ approved' = FALSE
    /\ UNCHANGED <<contact, sent, queue, got, leaked>>

AddContact ==
    /\ ~contact
    /\ contact' = TRUE
    /\ UNCHANGED <<approved, amount, sent, queue, got, leaked>>

\* sent becomes TRUE even when there was nobody to email
Notify ==
    /\ approved
    /\ ~sent
    /\ sent' = TRUE
    /\ queue' = IF contact THEN queue \union {amount} ELSE queue
    /\ UNCHANGED <<approved, amount, contact, got, leaked>>

\* The email is built when it leaves, so it carries the amount at that moment
Deliver ==
    \E v \in queue:
        /\ queue' = queue \ {v}
        /\ got' = amount
        /\ leaked' = (leaked \/ ~approved)
        /\ UNCHANGED <<approved, amount, contact, sent>>

Next == Approve \/ Withdraw \/ EditFigure \/ AddContact \/ Notify \/ Deliver

\* ---- The rules ----
NoEmailWhileUnapproved == ~leaked
SentMeansSomeone       == sent => (queue /= {} \/ got > 0)
SentMeansCurrent       == (approved /\ sent) => (amount \in queue \/ got = amount)
====
```

The settings file, `CallNotice.cfg`:

```
INIT Init
NEXT Next
CONSTANT MaxAmount = 2
INVARIANTS NoEmailWhileUnapproved SentMeansSomeone SentMeansCurrent
CHECK_DEADLOCK FALSE
```

### 4.3 What the check finds

> **How this was checked:** I ran the same model as a small Python script that tries every path. The TLA+ text above
> has not been run through TLC yet, because the jar is not downloaded.

Today's behaviour has only 34 possible states, and all three rules break:

| Rule | Shortest steps that break it | What Meera sees |
|---|---|---|
| `NoEmailWhileUnapproved` | Approve → Notify → Withdraw → Deliver | A notice for a call that is no longer approved |
| `SentMeansSomeone` | Approve → Notify, with no contact | Nothing, though the app says "sent". A contact added later is skipped by the next bulk notify |
| `SentMeansCurrent` | Approve → Notify → EditFigure → Approve | No corrected notice from the next bulk notify, because the app says "sent" |

These are failures of the **model**. Each must be reproduced in the app before it is called a bug. For the third,
staff can already work around it by resetting the sent flag with a bulk action.

### 4.4 Why this beats fixing by eye

The obvious fix is "check the approval again just before the email leaves". Checked the same way:

| Version | No email while unapproved | Sent means someone | Sent means current |
|---|---|---|---|
| **Today** | Broken | Broken | Broken |
| **Obvious fix:** re-check approval, drop the email if withdrawn | Holds | **Broken** | **Broken** |
| **Full fix** (below) | Holds | Holds | Holds |

The obvious fix creates a new problem: Approve → Notify → Withdraw → **Drop**. The email is dropped but the app still
says "sent", so after re-approval Meera never gets a notice.

The full fix has four parts:

1. Mark "sent" only when at least one person was queued.
2. Each queued email remembers the amount it was queued for. It leaves only if the call is approved and the amount is
   unchanged.
3. Dropping an email for the current amount clears "sent".
4. Editing a figure clears "sent".

This is a finding to discuss, not an approved design. For example, part 4 means a corrected notice goes out after
every figure change.

### 4.5 What to add next

| Add | Question it answers |
|---|---|
| Two workers | Can two runs send Meera the same notice twice? |
| Crash and retry | If a job dies halfway, is a notice lost or repeated? |
| Access removed while an email waits | Does someone who lost access still get the document? |
| "Eventually" rules | Does every LP **eventually** get the current amount? These need a "steps don't stall forever" assumption, called *fairness* |

## 5. Testing policies so data does not leak

### 5.1 Why not TLA+ here?

- **Policies have no order of events.** Given a user and a record, the answer is yes or no.
- **A TLA+ model would be a copy of the rules.** The copy could be right while the Ruby is wrong.
- **The real code can be run on every combination.** That is stronger evidence than checking a copy.

### 5.2 Where data can get out

A correct policy does not help if one route out of the app skips it. Every route needs the same test.

```mermaid
flowchart LR
    D[(Fund data)] --> L["Lists"]
    D --> S["Record pages"]
    D --> X["Search and exports"]
    D --> F["Documents and downloads"]
    D --> E["Emails and attachments"]
    D --> J["Jarvis / MCP tools"]
    D --> A["JSON and mobile API"]
    D --> R["irm-rs (Rust lists)"]
    L & S & X & F & E & J & A & R --> K{"Same answer as<br/>the answer table?"}
```

### 5.3 The method, in seven steps

| Step | What we do | What it catches |
|---|---|---|
| **1. Write the answer table** | Write in plain words who should see what, **without** looking at the code. You approve it | Rules that were wrong from the start |
| **2. Build the small world** | Create every combination of role, firm, grant, contact approval and advisor state | Combinations nobody thought to test |
| **3. Compare list and page** | For each user and record: is it listed, does it open, and does the table agree? | Rules written twice that have drifted apart |
| **4. Plant a marker** | Put a unique secret text in every record, use each route in 5.2, and search the output for other firms' markers | A route that skips the policy, or a total or name that leaks |
| **5. Break it on purpose** | Remove one condition from a policy and confirm the check fails. Repeat for each condition | A check that passes because it tests nothing |
| **6. Guard new code** | Fail the build when a policy or route is not in the check's list | A new screen nobody added |
| **7. Check the timing cases** | Use TLA+ for access that changes midway | Access removed while an email or link is live |

### 5.4 The small world

| Dimension | Values |
|---|---|
| **Firm** | Fund house 1, fund house 2, LP firm F, LP firm G |
| **Role** | Company admin, employee, investor, advisor, relationship manager, CapHive support, "Login as" session |
| **Grant on the fund** | None, to this LP, to another LP, to the category, to the person, onboard only |
| **Contact on the LP** | None, waiting for approval, approved, removed |
| **Advisor state** | At home, switched into client 1, switched into client 2 |
| **Record** | Own LP's, another LP's in the same fund, another fund house's, one with no LP |

Combinations that cannot exist are skipped, and each skip is written down with its reason. A wrongly skipped
combination is where a leak would hide.

### 5.5 The rules to check

| Rule | Meaning |
|---|---|
| **No cross-firm access** | Another fund house's record is never visible without a grant or a support mapping |
| **No cross-LP access** | An LP never sees another LP's record in the same fund |
| **List = page** | A record is listed exactly when its page opens. Intended exceptions are written down |
| **Emailed ⇒ can open** | Anyone emailed about a record can open it |
| **Removed means removed** | Taking away a grant or approval never leaves access behind |
| **More access only from more grants** | Removing a grant never makes something new visible |
| **Rails = irm-rs** | Both give the same rows |

### 5.6 Worked example: comparing list and page

The same access rule is written twice, and the two versions ask different questions:

| Check | What the code asks |
|---|---|
| **List** (`ForInvestor.for_investor`) | Is the fund granted to **this record's** LP? |
| **Page** (`permissioned_investor_non_advisor?`) | Is the fund granted to **any** LP this user is a contact on, and is the record their firm's? |

Suppose Meera works at LP firm F and is also an approved contact on another LP, G. The fund is granted to G, not F.
F's remittance would **not be listed**, but its page **would open**. I tried all 32 combinations of contact, grant and
record for F and G: the two rules disagree in 3, always this way round.

**Can it happen today? Not through normal use, as far as I can see:**

| Safeguard | What it stops |
|---|---|
| `InvestorAccess` refuses a contact whose firm is not the LP's firm | An ordinary user being a contact on both F and G |
| Advisors at home are limited to their own firm's contact rows | The same case for advisors, who are exempt from the check above |
| A fund house cannot have the same firm as two LPs | The same case inside one firm |

- **So this is not a known leak.** The page rule is safe only because of checks in other files.
- **What could undo that:** old rows saved before those checks, a user later moved to another firm, or someone
  relaxing a check without knowing the page rule depends on it.
- **What the exhaustive check adds:** it finds the 3 combinations, and we record why each cannot exist. A read-only
  query can then confirm that no such rows are in the real data.

### 5.7 Can we then say "no data leaks"?

No test can promise that. What we could say is:

> For every combination in the small world, through every listed route, nobody saw a record the answer table does not
> allow. Breaking any one policy condition makes the check fail.

Still outside it: a combination missing from the small world, a route missing from the list, an error in the answer
table, and leaks that don't involve policies, such as a stolen password.

## 6. Suggested plan

| Phase | Work | Result | App code changed? |
|---|---|---|---|
| **1** | Run the notice model in TLC; add two workers and retry | Confirmed list of notice problems | No |
| **2** | Answer table for Fund, CapitalCall and CapitalRemittance | One page for you to approve | No |
| **3** | Small world, list = page, break-it-on-purpose | Every mismatch, with the exact setup | Tests only |
| **4** | Markers through documents, emails, Jarvis, API and irm-rs | Every route covered for those three models | Tests only |
| **5** | Fix confirmed problems, each with a Cucumber scenario | Fixes | Yes, each approved first |
| **6** | Extend to KYC, documents, deals and secondaries | Wider coverage | Tests only |

## 7. FAQ

**Do I need to learn TLA+ to use this?**
No. You need to agree with the rules in plain words and read the failing steps. Section 3 is enough to follow a model.

**Does TLA+ read our Ruby code?**
No. It checks a description we write. If the code changes and the model does not, the model is out of date, so each
rule also needs a Cucumber scenario on the real app.

**Why does such a tiny model help?**
Ordering mistakes usually need only one or two records and a few steps. All three failures in 4.3 need one LP and at
most four steps.

**What does a pass prove?**
That the rules hold for the sizes we chose, such as one LP and two amounts. It is not a proof for every size.

**When should we write a model?**
When a feature has approvals, retries, queues or money, and more than one person or job can act at once. A simple
form does not need one.

**What about Lean?**
Not now. Lean proves mathematical statements about code written in Lean, so it would also check a copy of our Ruby.
Capital call allocation ("the parts always add up to the total") is a better later candidate.

## 8. Code this note refers to

| Topic | File |
|---|---|
| Bulk notify | `app/packs/funds/capital_calls/jobs/capital_call_job.rb` |
| Marking a notice as sent | `app/packs/funds/capital_remittances/models/capital_remittance.rb` |
| Email delay | `config/initializers/noticed.rb` |
| Withdrawing an approval | `app/packs/funds/maker_checker/services/approval_withdraw.rb` |
| Page rule | `app/packs/core/base/policies/application_policy.rb` |
| List rule | `ForInvestor` (`for_investor.rb`) |
| Existing security checklist | [`feature_security_checklist.md`](feature_security_checklist.md) |
