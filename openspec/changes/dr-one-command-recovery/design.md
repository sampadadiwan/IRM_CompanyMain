# One command for disaster recovery — Design

> Read [proposal.md](proposal.md) first. Running example: production IN, Mumbai (`ap-south-1`) lost, rebuilt in
> Hyderabad (`ap-south-2`).

## Key concepts

| Concept | In one line | Example |
|---|---|---|
| Mode | What the run is for | `rehearse`, `recover` |
| DR-region source | The copy already sitting in Hyderabad | `docs.caphive.com.production-backup-xtra-ap-south2` |
| Pulumi state | Pulumi's record of what it built | one file per stack, in S3 |
| Live release | The commit users were on | a SHA |
| Isolated | A rehearsal cannot reach users or change live data | email held back |

## The whole picture

```mermaid
flowchart LR
    subgraph M["Mumbai (may be gone)"]
        B1["Backups"]
        D1["Documents"]
    end
    subgraph H["Hyderabad"]
        B2["Backup copy"]
        D2["Document copy"]
        P["Pulumi state for DR stacks"]
        R["Live release SHA"]
        S["Rebuilt stack"]
    end
    B1 -. copied continuously .-> B2
    D1 -. copied continuously .-> D2
    P --> S
    R --> S
    B2 --> S
    D2 --> S
    S --> V{"Verified?"}
    V -->|rehearse| X["Report, destroy"]
    V -->|recover| G["Report, typed DNS switch"]
```

**The rule:** after the command starts, nothing is read from Mumbai, in either mode.

## Decisions

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| D1 | Drill and recovery have drifted apart | One entry point; mode is a required word | A drill proves only the path it runs | Making `aws:dr_drill` recover with a flag: one missed flag destroys a live site |
| D2 | Restores read Mumbai's backups | Always restore from the Hyderabad copy | Tested in every rehearsal | A fallback when Mumbai fails: untested until the day it matters |
| D3 | The app reads documents from Mumbai | Point the rebuilt app at the Hyderabad copy | Otherwise documents fail to open | Leaving it: works only while Mumbai's S3 is up |
| D4 | DR stacks' Pulumi state is in Mumbai | Keep `*-ap-south-2` state in Hyderabad for good | No login change or stale copy in an outage | Switching to the replica state: splits the record |
| D5 | The laptop's checkout is deployed | Each deploy records its SHA in Hyderabad; the run uses it | Never ships unreleased code | Asking the old servers: they are gone |
| D6 | A rehearsal could change real files or e-signs | Block S3 writes to live and copy buckets, and Digio and Zoho calls | Same choke point as email today | A copy of every document: slow and costly |
| D7 | New backups after recovery | Write to a new Hyderabad bucket | The old one may be unreachable, and copies stay clean | Writing into the copy: mixes two histories |

## What each mode does

| | Rehearse | Recover |
|---|---|---|
| Sources | DR region | DR region |
| Live-stack check | Refuses, no override | Refuses, override by name |
| Backups | Off | On, new bucket (D7) |
| Users and providers | Blocked | On |
| Document writes | Blocked | On |
| Teardown | Yes, also after a failure unless `KEEP=true` | Never |
| Drill log | Row added | Marked as a real recovery |

## Worked examples

| # | Given | When | Then |
|---|---|---|---|
| H1 | Mumbai healthy | Rehearse production IN | Rebuilt from Hyderabad only, reported, destroyed |
| H2 | Mumbai gone | Recover, stack name typed | Serving on the live release, backups on, DNS unchanged |
| E1 | Newest backup copied 12 min ago | Either | Report shows that as the recovery point |
| E2 | Rehearsal fails at the restore | — | Transcript kept, stack destroyed |
| E3 | Recovery fails halfway | Same command again | Continues; nothing destroyed |
| X1 | No mode given | `aws:dr[production.in]` | Refused, names both modes |
| X2 | Wrong stack name typed | Recover | Nothing changed |
| X3 | Any step reads Mumbai | Rehearse | Run fails and names the step |
| X4 | No live release recorded | Either | Refused; the SHA can be given by hand |

## Proving X3

- A rehearsal's servers and commands get AWS rules that deny S3 and SSM in `ap-south-1`.
- A forgotten dependency then fails the rehearsal instead of the real recovery.

## Notifications

- Rehearse: none to users. Tagged error mail to ops only, as today.
- Recover: normal alerts are on. No customer notice is sent automatically; the wording and owner are still an open gap (G13).

## Security

| Item | How it is met |
|---|---|
| Destructive action | Live-stack check, typed stack name, no teardown code in recover |
| Client data in a rehearsal | Isolated, and destroyed even after a failure |
| Backup tampering | Copies stay locked for 30 days; restores only read them |
| Least privilege | The rehearsal's rules deny the primary region |

## Rollout

1. D5, record the live release. Harmless on its own.
2. D4, move the DR stacks' state, staging first. Needs AWS changes, so a separate go-ahead.
3. D2, D3, D6, D7 behind the new command. The old commands are unchanged until step 5.
4. Rehearse staging, then production.
5. Point the old names at the new command; rewrite the guide's emergency section and the `dr-drill` skill.

**Rollback:** until step 5, use the old commands.

## Decisions needed from you

1. **D4:** may the DR stacks' Pulumi state move to Hyderabad permanently? Recommended.
2. **Failed rehearsals:** destroy automatically (recommended; the transcript stays) or keep for diagnosis as today?
