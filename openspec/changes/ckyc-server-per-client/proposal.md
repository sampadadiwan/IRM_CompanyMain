# A server per client for CKYC and KRA — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Production Elastic IP limit](prod-eip-limit.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- CERSAI (CKYC) and CVL (KRA) answer only requests that come from an IP address the client has whitelisted.
- We want each client to have their own server, and so their own IP address.
- Today CapHive knows of **one** server per environment. Every client's requests leave from Exponentia's.
- So a second client could get a server, whitelist its IP, and their CKYC would still not work.

## What Changes

- A CKYC connection and a KRA connection each get a **Server IP** field.
- The field is **required**. A connection can't be saved without it.
- A client's CKYC and KRA requests leave through that client's server, and no other.
- There is **no fallback**. No server IP, no request. A forgotten step never sends one client's requests from another's IP.
- Existing connections are filled in automatically with the server they use today. Exponentia keeps working.
- The 5-minute "is it down?" check runs for every server and names the client in its alert.

### Key concepts

```mermaid
flowchart LR
    C["Client<br/>Acme Capital"] -- "has one" --> S["Server"]
    S -- "has a" --> P["Private IP<br/>10.0.1.150"]
    S -- "has an" --> E["Elastic IP<br/>13.x.x.x"]
    P -- "typed into" --> F["CKYC and KRA<br/>connections"]
    E -- "whitelisted at" --> R["CERSAI and CVL"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Client's server | A small AWS machine that only passes requests on | Acme's server |
| Private IP | How CapHive finds the server. **Goes in the form** | `10.0.1.150` |
| Elastic IP | How CERSAI and CVL see the server. **Client whitelists it** | `13.207.139.133` |
| Connection | A client's saved CKYC or KRA setup in Admin | Acme · LIVE |

- **One server per client:** a client's CKYC and KRA share it, so both connections hold the same private IP.
- **Two IPs, one server:** mixing them up is the likely mistake, so the form refuses a public IP.
- **What it does NOT cover:** creating the server or whitelisting the IP. Those stay as they are.

### Flow Diagram

Before: the client is not looked at when choosing the server.

```mermaid
flowchart LR
    A["Exponentia lookup"] --> S["The one server<br/>Exponentia's"]
    B["Acme lookup"] --> S
    S --> R["CERSAI / CVL"]
    B -.-> X["Refused: Acme never<br/>whitelisted this IP"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class X bad
```

After: the client's connection says which server.

```mermaid
flowchart LR
    A["Exponentia lookup"] --> SA["Exponentia's server"]
    B["Acme lookup"] --> SB["Acme's server"]
    SA --> R["CERSAI / CVL"]
    SB --> R
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class SB new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ravi | CapHive ops, AWS access | Creates Acme's server |
| Meera | CapHive super admin | Adds Acme's connections and tests them |
| Arun | Acme's compliance officer | Whitelists the Elastic IP at CERSAI and CVL |
| Priya | Acme's fund staff | Runs CKYC lookups |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["Elastic IP limit<br/>has room"]
    end
    subgraph PA["Part A — once per client"]
        A1["A1 Ravi creates<br/>Acme's server"] --> A2["A2 Arun whitelists<br/>its Elastic IP"]
        A2 --> A3["A3 Meera adds the connection<br/>with the private IP"]
        A3 --> A4{"A4 Saved?"}
        A4 -- "no: fix the IP" --> A3
        A4 -- "yes" --> A5{"A5 Test connection<br/>passes?"}
        A5 -- "no: check<br/>whitelisting" --> A2
    end
    subgraph PB["Part B — every time"]
        B1["B1 Priya fetches CKYC"] --> B2["B2 Request leaves from<br/>Acme's server"]
    end
    subgraph PC["Part C — if the server is replaced"]
        C1["C1 Meera changes<br/>the Server IP"] --> C2["C2 Meera tests again"]
    end
    Z1 --> A1
    A5 -- "yes" --> B1
    B2 -.-> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Room for one more Elastic IP | Each server needs one | [prod-eip-limit.md](prod-eip-limit.md) |
| Acme's signing key and certificate | CKYC requests are signed | Acme |
| Acme's CVL login | KRA requests need it | Acme |

### Part A — once per client

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Ravi | Terminal | Creates the server | AWS makes it | Private IP `10.0.1.150`, Elastic IP `13.233.10.20` |
| A2 | Arun | CERSAI portal, CVL site | Whitelists `13.233.10.20` | Nothing in CapHive | Approval on their side |
| A3 | Meera | Admin › CKYC connections › New | Fills the form, Server IP `10.0.1.150` | Checks the IP | Refusal message, or the saved connection |
| A4 | Meera | Admin › KRA connections › New | Same Server IP | Checks it matches Acme's CKYC one | Saved connection |
| A5 | Meera | Each connection › Test connection | Clicks it | Calls through Acme's server | **Connected**, or the reason it failed |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | An investor's KYC | Fetches CKYC or KRA | Sends the request through `10.0.1.150` | The result, as today |

### Part C — if the server is replaced

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Admin › CKYC connections › Edit | Changes Server IP to `10.0.1.162` | Changes Acme's KRA connection too | Both show **Not tested** |
| C2 | Meera | Each connection › Test connection | Clicks it | Calls through the new server | **Connected** |

### What you see

```
+-----------------------------------------------+
| New CKYC connection                           |
|                                               |
|  Entity        [ Acme Capital              v] |
|  Environment   [ Live                      v] |
|  Signing key   [ ...                        ] |
|  Certificate   [ ...                        ] |
|                                               |
|  Server IP *   [ 10.0.1.150                 ] |
|  The private IP of this client's CKYC server  |
|                                               |
|                        [ Create ]             |
+-----------------------------------------------+
```

### What goes wrong

- Meera types Acme's **Elastic** IP, `13.233.10.20`, into Server IP and clicks Create.
- Nothing is saved. She sees: *That looks like a public IP. Enter the server's private IP, like 10.0.1.111*
- She types `10.0.1.150` and clicks Create again. It saves.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create the client's server | Ops | Once per client |
| 2 | Whitelist its Elastic IP | Client | Once per client |
| 3 | Add connections with the private IP | Super admin | Once per client |
| 4 | Test connection | Super admin | Once, and after any IP change |

---

## User Stories

### US-1: Give a client their own server

**As a** CapHive super admin,
**I want** to say which server a client's connection uses,
**So that** their requests leave from the IP they whitelisted.

**Acceptance criteria:**
- The CKYC and KRA connection forms have a required **Server IP** field.
- After saving, the connection's page shows the Server IP.
- That client's lookups and Test connection go through that server.

### US-2: Be stopped before a mistake costs anything

**As a** CapHive super admin,
**I want** the form to refuse a wrong IP,
**So that** I don't discover it when a client's lookup fails.

**Acceptance criteria:**
- Blank, a public IP, another client's IP and a mismatch with the client's other connection are all refused, each with its own message.

### US-3: Know whose server is down

**As** CapHive operations,
**I want** the outage email to name the client,
**So that** I know which server to look at and who is affected.

**Acceptance criteria:**
- One email after two failed checks in a row, naming the client and the Server IP.
- One more email when it is back.

---

## UI Behavior

### Admin › CKYC connections and Admin › KRA connections

```
+-----------------------------------------------+
| Acme Capital - LIVE            [Test] [Edit]  |
|                                               |
|  Status      Connected                        |
|  Server IP   10.0.1.150                       |
+-----------------------------------------------+
```

**Behavior notes:**
- Server IP is shown on the connection's page and in its form.
- A refusal appears at the top of the form, like the form's other errors.
- Changing the Server IP sets the status back to **Not tested**.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Creating the client's server | Existing `ckyc:host:create` task |
| Whitelisting the Elastic IP | Client, on CERSAI's and CVL's sites |
| Raising the AWS Elastic IP limit | [prod-eip-limit.md](prod-eip-limit.md) |
| Clients whose KRA goes through Digio | Unchanged |
| CKYC 2.0 | Unchanged, it is not live |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Server IP | Required: "Enter the client's server IP" | None |
| Server IP | Must be an IP address: "Enter an IP address, like 10.0.1.111" | None |
| Server IP | Must be private: "That looks like a public IP. Enter the server's private IP, like 10.0.1.111" | None |
| Server IP | Not another client's: "This server belongs to another client" | None |
| Server IP, new connection | Same as the client's other one: "This client's KRA connection uses 10.0.1.150" (or "CKYC connection") | None |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| CKYC lookup, connection has no Server IP | "CKYC isn't set up for this fund yet." |
| KRA lookup, connection has no Server IP | KRA goes through Digio, as for a client with no KRA connection |
| Server IP changed on one connection | The client's other connection changes too; both **Not tested** |
| One client's server is down | That client's lookups say the registry isn't responding; other clients are unaffected |
| Server down for two checks | Ops email: "CKYC and KRA are unreachable for Acme Capital" |
| Server back | Ops email: "CKYC and KRA are reachable again for Acme Capital" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | One shared server or one per client? | One per client |
| 2 | No Server IP: block, or use a default? | Block |
| 3 | Where is the IP entered? | On the connection form, required |
| 4 | Existing connections? | Filled in on deploy with the server they use today |
| 5 | Replacing a server when a client has both connections? | Changing the IP on one changes both |

- On 5: without this, neither connection could be edited, because each would refuse to differ from the other.

---

## Capabilities

### New Capabilities

- `kyc/registry-server`: which server a client's CKYC and KRA requests leave from, how that server is recorded, and how its outages are reported.

### Modified Capabilities

- None.

---

## Impact

- Admin › CKYC connections and Admin › KRA connections: one new field.
- CKYC lookups, direct KRA lookups and both Test connection buttons: the server is chosen per client.
- The CKYC outage email: one per server, naming the client.
- One new column on each of the two connection tables.
- AWS cost: about ₹1,925/month + GST per client server (t3.small, 10 GB disk, Elastic IP).

---

## Benefits

1. A second CKYC client can go live without touching the first.
2. One client's server going down doesn't stop the others.
3. A client's requests can't quietly leave from another client's IP.
4. Ops know which client is affected from the email subject.

---

## FAQ

| Question | Answer |
|---|---|
| Does Exponentia have to do anything? | No. Same server, same IP, no re-whitelisting. |
| Who can set the Server IP? | CapHive super admins only, like the rest of these screens. |
| Can fund staff or clients see it? | No. |
| Can a client with only CKYC have a server? | Yes. KRA is optional. |
| Can we onboard client two today? | Not until this ships and [the Elastic IP limit](prod-eip-limit.md) is raised. |
| Does it need a deploy window? | No. See [design](design.md#post-deploy-steps) for the checks after deploy. |

---

## Design Principle for the Next Phase

- Keep it to one column and one lookup of it. No new "server" screen or table.
- Risk: two connections holding the same value can drift. The design must keep them in step in one place.
- Risk: the backfill runs on deploy and decides whether Exponentia keeps working. It needs an explicit check afterwards.
