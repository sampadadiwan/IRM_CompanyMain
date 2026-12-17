# Support Assistant: next areas

What each area adds, done and planned, in one page: [support_assistant_improvements.md](../support_assistant_improvements.md).

The four largest areas the Support Assistant cannot yet explain, each planned on its own. Smaller pieces (journey
steps, notes, tasks, events) are left out on purpose.

| # | Area | Plan | The questions it should answer |
|---|---|---|---|
| 1 | Distributions | [distributions.md](distributions.md) | Each investor's amount and how it was worked out, the waterfall, why someone is not paid, units redeemed, notices |
| 2 | Evergreen funds | [evergreen.md](evergreen.md) | NAV, dealing days, why an order was not dealt or allotted, at what price |
| 3 | Portfolio | [portfolio.md](portfolio.md) | Why a holding is valued at X, investments, valuations, KPIs, cap tables |
| 4 | Fund performance | [fund_performance.md](fund_performance.md) | Why IRR / TVPI / DPI / NAV per unit is what it is, and what moved it |

## How they are built

```mermaid
flowchart LR
  P["Plan (Opus)<br/>one file per area"] --> R["User approves<br/>the plan"]
  R --> E["Execute (Sonnet)<br/>task by task from the plan"]
  E --> T["Tests (Sonnet)<br/>H/E/X scenarios, scripted model"]
  T --> V["Review (Opus)"]
```

- **Plan with Opus, execute with Sonnet.** Each plan ends with execution tasks small and self-contained enough for a
  Sonnet agent to do one at a time.
- **One area at a time, in this checkout.** No worktrees; two agents editing the same tree or running `pcuc` together
  collide.
- **The recipe** is [support_assistant_new_area_playbook.md](../support_assistant_new_area_playbook.md); the finished
  examples are allocation runs (§18) and capital calls (§20) of [support_assistant.md](../support_assistant.md).
- **Read-only.** Every lookup explains; none acts.
