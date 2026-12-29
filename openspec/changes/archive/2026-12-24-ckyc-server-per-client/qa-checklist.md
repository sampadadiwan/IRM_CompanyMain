# A server per client for CKYC and KRA — Manual QA Checklist

> **Audience:** Testers running the feature by hand on staging. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. Row IDs match the worked examples in [design.md](design.md#worked-examples).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging India |
| Accounts | One CapHive super admin; one fund admin of client A |
| Second entity | Client B, a second test fund in India |
| Servers | Two staging servers. Ask a developer for each one's private IP: **IP-A** (client A) and **IP-B** (client B) |
| Which server was used | Ask a developer to read `/var/log/tinyproxy/tinyproxy.log` on each server after a test |
| Background work | The down check runs by itself every 5 minutes. Ask a developer to run it now if you don't want to wait |
| Stopping a server | Ask a developer to stop and later start tinyproxy on server B |

- A test key will be refused by CERSAI. For routing rows that is fine: what matters is **which server's log** the request shows up in.

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Save a CKYC connection | Client B has none | 1. Admin › CKYC connections › New 2. Fill it, Server IP = IP-B 3. Create | Saved. The page shows Server IP = IP-B | | |
| ☐ | H2 | Save the KRA connection | H1 done | 1. Admin › KRA connections › New 2. Client B, Server IP = IP-B 3. Create | Saved | | |
| ☐ | H3 | CKYC lookup uses B's server | B's CKYC connection usable | 1. Open a client B investor KYC 2. Fetch CKYC | Request appears in server B's log, not A's | | |
| ☐ | H4 | KRA lookup uses B's server | B's KRA connection Connected | 1. Fetch KRA for a client B investor | Request appears in server B's log, not A's | | |
| ☐ | H5 | CKYC Test connection uses B's server | H1 done | 1. Open B's CKYC connection 2. Test connection | Request appears in server B's log, not A's | | |
| ☐ | H6 | KRA Test connection uses B's server | H2 done | 1. Open B's KRA connection 2. Test connection | Request appears in server B's log, not A's | | |
| ☐ | H7 | Quiet when all is well | Both servers up | 1. Wait 15 minutes | No outage email | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Moving server needs a new test | B's CKYC connection Connected | 1. Edit 2. Change Server IP to a free private IP 3. Save | Status is **Not tested** | | |
| ☐ | E2 | Moving server moves both connections | B has CKYC and KRA on IP-B | 1. Edit B's CKYC 2. Change Server IP 3. Save 4. Open B's KRA connection | KRA shows the new IP and **Not tested**. Until retested, B's KRA lookups go through Digio | | |
| ☐ | E3 | An unrelated save changes nothing | B's connection Connected | 1. Edit 2. Save without changing anything | Still **Connected** | | |
| ☐ | E4 | Existing clients were filled in | Straight after the deploy | 1. Open Exponentia's CKYC and KRA connections | Both show the server IP staging used before. Status unchanged. Nobody typed it | | |
| ☐ | E5 | Old setting no longer decides | H1 done | 1. Ask a developer to confirm the old environment setting names server A 2. Repeat H3 | Still server B | | |
| ☐ | E6 | One blip sends nothing | Both servers up | 1. Stop tinyproxy on B for under 5 minutes 2. Start it | No email | | |
| ☐ | E7 | A long outage emails once | None | 1. Stop tinyproxy on B for 30 minutes | Exactly one outage email | | |
| ☐ | E8 | Recovery email | E7 done | 1. Start tinyproxy on B 2. Wait 10 minutes | One email: "CKYC and KRA are reachable again for" + client B's name | | |
| ☐ | E9 | A shared server is checked once | B has both connections on IP-B | 1. Ask a developer to run `bin/rails ckyc:proxy:check` | IP-B is listed once | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | CKYC without an IP | None | 1. New CKYC connection 2. Leave Server IP empty 3. Create | "Enter the client's server IP". Nothing saved | | |
| ☐ | X2 | KRA without an IP | None | 1. New KRA connection 2. Leave Server IP empty 3. Create | "Enter the client's server IP". Nothing saved | | |
| ☐ | X3 | A public IP, then nonsense | None | 1. Enter `13.207.139.133`, Create 2. Enter `acme-server`, Create | 1. "That looks like a public IP. Enter the server's private IP, like 10.0.1.111" 2. "Enter an IP address, like 10.0.1.111" | | |
| ☐ | X4 | Another client's server | Client A uses IP-A | 1. New connection for client B 2. Server IP = IP-A 3. Create | "This server belongs to another client". Client A is not named | | |
| ☐ | X5 | Doesn't match the client's other connection | B's CKYC on IP-B, no KRA yet | 1. New KRA connection for B 2. Enter a different private IP 3. Create | "This client's CKYC connection uses" + IP-B | | |
| ☐ | X6 | Not a super admin | Signed in as client A's fund admin | 1. Paste the URL of Admin › CKYC connections › New | Refused: "Not authorized." | | |
| ☐ | X7 | CKYC with no IP on file | Ask a developer to blank the IP on a test client | 1. Fetch CKYC for that client | "CKYC isn't set up for this fund yet." Nothing in either server's log | | |
| ☐ | X8 | KRA with no IP on file | Ask a developer to blank the KRA IP on a test client | 1. Fetch KRA for that client | Goes through Digio. Nothing in either server's log | | |
| ☐ | X9 | One client's outage stays theirs | tinyproxy stopped on B | 1. Fetch CKYC for client B 2. Fetch CKYC for client A | B: "The CKYC registry isn't responding right now…". A: works as normal | | |
| ☐ | X10 | Outage email names the client | tinyproxy stopped on B | 1. Wait 15 minutes | One email to support: "CKYC and KRA are unreachable for" + client B's name, with IP-B. Nothing about client A | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Admin › CKYC connections › New | Look at (1) | A **Server IP** field, marked required, with the tooltip "The private IP of this client's CKYC server, like 10.0.1.111" | | |
| ☐ | J1.2 | Same | Fill it and click Create (2) | The connection's page, showing the Server IP | | |
| ☐ | J1.3 | The connection's page | Click Test connection | **Connected**, or the usual failure message | | |

---

## Role Sweep

| ID | Screen / action | Super admin | Fund admin | Employee | Investor | Other-entity user |
|---|---|---|---|---|---|---|
| R1 | See a connection's Server IP | ✓ | ✗ | ✗ | ✗ | ✗ |
| R2 | Create a connection with a Server IP | ✓ | ✗ | ✗ | ✗ | ✗ |
| R3 | Change a Server IP | ✓ | ✗ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Outage and recovery emails | Go to the support address only, name the right client | | |
| ☐ | C2 | Dates on changed screens | N/A, no dates added | | |
| ☐ | C3 | Narrow / mobile width | The connection form still fits | | |
| ☐ | C4 | Tenant isolation | Client A's users can't see client B's connection or IP, even with a direct URL | | |
| ☐ | C5 | Regression on modified screens | Both connection lists, forms and pages still do what they did. Secrets are still never shown back | | |
| ☐ | C6 | Empty states | N/A, no new lists | | |
| ☐ | C7 | Looks like the rest of CapHive | The field looks like the other fields on the form | | |
| ☐ | C8 | Direct link without the role | Refused, as in X6 | | |
| ☐ | C9 | Support signed in as a client | The connection screens are refused | | |
| ☐ | C10 | Maker can't approve their own change | N/A, no money or payout details | | |
| ☐ | C11 | Names with HTML | A client named `<b>Test</b>` shows the tags as text in the outage email | | |
| ☐ | C12 | Security events | Changing a Server IP appears on Security Events for the client | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
