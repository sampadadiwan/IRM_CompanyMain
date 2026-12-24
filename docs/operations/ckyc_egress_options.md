# CKYC and KRA egress: one host per client, one shared host, or the app servers

CERSAI (CKYC) and CVL (KRA) accept calls only from IP addresses each client has whitelisted with
them. This document covers:

- what the CKYC host and its tinyproxy do today;
- how a request can be made to leave from one particular Elastic IP;
- the three ways to give each client its own whitelisted IP, with costs;
- the steps for each.

The state described was checked on the staging and prod servers on 21 Dec 2026. Prices are
approximate: before GST, at about ₹92 to the US dollar, Mumbai region on-demand. They match the
figures already in `openspec/changes/archive/2026-12-24-ckyc-server-per-client/`.

## 1. What tinyproxy does on the CKYC host

```
 App server (Rails, web + Sidekiq)                CKYC host (one per client today)            Registry
 ─────────────────────────────────                ────────────────────────────────            ────────
 builds the request, signs it with the
 fund's key (from ckyc_connections),
 encrypts it to CERSAI's certificate
        │
        │  "CONNECT www.ckycindia.in:443"
        └──────────────► tinyproxy on <Server IP>:8888
                          · is the caller an app server?   (Allow lines)
                          · is the host on the list?       (Filter, 4 hosts)
                          · is the port 443?               (ConnectPort)
                          opens a TCP connection ──────────────────────────────────► CERSAI / CVL
                          then just copies bytes both ways      leaves from the host's
                                                                private IP, which AWS
        ◄═══════════════ TLS 1.3, end to end, app ⇄ CERSAI ═══════════ maps to the client's EIP
```

- **It is a dumb pipe.** It answers HTTP `CONNECT` and copies bytes. TLS runs from the app all the
  way to CERSAI or CVL, so tinyproxy never sees a request, a response, a key or any PAN.
- **It holds nothing.** Keys, certificates and data stay in the app:
  - the signing key is on the fund's CKYC connection;
  - CERSAI's certificate is in `config/ckyc/cersai_{live,uat}.cer`.

  The key files in `/opt/ckyc-keys/` on the hosts are left over from the Digio setup. The app does
  not read them.
- **It only lets in what we expect.**
  - `Allow` names the app servers' private IPs.
  - The filter admits only `testbed.ckycindia.in`, `www.ckycindia.in`, `api.kracvl.com` and
    `krapancheck.cvlindia.com`.
  - Only port 443 is allowed.
  - It listens on 127.0.0.1 and the host's private IP, never on the public IP. The security group
    lets 8888 in from web-sg only.
- **It logs one line per connection**: who connected and to which host. Nothing else.

**The host exists only to own the IP that CERSAI and CVL whitelisted.** The app reaches it through
the connection's **Server IP**: the host's private IP, set per fund in CapHive. CKYC uses
`Ckyc::Cersai::Transport`, KRA uses `Kra::Cvl::Transport`, and both use port 8888.

## 2. How a request leaves from one particular Elastic IP

This is the same on a CKYC host and on an app server:

1. **An EIP is attached to one private IP, not to a machine.** An instance's network card (ENI) can
   hold several private IPs: a primary and secondaries. Each private IP can have at most one EIP.
   AWS swaps that private IP for its EIP on the way out to the internet.
2. **One connection has exactly one source IP.** Adding EIPs never makes a request go out "from
   several IPs". Each connection goes out from whichever private IP it was opened from, so it
   carries that private IP's EIP.
3. **The OS uses the primary private IP unless told otherwise.** For a connection to use a
   secondary IP, the program must **bind** the socket to that address before connecting:
   - **tinyproxy:** `Bind 10.0.1.140` makes its outgoing connections leave from 10.0.1.140. The
     alternative, `BindSame yes`, makes each connection leave from the address it came in on.
   - **Ruby (app server):** `http.local_host = "10.0.2.50"` on `Net::HTTP`. This works in our Ruby.
   - **curl, for checks:** `curl --interface 10.0.1.140 https://checkip.amazonaws.com` prints the
     EIP that the IP maps to.
4. **On Ubuntu, a secondary IP must also be added to the OS.** AWS assigns it, but on a running
   host Ubuntu does not pick it up by itself: cloud-init reads IPs only on an instance's first boot.
   Until a netplan file adds it, nothing can bind to it.

So each client gets one private IP with one EIP, and the program that opens the connection to
CERSAI or CVL binds to that private IP.

**Nothing on the machine knows about EIPs.** tinyproxy and Ruby only choose a *private* source
address. AWS turns that private address into its EIP outside the instance.

On a shared host, the choice is made by **which address the app connects to**:
1. Fund X's Server IP is 10.0.1.140. The app connects to 10.0.1.140:8888.
2. The only tinyproxy listening on 10.0.1.140 is fund X's. It has `Bind 10.0.1.140`, so it opens
   the onward connection from 10.0.1.140.
3. AWS maps 10.0.1.140 to fund X's EIP.

tinyproxy never decides which client a request belongs to: the fund's Server IP already decided
that.

## 3. The options

### A. One CKYC host per client (today)

Each client has its own small EC2 instance. The instance runs tinyproxy, and its primary IP carries
the client's EIP. Exponentia has one on staging and one on prod.

| Pros | Cons |
|---|---|
| Already built, tested and live; no code change | Most expensive: a whole instance per client |
| Full isolation: one client's host problem touches nobody else | One more server per client to patch, watch and keep running |
| Simple to reason about: Server IP = the host | Uses one EIP per client from the quota (prod is 5 of 5) |

### B. One shared CKYC host with an EIP per client

One instance has a secondary private IP and an EIP for each client. For each client, tinyproxy
listens on that client's private IP and binds its outgoing connections to the same IP. Each fund's
**Server IP** is set to its own secondary IP.

**No app code changes.** The Server IP rules already require a private IP that is unique per fund,
and secondary IPs meet both.

| Pros | Cons |
|---|---|
| Far cheaper as clients grow: one instance, plus one EIP per client | Shared fate: if the host is down, every client on it is down (tinyproxy restarts itself, but a host outage affects everyone) |
| No app change; same transports, same Server IP field | Host setup grows: netplan, one tinyproxy per client, and the setup script and rake task need changes |
| Moving a client keeps its EIP: AWS re-points the same EIP, so CERSAI and CVL need no new whitelisting | IPs per instance are limited, so a host takes 4 clients per card, up to 12 on a t4g.small (section 4) |
| One server to patch instead of N | A client may ask for a dedicated IP setup; we can still give them a host of their own (A) |

**How many clients fit on one host** depends on the instance type. Each network card holds a fixed
number of IPs, and an instance can have a few cards: a t4g.small holds 4 clients on one card and 12
on all three. See section 4 for the types and section 5 for how it works.

### C. App servers send directly, with EIPs on the app servers

There are no CKYC hosts and no tinyproxy. Each app server gets a secondary private IP and an EIP per
client, and the Rails code binds to the right one.

**Each client needs one EIP on every app server that might send its calls.** Web requests (Test
connection, the search screen) and Sidekiq jobs can run on either prod server, so:

| Stack | App servers | EIPs per client |
|---|---|---|
| Prod | 15.206.165.118 and 35.154.185.236 | 2 |
| Staging | 52.66.163.132 | 1 |

The client must have **both** prod IPs whitelisted with CERSAI and with CVL.

| Pros | Cons |
|---|---|
| Cheapest in AWS: only EIPs, no instance | Needs code changes: both transports, the Server IP field and its validations, and the proxy check |
| No extra server to run | Twice the EIPs in prod, twice the whitelisting per client, and the EIP quota runs out twice as fast |
| | Ties the whitelist to the web servers: a rebuild, resize, scale-out or DR move must carry the IPs over, or calls fail, and a new app server means another round of whitelisting at CERSAI and CVL |
| | Each client's whitelisted IP is also a public address of our web server (same ENI, same security group) |
| | Registry traffic and web traffic share a machine, so there is no small, locked-down box to point at during a CERSAI or CVL audit |
| | IP limits on the app servers: all are t3.large, 12 per ENI, so at most 11 clients before a second ENI and source routing |

### Rejected: a NAT gateway per client

A NAT gateway costs about $0.056/hour (about ₹3,700 a month) before data charges. That is more than
a host, and it needs a subnet and route table per client. No benefit over A.

## 4. Cost (prod, per month, before GST)

Prices are AWS's on-demand Linux prices for Mumbai (ap-south-1), taken from AWS's price data on 21
Dec 2026. They use ₹92 to the dollar and 730 hours a month.

| Item | Cost a month |
|---|---|
| t4g.small ($0.0112/hr), recommended below | about ₹752 |
| t3.small ($0.0224/hr), what today's hosts use | about ₹1,504 |
| 10 GB gp3 disk (what `ckyc:host:create` makes) | about ₹84 |
| One EIP (all public IPv4 is charged, attached or not) | about ₹335 |

### Which instance type

A network card holds a fixed number of private IPs, and each instance type allows a fixed number of
cards. The card and IP counts below come from `aws ec2 describe-instance-types`. Each host includes
a 10 GB disk. "Per client" includes the client's own EIP.

| Type | Memory | Host a month | Cards | IPs per card | Clients, card 1 only | Per client | Clients, all cards | Per client |
|---|---|---|---|---|---|---|---|---|
| t4g.nano | 0.5 GB | ₹272 | 2 | 2 | 2 | ₹471 | 4 | ₹403 |
| t3a.small | 2 GB | ₹910 | 2 | 4 | 4 | ₹563 | 8 | ₹449 |
| **t4g.small** | 2 GB | **₹836** | 3 | 4 | **4** | **₹544** | **12** | **₹405** |
| t3.small (today) | 2 GB | ₹1,588 | 3 | 4 | 4 | ₹732 | 12 | ₹467 |
| t4g.medium | 4 GB | ₹1,588 | 3 | 6 | 6 | ₹600 | 18 | ₹423 |
| t3.medium | 4 GB | ₹3,093 | 3 | 6 | 6 | ₹850 | 18 | ₹507 |
| t4g.large | 8 GB | ₹3,093 | 3 | 12 | 12 | ₹593 | 36 | ₹421 |

**The EIP is the biggest cost once clients share a host.** It's ₹335 per client whatever the
instance. The host adds only ₹70 to ₹400 per client on top.

**t3 costs about twice as much as t3a (AMD) or t4g (AWS's ARM chip) in Mumbai.** tinyproxy needs
almost no CPU or memory, so any of these is big enough.

**Recommendation: t4g.small.**
- It's the cheapest at 4 clients on one card.
- It grows to 12 clients by adding cards (section 5.6), at ₹405 per client.
- t4g is ARM, so our host tool needs a small change:
  - [ckyc_host.rb](../../lib/tasks/support/ckyc_host.rb) line 23 hard-codes the amd64 Ubuntu
    image; it needs the arm64 path;
  - line 21 makes t3.small the default type.

  Ubuntu packages tinyproxy for ARM.

**Other choices:**
- **t3a.small** needs no tool change because it uses the same image. It stops at 8 clients, because
  it allows only 2 cards.
- **t4g.nano** is not worth it: 512 MB is tight for Ubuntu updates, and you'd run three times as
  many hosts.

**What a change of type involves:**
- **t3 to t3a:** stop the instance, change its type, start it. CKYC and KRA are down for a few
  minutes. The EIP stays attached.
- **t3 to t4g:** this needs a new instance, because the chip is different. Build the shared host new
  as t4g.small and move clients onto it (section 5.7).

### Totals for N clients

Formulas, with t4g.small for A and B:

| Option | Cost for N clients |
|---|---|
| A, a host each | N × ₹1,171 (₹1,925 at today's t3.small) |
| B, card 1 only | ⌈N/4⌉ × ₹836 + N × ₹335 |
| B, all cards | ⌈N/12⌉ × ₹836 + N × ₹335 |
| C | 2N × ₹335 |

| Clients (N) | A: host each | B: card 1 only | B: all cards | C: app servers |
|---|---|---|---|---|
| 1 | ₹1,171 | ₹1,171 | ₹1,171 | ₹670 |
| 5 | ₹5,855 | ₹3,347 | ₹2,511 | ₹3,350 |
| 10 | ₹11,710 | ₹5,858 | ₹4,186 | ₹6,700 |
| 20 | ₹23,420 | ₹10,880 | ₹8,372 | ₹13,400 |

- **B with all cards costs less than C from 5 clients on,** because C needs 2 EIPs per client in
  prod.
- **Exponentia's two hosts** are t3.small with 30 GB disks, about ₹2,090 a month each with the EIP.
  Moving each to t3a.small would save about ₹680 a month per host, with no other change.
- **Staging is extra.** If each client also gets a staging setup:
  - A and B roughly double;
  - C adds N × ₹335, because staging has one app server.
- **All options need the EIP quota raised.** Prod uses 5 of 5. The raise is free, through Service
  Quotas ("EC2-VPC Elastic IPs").

## 5. How B works, and how to set it up

### 5.1 One card

```mermaid
flowchart LR
  subgraph APP["App servers (Rails)"]
    FX["Fund X call<br/>Server IP 10.0.1.140"]
    FY["Fund Y call<br/>Server IP 10.0.1.141"]
  end
  subgraph HOST["Shared CKYC host, t4g.small"]
    subgraph C1["Card 1 (ens5): up to 4 IPs"]
      PX["tinyproxy@x<br/>Listen 10.0.1.140<br/>Bind 10.0.1.140"]
      PY["tinyproxy@y<br/>Listen 10.0.1.141<br/>Bind 10.0.1.141"]
    end
  end
  subgraph AWSN["AWS network, outside the host"]
    NX["10.0.1.140 becomes EIP-X"]
    NY["10.0.1.141 becomes EIP-Y"]
  end
  REG["CERSAI / CVL<br/>see EIP-X or EIP-Y,<br/>both whitelisted"]
  FX -->|"1. connect to 10.0.1.140:8888"| PX
  FY -->|"1. connect to 10.0.1.141:8888"| PY
  PX -->|"2. leave from 10.0.1.140"| NX
  PY -->|"2. leave from 10.0.1.141"| NY
  NX -->|"3. sent as EIP-X"| REG
  NY -->|"3. sent as EIP-Y"| REG
```

1. **The app picks the address.** The fund's **Server IP** is the private IP given to that client.
   The app connects to it on port 8888.
2. **Only that client's tinyproxy listens on that address.** Because of `Bind`, it opens the
   connection to CERSAI or CVL from the same address.
3. **AWS swaps the address on the way out.** It replaces the private source address with the EIP
   attached to it. Replies come back the same way.

Nothing on the host decides which client a call belongs to: the Server IP in CapHive already decided
that. Card 1 holds 4 IPs on a t4g.small, including the host's main IP, which can serve a client as it
does today.

### 5.2 All cards

When card 1 is full, the next client goes on a second card, up to 3 cards and 12 clients on a
t4g.small. The flow is the same, with one extra rule in Linux:

```mermaid
flowchart LR
  FZ["App: Fund Z call<br/>Server IP 10.0.1.150"]
  subgraph HOST["Shared CKYC host, t4g.small"]
    PZ["tinyproxy@z<br/>Listen 10.0.1.150<br/>Bind 10.0.1.150"]
    RT{"Linux routing rule:<br/>from 10.0.1.150<br/>use table 101"}
    subgraph C1["Card 1 (ens5)"]
      I1["10.0.1.111 .140 .141 .142<br/>clients W, X, Y, V"]
    end
    subgraph C2["Card 2 (ens6)"]
      I2["10.0.1.150 .151 .152 .153<br/>clients Z, ..."]
    end
    subgraph C3["Card 3 (ens7)"]
      I3["4 more IPs<br/>4 more clients"]
    end
  end
  NZ["AWS: 10.0.1.150<br/>becomes EIP-Z"]
  REG["CERSAI / CVL<br/>sees EIP-Z"]
  DROP["AWS drops it:<br/>10.0.1.150 is not<br/>card 1's address"]
  FZ -->|"1. connect to 10.0.1.150:8888,<br/>arrives on card 2"| PZ
  PZ -->|"2. leave from 10.0.1.150"| RT
  RT -->|"3. table 101: out by card 2"| I2
  I2 --> NZ
  NZ -->|"4. sent as EIP-Z"| REG
  RT -.->|"without the rule:<br/>Linux uses card 1"| DROP
```

1. The app connects to the client's Server IP, 10.0.1.150. AWS delivers it to card 2, which owns
   that IP.
2. tinyproxy opens the onward connection from 10.0.1.150, as on card 1.
3. **The routing rule sends it out by card 2.** Linux's main route goes out by card 1. AWS drops a
   packet that leaves a card with another card's address as its source. The rule says "anything from
   card 2's IPs goes out by card 2".
4. AWS swaps 10.0.1.150 for EIP-Z, as before.

cloud-init writes the same kind of rule (table 100 + card number) for cards that exist when an
instance is **first** booted. On our hosts it does nothing for cards or IPs added later: its hot-add
setting is off (checked on the staging host, cloud-init 26.2). So we write the rules ourselves
(section 5.6).

### 5.3 Adding a client, in short

```mermaid
flowchart TD
  S(["New client, or a client moving off its own host"]) --> Q1{"Free IP on a card?"}
  Q1 -->|"yes"| A1["1. Add a private IP to that card<br/>(5.5 step 1)"]
  Q1 -->|"no"| Q2{"Card slot left?<br/>t4g.small has 3"}
  Q2 -->|"yes"| A2["1. Create and attach a new card<br/>with 4 IPs (5.6)"]
  Q2 -->|"no"| A3["Start another shared host (5.4)"]
  A1 --> B["2. Attach the client's EIP to the IP:<br/>new EIP, or move its existing one"]
  A2 --> B
  A3 -->|"its main IP serves the client"| B
  B --> C["3. Tell Linux: add the IP,<br/>plus the routing rule if on card 2 or 3"]
  C --> D["4. Start tinyproxy@client:<br/>Listen and Bind on its IP"]
  D --> E["5. Check: curl --interface IP<br/>prints the client's EIP"]
  E --> F["6. CapHive: Server IP on the fund's<br/>CKYC and KRA connections, Test connection"]
  F --> G["7. Client whitelists the EIP with CERSAI and CVL<br/>(skip if the EIP moved with them)"]
```

### 5.4 Setting up the shared host, once

1. **Launch a t4g.small** with `bin/rails ckyc:host:create`, after the arm64 change in section 4.
   Give it a name that isn't a client's, e.g. `ckyc-shared-1`.
   - It gets the usual 10 GB disk and the security group (22 and 8888 from web-sg).
   - Its main IP and EIP serve the first client.
2. **Switch tinyproxy to one process per client.**
   - Stop and disable the stock service: `systemctl disable --now tinyproxy`.
   - Create `/etc/tinyproxy/clients/`.
   - Add the template unit `/etc/systemd/system/tinyproxy@.service`:

   ```ini
   [Unit]
   Description=tinyproxy for CKYC client %i
   Wants=network-online.target
   After=network-online.target

   [Service]
   ExecStart=/usr/bin/tinyproxy -d -c /etc/tinyproxy/clients/%i.conf
   RuntimeDirectory=tinyproxy
   RuntimeDirectoryPreserve=yes
   Restart=always
   RestartSec=5

   [Install]
   WantedBy=multi-user.target
   ```

   - Run `systemctl daemon-reload`.

   One process per client means:
   - adding or restarting one client never interrupts the others;
   - each client has its own log.

   The simpler alternative is one tinyproxy with a `Listen` line per client and `BindSame yes`, which
   sends out from the address a call came in on. It costs two things: every new client means
   restarting the proxy for everyone, and all clients share one log.

### 5.5 Adding a client on a card with room

The example adds client `acme` on card 1 of a host whose main IP is 10.0.1.111, in subnet
10.0.1.0/24 with gateway 10.0.1.1. Check the subnet and gateway with `ip route`.

**1. Give the card a new private IP and attach an EIP to it.**

```sh
aws ec2 assign-private-ip-addresses --network-interface-id eni-CARD1 \
  --secondary-private-ip-address-count 1          # note the IP AWS picks, e.g. 10.0.1.140

aws ec2 allocate-address --domain vpc             # new client: note eipalloc-...
aws ec2 associate-address --allocation-id eipalloc-XXXX \
  --network-interface-id eni-CARD1 --private-ip-address 10.0.1.140
```

**2. Add the IP to Linux.** Put it in `/etc/netplan/60-ckyc-card1.yaml`; netplan merges this file
with cloud-init's file for the same card:

```yaml
network:
  version: 2
  ethernets:
    ens5:                 # card 1; check the name with `ip -br addr`
      addresses:
        - 10.0.1.140/24   # one line per client IP on this card
```

Then run `sudo netplan apply`. Card 1 needs no routing rule: Linux already sends everything out by
card 1.

**3. Start the client's tinyproxy.** Copy the conf that `config/ckyc/tinyproxy_setup.sh` writes into
`/etc/tinyproxy/clients/acme.conf` and change these lines:

```
Listen 10.0.1.140          # only this client's IP (no 127.0.0.1: only one process can have it)
Bind 10.0.1.140            # outgoing connections leave from this IP, so from its EIP
LogFile "/var/log/tinyproxy/acme.log"
PidFile "/run/tinyproxy/acme.pid"
```

Then run `systemctl enable --now tinyproxy@acme`.

**4. Check.**
- `ip -br addr` shows 10.0.1.140.
- `curl --interface 10.0.1.140 https://checkip.amazonaws.com` prints acme's EIP.
- `systemctl status tinyproxy@acme` shows it running.

**5. Security group: nothing to do.** The group belongs to the card, so 8888 from web-sg already
covers the new IP.

**6. In CapHive,** on the fund's CKYC connection and KRA connection, set **Server IP** to
10.0.1.140, then click **Test connection** on each.
- The two must match: the app requires a fund's CKYC and KRA connections to agree.
- The proof is a real CERSAI testbed or CVL call succeeding. CONNECT succeeding shows only that
  tinyproxy let the call through, not that the IP is whitelisted.

**7. The client registers the EIP** with CERSAI and CVL, as in `ckyc_1_3_setup.md`.

### 5.6 Adding a card (card 1 is full)

The example adds card 2 with IPs 10.0.1.150 to .153. For card 3, use `--device-index 2`, table
102 and `ens7`.

**1. Create the card in the host's subnet, with the host's CKYC security group, and attach it.**

```sh
aws ec2 create-network-interface --subnet-id subnet-HOST --groups sg-HOSTCKYC \
  --secondary-private-ip-address-count 3 --description "CKYC shared host 1, card 2"
  # note eni-CARD2, its MAC address and its 4 private IPs (1 main + 3)

aws ec2 attach-network-interface --network-interface-id eni-CARD2 \
  --instance-id i-HOST --device-index 1
```

A card created this way is not deleted with the host. If the host is ever rebuilt, detach the card
and attach it to the new host, and its IPs and EIPs come with it.

**2. Attach an EIP to each IP you are using now,** with `associate-address` as in 5.5. You can leave
free IPs on the card without EIPs until clients arrive. An unattached EIP is still charged.

**3. Tell Linux about the card and add the routing rule,** in `/etc/netplan/61-ckyc-card2.yaml`:

```yaml
network:
  version: 2
  ethernets:
    ens6:
      match:
        macaddress: "02:xx:xx:xx:xx:xx"  # card 2's MAC, from describe-network-interfaces
      set-name: ens6
      dhcp4: true                        # gets the card's main IP, 10.0.1.150
      dhcp4-overrides:
        route-metric: 200                # card 1 keeps the host's own default route
      addresses:                         # the card's other IPs
        - 10.0.1.151/24
        - 10.0.1.152/24
        - 10.0.1.153/24
      routes:                            # table 101: "go out by card 2"
        - to: 0.0.0.0/0
          via: 10.0.1.1
          table: 101
        - to: 10.0.1.0/24
          scope: link
          table: 101
      routing-policy:                    # anything from card 2's IPs uses table 101
        - from: 10.0.1.150
          table: 101
        - from: 10.0.1.151
          table: 101
        - from: 10.0.1.152
          table: 101
        - from: 10.0.1.153
          table: 101
```

This is the same layout cloud-init writes for extra cards on a new instance. Then run
`sudo netplan apply`. It briefly reconfigures networking, so do it at a quiet time. Check:
- `ip rule` lists the four `from 10.0.1.15x lookup 101` rules;
- `ip route show table 101` shows the default route by ens6;
- `curl --interface 10.0.1.150 https://checkip.amazonaws.com` prints that client's EIP.

**4. Then for each client on the card,** do 5.5 steps 3 to 7, with that client's IP.

### 5.7 Moving an existing client onto the shared host

This applies to a client with its own host today (A), such as Exponentia. The client keeps its EIP,
so CERSAI and CVL need no new whitelisting.

1. Prepare an IP for them on the shared host (5.5 steps 1 to 4, or 5.6), **without** attaching an
   EIP.
2. At a quiet time, move their EIP onto that IP:

   ```sh
   aws ec2 associate-address --allocation-id eipalloc-THEIRS \
     --network-interface-id eni-CARDn --private-ip-address 10.0.1.142 --allow-reassociation
   ```

   The EIP leaves the old host within seconds.
3. Straight away, set **Server IP** on the fund's CKYC and KRA connections to 10.0.1.142 and click
   **Test connection**. Calls fail in the minute between steps 2 and 3.
4. Keep the old host stopped (not terminated) for a week, then terminate it. Its keys are in the repo
   and on the fund's connection.

### Tooling to change before doing this for real

- `lib/tasks/support/ckyc_host.rb`:
  - the arm64 image and the default type;
  - a `ckyc:host:add_client` task that runs 5.5 steps 1 to 4;
  - a `ckyc:host:add_card` task for 5.6.
- `config/ckyc/tinyproxy_setup.sh`:
  - take the client code and IP, and write the per-client conf and the template unit;
  - its self-checks must go through the client IP instead of 127.0.0.1.
- `config/ckyc/<client>/hosts.yml`: record the shared host, the card and the client's private IP.
- `docs/operations/ckyc_direct_infra_setup.md`: describe the shared host.
- The laptop tunnel for checks must target the client's IP, not 127.0.0.1.

### Try it on staging first

Use a new staging t4g.small, or the staging host 10.0.1.162 for card 1 only, with spare EIPs.
Check four things:
1. `curl --interface` on a new card 1 IP prints its EIP.
2. After adding card 2 with its routing rule (5.6), `curl --interface` on a card 2 IP prints its EIP.
3. A `tinyproxy@test` on each IP lets CONNECT through from the staging app server.
4. A CERSAI testbed call from a test fund succeeds once that EIP is whitelisted on testbed.

## 6. How to do C (app servers)

1. **AWS.** On each app server's ENI:
   - add a secondary private IP per client;
   - attach a new EIP to each one.

   Prod therefore needs 2 EIPs per client, and staging 1.
2. **OS.** On each app server, add the same netplan file as in B. Check each IP with
   `curl --interface`.
3. **Infrastructure code.** Add the IPs and EIPs to IRM-Infra (Pulumi) so that the following carry
   them over:
   - a rebuilt app server;
   - a replacement app server;
   - a new app server.

   Without this, the next rebuild silently breaks every client's CKYC and KRA.
4. **App code.**
   - **Store several IPs per fund.** Replace the one `server_ip` with the fund's list of local IPs,
     one per app server, e.g. an `egress_ips` list on the connection or a small table. Each process
     uses the one that exists on its own machine (`Socket.ip_address_list`) and fails closed with a
     clear error if none does.
   - **Change both transports** (`Ckyc::Cersai::Transport`, `Kra::Cvl::Transport`): connect
     directly with no proxy and bind to the fund's IP:

     ```ruby
     http = Net::HTTP.new(url.host, url.port, nil)   # nil: no proxy, not even from ENV
     http.local_host = egress_ip                     # leave from this fund's IP, so its EIP
     ```
   - **Rewrite `WithServerIp`'s rules**: private, unique per fund, and CKYC and KRA in step. They
     move to the new field.
   - **Replace `ckyc:proxy:check`** with a check that each fund's IP exists on each app server and
     maps to the expected EIP.
   - **Rewrite the cucumber features** for server IPs, the proxy check and host launch.
5. **The client whitelists both prod EIPs** with CERSAI and with CVL. They do this again whenever an
   app server is added.
6. **Retire the CKYC hosts and tinyproxy** once every fund has been switched and tested.

## 7. Recommendation

- **Move to B on t4g.small hosts:** 4 clients on card 1, up to 12 by adding cards.
  - At 10 clients with all cards in use, it costs about a third of A and less than C.
  - It needs no app code change.
  - Existing clients keep their whitelisted IPs, because the EIP moves with them.
  - Prove it on staging first, including a second card (end of section 5).
- **Until then, move Exponentia's two hosts to t3a.small.** That saves about ₹680 a month each.
  Someone with AWS write access stops each host, changes its type and starts it again.
- **Keep A as an option** for a client that wants, or is required to have, an isolated setup.
- **Avoid C.**
  - It costs more than B with all cards from 5 clients on.
  - It needs real code changes, infrastructure code, twice the whitelisting, and twice the EIP
    quota.
  - It ties every client's whitelisting to the life of our web servers. One rebuild that forgets
    the IPs stops CKYC and KRA for everyone.

**Open questions before deciding:**
- Does CERSAI or CVL object to one machine sending calls for several institutions? Each IP is still
  unique to a client, so it should not matter, but it is worth asking.
- How many IPs does CVL allow a client to whitelist? This matters only for C.
