# ckyc-2-0-digio

CKYC 2.0 through Digio's service, which CapHive hosts with one copy per fund. Covers lookup (search, consent,
download, pre-fill) and registration (register, update, track status, possible duplicates). India only.

Branch `ckyc-2-0-digio` in IRM and IRM-Infra.

**Parked 2026-12-24:** archived unfinished and not synced to the main specs; CKYC 1.0 is the live path. Expected to reopen in about 1–2 months (Feb 2027): move this folder back to `openspec/changes/archive/2026-12-24-ckyc-2-0-digio/` or start a new change from it. The 6 open tasks in [tasks.md](tasks.md) wait on Digio UAT access and re-issued credentials, the IRM-Infra `ckyc_host` stack and a real-device photo test.

**Status:** built and tested against a fake of Digio's service (190 Cucumber scenarios). Not yet tried against
Digio's real service: see [Open items](#open-items-before-go-live).

## Read in this order

**Short on time:** read the architecture doc, the design and the business rules (3, 4 and 6), then
`features/kyc/ckyc_*.feature`.

### 1. The picture

| # | Doc | What's in it |
|---|---|---|
| 1 | [proposal.md](proposal.md) | Why we're changing (CKYC 1.0 stopped working), what's in scope, the main decisions |
| 2 | [How it works](../../../docs/modules/investors/ckyc_2_0_how_it_works.md) | Business view: who does what, the lookup and registration flows, assumptions made while building |
| 3 | [Architecture](../../../docs/modules/investors/ckyc_2_0_architecture.md) | Deployment diagram, who calls whom and with what login, where secrets are kept, sequence diagrams for lookup, consent form and registration |

### 2. Design and rules (read before changing code)

| # | Doc | What's in it |
|---|---|---|
| 4 | [design.md](design.md) | Components ①–⑨, decisions D1–D12, class diagram, data model, security, assumptions A1–A57 |
| 5 | [lld.md](lld.md) | File map and lower-level detail |
| 6 | [business-rules.md](business-rules.md) | Every rule as an H (normal), E (edge case) or X (error) ID, each mapped to its Cucumber feature |
| 7 | Specs: [connection](specs/kyc/ckyc-connection/spec.md) · [lookup](specs/kyc/ckyc-lookup/spec.md) · [registration](specs/kyc/ckyc-registration/spec.md) | Requirements and scenarios |

### 3. Status and testing

| # | Doc | What's in it |
|---|---|---|
| 8 | [tasks.md](tasks.md) | What's done by phase. Open: 1.1, 8.1, 8.8–8.11 (the list below) |
| 9 | [qa-checklist.md](qa-checklist.md) | QA checklist |
| 10 | [Staging test plan](../../../docs/operations/ckyc_staging_test_plan.md) | Staging setup and end-to-end test scripts with the messages to expect |

### 4. Infra and deployment

| # | Doc | What's in it |
|---|---|---|
| 11 | IRM-Infra `ckyc/README.md` (other repo, branch `ckyc-2-0-digio`) | The CKYC host's Pulumi setup, SSM parameters, `provision_fund.sh` |
| 12a | [Setup checklist](../../../docs/operations/ckyc_setup_checklist.md) | Tick-list for setting up staging and production, and each fund's UAT and Live rounds |
| 12 | [Host runbook](../../../docs/operations/ckyc_host_runbook.md) | Setting up the host, adding a fund, daily checks, troubleshooting, upgrades |
| 13 | [Post-deploy steps](../../../post_deploy_steps/ckyc-2-0-digio.md) | Steps after deploying to staging and to production |

### 5. For reference (written for users)

| # | Doc | What's in it |
|---|---|---|
| 14 | [User guide](../../../docs/user_guides/ckyc_user_guide.md) | What fund users see and click |
| 15 | [Release notes V9.3.17](../../../docs/release_notes/V9.3.17.md) | Release notes |

## Open items before go-live

Everything else is built. These are the things still to do or confirm, most urgent first.

**Blocking: needs someone outside the team**

| # | Item | Who | Where |
|---|---|---|---|
| 1 | Digio must re-issue the UAT credentials: the first set was shared insecurely and must not be used | Digio | tasks 8.11 |
| 2 | Run the trial against Digio's UAT on staging, using the [staging test plan](../../../docs/operations/ckyc_staging_test_plan.md) | CapHive + one test fund | tasks 1.1 |
| 3 | `pulumi preview` for the CKYC host has never been run (needs the stack's AWS credentials) | CapHive ops | tasks 8.1 |
| 4 | For each fund: register with CERSAI, upload the certificates, get the server address approved. Takes days | Each fund | [how it works § 5](../../../docs/modules/investors/ckyc_2_0_how_it_works.md#5-setting-up-a-fund-once) |

**To confirm in the UAT trial** (built on an assumption; tasks 8.9, test plan Part 5)

- SUCCESS carries the CKYC number (A52). If it doesn't, registrations stay "Submitted" and keep polling.
- How Digio words "no changes" on an update (A46), "no record" on a search (E51), and a registry-found duplicate (A44).
- Sizes after Digio's compression (A37); whether the service really attaches the undertaking (A36).
- Which login the possible-duplicates calls need (A18); how long a search key stays valid (A39).
- The live photo on a real phone and laptop (tasks 8.8).
- Digio's compose service names, port 1423, the database address and host size (IRM-Infra `ckyc/README.md`).

**Known gaps (accepted for now, worth a later task)**

| Gap | Effect | Fix |
|---|---|---|
| The app doesn't read Digio's SQS queue | Changes made to a record at the registry by another institution aren't seen | Add a queue reader (design D5) |
| Repeated poll failures only log a warning | Ops aren't told when a fund's service is down for hours | Alert (tasks 8.10) |
| A submission that never ends (E54, X31) is polled every 2 hours with no cap | Harmless but endless | Cap or alert (tasks 8.10) |
| The CKYC host exists only in ap-south-1, and CERSAI approves only its address | A disaster-recovery failover to ap-south-2 breaks CKYC until a host is built there and approved | Plan with DR |
| The paid-call limit is per IP (30 a minute), not per user (A49) | Users behind one office IP share the limit | Accept, or move the limit into the app |
| Not built: "Registry out of date" badge, live status updates, CERSAI wallet message | See proposal's status box | Later |
| 7 questions open with Digio, about 18 decisions awaiting business sign-off, per-call costs unconfirmed | | [how it works](../../../docs/modules/investors/ckyc_2_0_how_it_works.md), end |

**Not covered by automated tests** (checked by hand in the [QA checklist](qa-checklist.md) M1–M10)

- The OTP half of E53 (a 1.0 OTP row) and the pincode → state fill in the browser (JavaScript).
- H6 checks only the name and addresses on the review page; the spec's "Download a public certificate"
  scenario has no Cucumber test.

## Code and tests

- App code: `app/packs/core/investor_kycs/`:
  - `services/ckyc/`
  - `models/ckyc_*.rb`
  - `jobs/ckyc_*.rb`
  - `controllers/`
  - `views/`
- Admin: `app/packs/core/dashboards/ckyc_connection_dashboard.rb` and `app/packs/core/base/views/admin/ckyc_connections/`
- Tests:
  - `features/kyc/ckyc_*.feature` and `features/security/ckyc_access.feature`
  - Steps in `features/step_definitions/ckyc_*_steps.rb`
  - Digio's service is faked by `features/support/ckyc_fake.rb`
