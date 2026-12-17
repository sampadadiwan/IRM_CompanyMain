# CKYC 2.0 host runbook

CapHive hosts Digio's CKYC 2.0 service for each fund that uses CKYC. This runbook covers setting up
the host, adding a fund, keeping it running, and what to do when something breaks. Design:
`openspec/changes/ckyc-2-0-digio/design.md` (cards ① and ②). Infra code: IRM-Infra `ckyc_host.py`
and `ckyc/` (branch `ckyc-2-0-digio`).

> India stacks only. The US has no CKYC.
>
> Diagram of the host and how requests flow: [ckyc_2_0_architecture.md](../modules/investors/ckyc_2_0_architecture.md).
>
> Testing a new setup end to end in staging: [ckyc_staging_test_plan.md](ckyc_staging_test_plan.md).

> The same host also runs **tinyproxy** for CKYC 1.0, which calls CERSAI directly and needs its calls to leave from
> this host's whitelisted IP. See [CKYC 1.0 setup › tinyproxy](ckyc_1_3_setup.md#we-call-cersai-directly-through-tinyproxy).
> Don't stop or re-IP this host without checking that.

## The pieces

| Piece | What it is | Who owns it |
|---|---|---|
| CKYC host | One EC2 machine per India stack with a fixed Elastic IP; Docker; a shared Postgres container | CapHive ops (Pulumi, IRM-Infra) |
| Fund service | Digio's `digio-ckyc` containers for one fund: compose project `ckyc-<code>`, API on port 1431-1499 | CapHive ops (`provision_fund.sh`) |
| Connection | Admin › CKYC connections in CapHive: service URL, API client, certificates, Test | CapHive super users |
| Enable CKYC | The fund's permission switch; only allowed once the connection is Live and Connected (or UAT and Connected on staging) | CapHive super users |

The app servers (web and Sidekiq) call `http://<host private IP>:<port>`. Nothing else can reach the
service ports. Digio's own UI (port 4200 in the container) is bound to localhost on the host: reach
it with an SSH tunnel through an app server.

> Setting up an environment or a fund? Tick through the [setup checklist](ckyc_setup_checklist.md); this runbook has the commands.

## 1. Set up the host (once per stack)

1. In IRM-Infra on the India stack:
   ```
   pulumi config set manage_ckyc_host true
   pulumi config set ckyc_host_ami <ubuntu 24.04 AMI id for the region>
   pulumi preview        # expect only CKYC resources: host, Elastic IP + association, security group,
                         # S3 bucket (+ public-access block, encryption, versioning), IAM user + policy,
                         # IAM role + policy + instance profile. Nothing existing changes.
   pulumi up
   ```
2. Note the outputs `ckyc_host_private_ip` and `ckyc_host_public_ip`.
3. Create the service user's access key and keep it in SSM, never in a file:
   ```
   aws iam create-access-key --user-name ckyc-service-<stack>-<region>
   aws ssm put-parameter --type SecureString --name /ckyc/<stack>/service_access_key_id --value ...
   aws ssm put-parameter --type SecureString --name /ckyc/<stack>/service_secret_access_key --value ...
   aws ssm put-parameter --type SecureString --name /ckyc/<stack>/postgres_password --value "$(openssl rand -hex 24)"
   ```
4. In CapHive's environment set `CKYC_ALLOWED_HOSTS=<host private IP>` and restart the app and
   Sidekiq. Connections may only point at allowed hosts.
5. Copy Digio's SQL folder ("DB Setup Migration Files") to `/opt/ckyc/digio-sql` on the host.

## 2. Add a fund

A fund is set up **twice**: round 1 with its **UAT** (test) credentials on the **staging** stack, round 2 with its
**Live** credentials on the **production** stack. Production never serves a UAT connection (`CKYC_ALLOW_UAT` is
ignored there), so all testing happens on staging. Use the same short fund code (e.g. `acme`) on both stacks: each
stack has its own host, databases, queues and SSM paths, so they never collide. The business view of the same
process is in [how it works § 5](../modules/investors/ckyc_2_0_how_it_works.md#5-setting-up-a-fund-once).

**What you need from the fund, per round:** CERSAI RE ID, FI code, branch and region codes, consumer key and
secret; Digio's auth key and image names. Put each secret in SSM under
`/ckyc/<stack>/<code>/` (names in IRM-Infra `ckyc/README.md`), never in files, tickets or chat. Pick a free port on
that host (1431, 1432, ...).

Steps for one round (`STACK=staging` with `uat` for round 1, `STACK=production` with `live` for round 2):

1. On the host: `STACK=<stack> AWS_REGION=ap-south-1 ./provision_fund.sh <code> <uat|live> <port>`.
   It creates the database and queue and prints every answer for Digio's setup script.
2. Copy Digio's setup folder to `/opt/ckyc/<code>/setup` and run `./config-setup-2-0.sh` there with those
   answers; choose `generate` for keys. Unzip its output so that Digio's compose file ends up at
   `/opt/ckyc/<code>/api-server/docker-compose.yml` (if the zip has its own top folder, move that folder's
   contents into `api-server`).
3. Run `provision_fund.sh` again with the same arguments: it starts compose project `ckyc-<code>` on the port.
4. Send the fund (or upload for them, if they gave CapHive portal access) the three `portal-upload/*.crt` files and
   this host's Elastic IP for CERSAI's whitelist. **Private keys never leave the host.**
5. `cd /opt/ckyc/<code>/api-server && ./preflight-check.sh && ./init-setup.sh`, then in Digio's UI (tunnel:
   `ssh -L <port+2800>:127.0.0.1:<port+2800> ubuntu@<host>` via an app server) create an API client in Cred
   Management.
6. When CERSAI approves: `cd /opt/ckyc/<code>/setup && ./config-setup-2-0.sh --verify-cersai` must say SUCCESS.
7. In that stack's CapHive Admin › CKYC connections › New (CapHive **super** users only): the fund, environment
   UAT or Live, service URL `http://<host private IP>:<port>`, the API client id and secret, RE ID / branch /
   region, and the three certificates (pasted). Click **Test connection** → Connected.
8. Switch on **Enable CKYC**. The fund's company admin tags its verifying officers (user page › Tags `CkycOfficer`, plus the three CKYC fields).
9. Round 1 only: run the [staging test plan](ckyc_staging_test_plan.md) with the fund's test PANs. Then do round 2
   on production.

## 3. Everyday checks

| What | Where | Healthy |
|---|---|---|
| Connections | Admin › CKYC connections | Live funds show Connected and a recent test |
| Certificate expiry | Ops email from `CkycCertificateExpiryJob` (daily) | No alerts, or renewed in time |
| Registrations | Sidekiq cron: `CkycStatusPollJob` every 5 min, `CkycCertificateExpiryJob` 03:00 IST, `CkycDecisionExpiryJob` 03:15 IST | All three listed and running |
| Containers | `docker ps` on the host | Every `ckyc-<code>` up |
| Disk | `df -h /opt/ckyc` | Under 80% |

## 4. When something breaks

| Symptom in CapHive | Likely cause | Do this |
|---|---|---|
| "CKYC is not available for this fund right now" and ops email "CKYC login refused for [fund]" | The API client was deleted or its secret changed | Create a new client in Digio's UI, update the connection, Test |
| "The CKYC registry isn't responding right now" | The fund's container is down, or the host is | `docker compose -p ckyc-<code> ps`, `logs`, `up -d`; registrations retry by themselves (5 tries) |
| Test says mTLS / handshake failed | CERSAI hasn't approved the certificates, or they expired | `--verify-cersai`; renew and upload certificates, update them on the connection |
| Registrations stay "Awaiting registry" for days | CERSAI slow, or Digio stuck | Check the customer in Digio's UI; Digio support with the customer id `CH-<entity>-<id>` |
| Registration "Failed" after 5 tries | Service unreachable for over an hour | Fix the service, then the team clicks **Resubmit** |

## 5. Upgrading Digio's image

One fund at a time, outside Indian business hours:
```
cd /opt/ckyc/<code>/api-server
docker compose -p ckyc-<code> -f docker-compose.yml -f docker-compose.caphive.yml pull
docker compose -p ckyc-<code> -f docker-compose.yml -f docker-compose.caphive.yml up -d
./preflight-check.sh
```
Then **Test connection** for that fund in Admin.

## 6. Secrets

- Digio's `ckyc-properties.yml` and `ckyc2-keys/` stay on the host, readable by `ubuntu` only.
- CERSAI and Digio credentials live in SSM under `/ckyc/<stack>/`.
- Never email, paste into tickets, or commit them. If one leaks, rotate it with CERSAI / Digio and
  re-run the setup script for that fund.
