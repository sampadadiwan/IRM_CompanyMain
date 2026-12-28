# Slack: each firm's own Slack app — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Today every firm connects Slack through **one shared CapHive Slack app** per region.
- One shared app means one shared set of keys for every firm: if they leaked, requests could be faked for any firm, and saving from Slack picks the firm by workspace alone.
- CapHive's rule for Slack is **no message may ever reach the wrong firm**, at any cost.
- No firm has connected Slack yet, so this is the moment to change the model with nothing to migrate.

```mermaid
flowchart LR
    S["One shared CapHive app<br/>one set of keys"] --> A["Alpha Capital's Slack"]
    S --> B["Beta Partners' Slack"]
    S --> C["Gamma Fund's Slack"]
```

---

## What Changes

- Each firm creates **its own Slack app** in its own workspace, from a ready-made app description CapHive gives it.
- The firm pastes its app's three keys into CapHive. They are stored encrypted for that firm only and never shown again.
- Connect, alerts and saving from Slack all use the firm's own app. CapHive's shared Slack app is retired. **BREAKING** for the setup steps only (no firm is connected today).
- Every request from Slack must carry the firm's own address **and** its own signature, so a request can only ever reach the firm whose app sent it.
- On connect, CapHive posts a welcome message telling people how to check that saving from Slack works (`/caphive help`). Saving from Slack starts switched off on each channel, so until it is on the message (and the setup page) says how to switch it on.
- The Save to CapHive form shows only the fields of what is being saved: a task gets Due date and Assign to, an event gets Starts and Ends.
- Before any alert goes out, CapHive double-checks that the alert and the channel belong to the same firm.

### Key concepts

```mermaid
flowchart LR
    F["Firm"] --> APP["Your Slack app<br/>one per firm"]
    APP --> KEYS["App keys<br/>Client ID, Client Secret,<br/>Signing Secret"]
    APP --> DESC["App description<br/>(manifest)"]
    APP --> CH1["Connected channel<br/>#fund-ops"]
    APP --> CH2["Connected channel<br/>#ir-team"]
    CH1 --> AL["Alerts"]
    SL["Saving from Slack<br/>/caphive, Save to CapHive"] --> APP
    APP --> CHK["Saving check<br/>not checked / working / failing"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Your Slack app | The firm's own Slack app; CapHive uses it to post and to receive saves | "CapHive" app in Alpha Capital's workspace |
| App description (manifest) | A ready-made text Slack reads to create the app with the right settings | Opened by **Create app in Slack** |
| App keys | Three values from the app's Basic Information page in Slack | Client ID `4829301746.7712093384` |
| Connected channel | One Slack channel that receives alerts | #fund-ops |
| Saving from Slack | People save a Slack message as a note, task or event on an investor | `/caphive note Rhea Family Trust: wants Q3 statement` |
| Saving check | Whether CapHive has seen a genuine request from your app | "Working · checked 10 Dec 2026, 14:02" |

**Your Slack app**
- What: one Slack app per firm, created by the firm in its own workspace.
- Why: the firm's keys protect only the firm's messages; nobody else's app can reach its data.
- Not covered: more than one workspace per firm; Microsoft Teams (unchanged).
- Example: Meera creates "CapHive" in Alpha Capital's workspace and connects #fund-ops and #ir-team through it.

**Saving check**
- What: CapHive records the last genuine request from your app, and the last one that failed the signature check.
- Why: a wrong Signing Secret only shows up when someone saves from Slack; the check makes it visible at setup.
- Not covered: whether the person saving is a CapHive user (their own message tells them).
- Example: Raj types `/caphive help`; the page changes to "Working · checked 10 Dec 2026, 14:02".

### Flow Diagram

Setting Slack up — before: CapHive staff register one app per region; firms click Connect.

```mermaid
flowchart LR
    A["CapHive staff create<br/>a shared Slack app per region"] --> B["Staff add its keys<br/>to the region's settings"]
    B --> C["Firm admin clicks Connect"]
    C --> D["Slack consent, pick channel"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A,B manual
```

Setting Slack up — after: the firm creates its own app; CapHive staff do nothing.

```mermaid
flowchart LR
    A["Firm admin clicks<br/>Set up your Slack app"] --> B["Create app in Slack<br/>(description prefilled)"]
    B --> C["Paste the app's<br/>three keys into CapHive"]
    C --> D["Connect, pick channel"]
    D --> E["Welcome message<br/>in the channel"]
    E --> F{"/caphive help<br/>works?"}
    F -- "yes" --> G["Saving check: Working"]
    F -- "no" --> C
    classDef added fill:#d4edda,stroke:#2e7d32,color:#000
    class A,B,C,E,F,G added
```

Saving from Slack — before: the firm is picked by workspace; one shared key proves the request.

```mermaid
flowchart LR
    A["Raj types /caphive"] --> B["Slack signs with the<br/>shared CapHive key"]
    B --> C{"Which firm?<br/>by workspace only"}
    C --> D["Saved"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

Saving from Slack — after: the firm's own address and key decide, before anything else.

```mermaid
flowchart LR
    A["Raj types /caphive"] --> B["Slack signs with<br/>Alpha Capital's key"]
    B --> C["Sent to Alpha Capital's<br/>own CapHive address"]
    C --> D{"Signature matches<br/>Alpha's key?"}
    D -- "yes" --> E["Saved to Alpha Capital"]
    D -- "no" --> F["Refused; Saving check<br/>shows the failure"]
    classDef added fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D,F added
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera Shah | Company admin, Alpha Capital (CapHive) | Creates the Slack app, saves its keys, connects channels |
| Priya Nair | Slack workspace admin, Alpha Capital | Approves the new app if the workspace requires approval |
| Raj Iyer | Employee, Alpha Capital (CapHive and Slack) | Checks saving works; saves notes from Slack |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Integrations on, Slack enabled for the firm"]
        Z2["Meera can create Slack apps<br/>(or Priya approves)"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Set up your Slack app"] --> A2["A2 Create app in Slack"]
        A2 --> A3["A3 Copy the three keys"]
        A3 --> A4{"A4 Keys accepted?"}
        A4 -- "no" --> A3
        A4 -- "yes" --> A5["A5 Connect, pick #fund-ops"]
        A5 --> A6{"A6 Slack accepts<br/>the keys?"}
        A6 -- "no" --> A3
        A6 -- "yes" --> A7["A7 Welcome message posted"]
        A7 --> A8["A8 Raj types /caphive help"]
        A8 --> A9{"A9 Saving check<br/>Working?"}
        A9 -- "no" --> A3
    end
    subgraph PB["Part B — every time"]
        B1["B1 Capital call approved"] --> B2["B2 Alert in #fund-ops"]
        B3["B3 Raj saves a note"] --> B4["B4 Note on the investor"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Replace a secret"]
        C2["C2 Connect another channel"]
        C3["C3 Remove the app"]
    end
    P0 --> A1
    A9 -- "yes" --> B1
    A9 -- "yes" --> B3
    PB --> PC
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5,A6,A7,A8,A9 once
    class B1,B2,B3,B4 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Integrations on, Slack enabled for the firm | Slack only shows for enabled firms | CapHive support (unchanged) |
| Meera is a company admin | Only company admins manage integrations | Settings › Users |
| Permission to create apps in the Slack workspace | Slack may require workspace admin approval | Priya, in Slack's admin settings |
| A free slot for an app (free Slack plans allow 10) | The firm's app counts towards Slack's limit | Slack workspace |
| Raj's Slack email equals his CapHive email | Saving from Slack acts as the matching CapHive user | Raj's profiles |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Settings › Integrations › Slack › **Set up your Slack app** | Opens the page | Creates Alpha Capital's private CapHive address for Slack | "Your Slack app" page, step 1 |
| A2 | Meera | Your Slack app › **Create app in Slack** | Picks the Alpha Capital workspace, clicks Create | Slack opens with CapHive's app description prefilled | Slack shows the new app's Basic Information |
| A2a | Priya | Slack admin | Approves the app (only if the workspace requires it) | — | App approved |
| A3 | Meera | Slack › Basic Information › App Credentials | Copies Client ID, Client Secret, Signing Secret into CapHive, clicks **Save app details** | Checks each value's format; stores them encrypted; records a security event | "Slack app details saved. Next: connect a channel." |
| A4 | Meera | Your Slack app | (wrong format) | Refuses the save; nothing stored | Message under the field, e.g. "Client Secret should be 32 letters and numbers…" |
| A5 | Meera | Your Slack app › **Connect a channel** | Allows in Slack, picks #fund-ops | Signs in with Alpha Capital's app; keeps the workspace on the app | "Slack connected to #fund-ops" |
| A6 | Meera | — | (Slack refuses the keys) | No connection created | "Slack didn't accept your app's Client ID or Client Secret. Check them on Your Slack app, then click Connect again." |
| A7 | — | #fund-ops | — | Posts the welcome message; records an Activity entry | Welcome message in Slack |
| A8 | Raj | Slack, any channel | Types `/caphive help` | Checks Alpha's signature; marks the Saving check Working | Raj privately sees how to save; the page shows "Working · checked 10 Dec 2026, 14:02" |
| A9 | Meera | Your Slack app | (Saving check failing) | — | "Slack's last request couldn't be verified (10 Dec 2026, 14:05). The Signing Secret saved here is probably wrong — replace it." |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Fund ops | Capital call › Approve | Approves "Q3 2026 Drawdown" | Queues one alert per subscribed channel of Alpha Capital | — |
| B2 | — | #fund-ops | — | Checks the alert and channel are the same firm, then posts | "Capital call *Q3 2026 Drawdown* approved for *Alpha Growth Fund I*: INR 25,00,00,000 due on Dec 15, 2026." |
| B3 | Raj | Slack | `/caphive note Rhea Family Trust: wants Q3 statement early` | Alpha's address and signature checked; Raj matched by email | "Saved to Rhea Family Trust as a note dated Dec 10, 2026. Open in CapHive" |
| B4 | Raj | CapHive › Rhea Family Trust | Opens the investor | — | The note, with "Saved from Slack" |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Your Slack app › **Replace secrets** | Pastes a new Client Secret and/or Signing Secret | Stores them; resets the Saving check to "not checked yet"; security event | "Slack app secrets replaced. Type /caphive help in Slack to check saving still works." |
| C1a | Meera | Replace secrets | Pastes a different Client ID while channels are connected | Refuses | "Disconnect your Slack channels before switching to a different Slack app." |
| C2 | Meera | Your Slack app › **Connect a channel** | Picks #ir-team | Second connection through the same app | "Slack connected to #ir-team" + welcome message |
| C3 | Meera | Your Slack app › **Remove app** | Confirms | Disconnects every Slack channel (revoking at Slack), deletes the keys, security event | "Slack app removed. 2 channels disconnected." |

### What you see

```
+--------------------------------------------------------------------+
| Your Slack app  (i)                                                |
|                                                                    |
| 1  Create your app in Slack                                        |
|    [ Create app in Slack ]   Copy description   Download (.yaml)   |
|                                                                    |
| 2  Paste the app's keys   (Slack: Basic Information > App Creds)   |
|    Client ID       [ 4829301746.7712093384            ]            |
|    Client Secret   [ ********************************  ]           |
|    Signing Secret  [ ********************************  ]           |
|                                          [ Save app details ]      |
|                                                                    |
| 3  Connect a channel                     [ Connect a channel ]     |
|    Connected: #fund-ops (Connected)                                |
|                                                                    |
| Saving from Slack:  Working - checked 10 Dec 2026, 14:02           |
+--------------------------------------------------------------------+
```

After saving, step 2 reads: "Client ID 4829301746.7712093384 · Client Secret •••• · Signing Secret •••• · saved by Meera Shah on 10 Dec 2026 · Replace secrets · Remove app".

```
 #fund-ops
 +--------------------------------------------------------------+
 | CapHive  APP                                                 |
 | CapHive is connected to this channel. Alerts for Alpha       |
 | Capital will appear here.                                    |
 | To check saving to CapHive works, type /caphive help         |
 +--------------------------------------------------------------+
```

### What goes wrong

- Meera pastes the Client Secret into the Signing Secret box and the other way round. Both are 32 characters, so the format check passes.
- A5 Connect fails: Slack refuses the Client Secret. Meera sees "Slack didn't accept your app's Client ID or Client Secret…".
- She swaps them back with **Replace secrets** and connects. The welcome message arrives.
- If only the Signing Secret were wrong, Connect would work but A8 would fail: Raj's `/caphive help` gets Slack's own error, and the page shows the "couldn't be verified" warning. Meera replaces the Signing Secret; Raj tries again; the check shows Working.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create app in Slack | Meera (Priya approves if needed) | Once |
| 2 | Paste three keys, Save | Meera | Once |
| 3 | Connect a channel | Meera | Once per channel |
| 4 | Type `/caphive help` | Anyone | Once, after setup |

---

## User Stories

### US-1: Set up the firm's own Slack app

**As a** company admin, **I want** CapHive to give me a ready-made Slack app to create, **so that** our Slack only talks to CapHive through keys we own.

**Acceptance criteria:**
- Integrations › Slack shows **Set up your Slack app** until the firm has saved app details.
- The page offers **Create app in Slack** (opens Slack with the description prefilled), **Copy description** and **Download (.yaml)**.
- The description names this region's CapHive addresses and the firm's private address for Slack.
- Saving needs all three keys in the right format; secrets are never shown again.

### US-2: Connect a channel through the firm's app

**As a** company admin, **I want** Connect to use our own app, **so that** alerts are posted by our app only.

**Acceptance criteria:**
- **Connect a channel** is offered only once app details are saved; a direct request without them is refused with "Set up your Slack app first: Integrations › Slack › Set up."
- The first connection fixes the workspace; a connect from another workspace is refused.
- Every connect posts the welcome message and records an Activity entry.

### US-3: Check that saving from Slack works

**As a** company admin, **I want** to see whether Slack's requests reach CapHive, **so that** I know the setup is complete.

**Acceptance criteria:**
- The Saving check shows "Not checked yet", "Working · checked <date time>" or the failure warning.
- Any genuine request (including `/caphive help`) marks it Working; a request to the firm's address that fails the signature check records the failure.

### US-4: Messages never reach another firm

**As** CapHive, **I want** every request and every alert tied to exactly one firm by its own keys, **so that** no message can leak between firms.

**Acceptance criteria:**
- A request is accepted only at the firm's own address and only with that firm's signature.
- An alert whose firm differs from its channel's firm is not sent; the Activity entry fails and CapHive is alerted.

### US-5: Replace or remove the app

**As** a company admin, **I want** to rotate secrets or remove the app, **so that** I stay in control of the keys.

**Acceptance criteria:**
- Replace secrets resets the Saving check.
- A different Client ID is refused while channels are connected.
- Remove app disconnects every Slack channel first (revoking at Slack), then deletes the keys.

---

## UI Behavior

### Integrations › Slack card

```
+---------------------------------+     +---------------------------------+
| Slack (i)                       |     | Slack (i)                       |
| Post events to a channel        |     | Post events to a channel        |
|                                 |     |                                 |
| [ Set up your Slack app ]       |     | [ Connect a channel ]           |
+---------------------------------+     | Your Slack app                  |
        no app details yet              +---------------------------------+
                                                app details saved
```

- "Not set up in this region" no longer appears for Slack.
- "Try a simulated connection" stays as today; simulated connections need no app.

### Your Slack app page

See the mockup in [What you see](#what-you-see).

- Steps 1–3 are on one page; step 3 is disabled until step 2 is saved.
- The Saving check line shows only after the first channel is connected.
- Help is in tooltips: where each key is in Slack; why the firm owns the app.

### Connection page › Capture tab

- Shows the same Saving check line as the app page.
- The Capture switch behaves as today.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| More than one Slack workspace per firm | Not planned |
| Microsoft Teams, webhooks, other connectors' app keys | Unchanged |
| Simulated Slack connections | Unchanged (the simulated app) |
| Personal Slack messages (DMs) | Possible later change |
| More alert events | Possible later change |
| Link only alerts (event and fund name only, no figures) | Possible later change |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Client ID | Digits, a dot, digits (e.g. 4829301746.7712093384) | Blank |
| Client Secret | Exactly 32 lowercase letters/digits | Blank |
| Signing Secret | Exactly 32 lowercase letters/digits | Blank |
| Client ID change | Refused while any Slack channel is connected | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Connect without app details (direct request) | "Set up your Slack app first: Integrations › Slack › Set up." |
| Slack refuses the Client ID or Client Secret | "Slack didn't accept your app's Client ID or Client Secret. Check them on Your Slack app, then click Connect again." |
| Connect from a different workspace | "This Slack app is set up for the Alpha Capital workspace. Connect from that workspace, or remove the app and set up a new one." |
| Request to the firm's address with a bad signature | Slack shows its own error to the sender; the app page shows the "couldn't be verified" warning |
| Request to an unknown address | Refused; nothing logged against any firm |
| Request without a firm address (old shared address) | Refused, unless signed by the simulated app |
| Alert's firm differs from its channel's firm | Not sent; Activity "Not sent: this event belongs to another firm"; CapHive's team alerted |
| Support signed in as Meera | Cannot save, replace or remove app details: "Slack app details can't be changed while CapHive support is signed in as you." |
| Two firms in one workspace, each with its own app | Each firm's saves go to that firm only |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Shared CapHive app or firm's own? | Firm's own app; shared app retired |
| 2 | Existing connections to migrate? | None exist; no migration |
| 3 | Workspaces per firm | One |
| 4 | How the firm gets the app description | Prefilled "Create app in Slack" link, plus copy and download |
| 5 | How the firm proves saving works | Welcome message with `/caphive help`; Saving check on the page |
| 6 | Alert content | Unchanged (full messages); Link only deferred to a later change |

---

## Capabilities

### New Capabilities

- `integrations/slack-app`: the firm's own Slack app — description, keys, Saving check, replace and remove.

### Modified Capabilities

- `integrations/slack`: connect through the firm's app; welcome message on connect.
- `integrations/inbound-capture`: requests tied to the firm by its own address and signature (replaces workspace matching and the two-firms refusal).
- `integrations/events`: send-time same-firm check on every delivery.
- `integrations/connections`: Slack's catalogue card offers Set up / Connect a channel instead of region setup.

---

## Impact

- Integrations page: Slack card and a new "Your Slack app" page.
- Slack connection page: Saving check on the Capture tab.
- Slack sign-in, alerts and saving from Slack: use the firm's keys.
- The delivery of every integration alert: one extra same-firm check.
- Region settings: the Slack keys are no longer needed and are removed.
- Live-testing docs and Slack setup docs: rewritten for the firm-owned app.

---

## Benefits

1. A firm's Slack traffic is protected by keys only that firm holds.
2. A leaked key exposes at most one firm, never all of them.
3. No CapHive staff setup per region; a firm can start Slack on its own.
4. Admins see at setup whether saving from Slack works.

---

## FAQ

| Question | Answer |
|---|---|
| Who can set up the app? | Company admins of firms with Integrations on and Slack enabled |
| Does the firm need a paid Slack plan? | No; the app counts towards the free plan's 10 apps |
| What if our workspace blocks new apps? | A Slack workspace admin approves the app once |
| Can CapHive staff see the keys? | No; they are encrypted and never displayed, even to the firm |
| What happens to existing connections? | None exist; nothing to migrate |
| Does this change any emails? | No |
| What if someone pastes the wrong secret? | Connect or the Saving check says so; Replace secrets fixes it |
| Are simulated connections affected? | No |
| How does it work under the hood? | See [design.md](design.md) |

---

## Design Principle for the Next Phase

- Reuse the existing sign-in flow; only where the keys come from changes.
- Reuse the existing inbound endpoint and capture pipeline; add the firm's address in front.
- The "Your Slack app" page should copy the existing webhook form screen, not invent a new one.
- Risk of complexity: the app record vs. connections — keep it one small firm-level record, not a new connection status.
- Risk: the Saving check could become a status machine; keep it as two timestamps.
