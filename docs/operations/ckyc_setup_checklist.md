# CKYC 2.0 — setup checklist (staging and production)

Tick through this page when CKYC 2.0 is set up. Every command block says **where** it runs and starts with
the `cd` into the right directory. Background and troubleshooting are in the [host runbook](ckyc_host_runbook.md),
the [post-deploy steps](../../post_deploy_steps/ckyc-2-0-digio.md) and the
[staging test plan](ckyc_staging_test_plan.md). The business view is in
[how it works § 5](../modules/investors/ckyc_2_0_how_it_works.md#5-setting-up-a-fund-once).

**Order:** all of **Staging** first, including one fund's test round signed off, then **Production**.
Production only ever takes a fund's **Live** credentials (A54).

**Never** put a secret (CERSAI login, Digio key, AWS key, API secret) in a file, ticket, chat, email or shell
history. Secrets go into AWS SSM or the CapHive Admin form. A fund's private keys stay on the CKYC host, with
one encrypted backup in IRM (step 2.4). The `read -s` lines below keep values out of shell history.

---

## Status

Last updated 2026-12-03. **Done** = finished and checked. **Waiting** = blocked on someone outside CapHive.

### Staging — environment (Part 1)

| Step | What | Status | Notes |
|---|---|---|---|
| 1.1 | Digio's setup kit and SQL on the laptop | Done | Kit's Test Bank UAT details used as-is (the user's choice) |
| 1.1 | AWS permissions for `developer` | Done | Inline `ckyc-ssm-parameters` and managed `ckyc-alerts` |
| 1.1 | Digio rotates the credentials shipped in the kit | Dropped | Not needed: the kit's Test Bank credentials are Digio's, sent for testing, and we use them as sent |
| 1.1 | Branches merged (IRM and IRM-Infra) | Pending | Staging runs from branch `ckyc-2-0-digio` |
| 1.2 | CKYC host | Done | `10.0.1.236`, Elastic IP `15.252.207.43` (tagged `DoNotRelease`); created with targeted `pulumi up`s |
| 1.2 | Backups and alarms | Done | Nightly backup to S3 (one restored and checked); disk, services and backup alarms all OK |
| 1.2 | Staging CKYC host **parked** | Stopped 2026-12-03 | `i-0ff8246a92bd61b80` stopped while waiting for CERSAI; Elastic IP and private IP kept; `testbank`'s service restarts on boot. Its 3 alarms' actions are **off**. Before `--verify-cersai`: `aws ec2 start-instances --instance-ids i-0ff8246a92bd61b80`, wait ~1 min, then `aws cloudwatch enable-alarm-actions --alarm-names ckyc-ap-south-1-staging-{backups,disk,services-down}` |
| 1.2 | Alert email confirmed | Done | |
| 1.3 | Stack secrets in SSM | Done | 3 parameters under `/ckyc/staging/` |
| 1.4 | Scripts, Digio's SQL and the host's jobs | Done | `provision_fund.sh`, `digio-sql/`, `/etc/cron.d/ckyc` |
| 1.5 | App settings and deploy | Done, **redeploy pending** | Deployed with the X41/X42 fix; the verifying-officer change (`655bc66fc5`, migration `20261203100000`) is not deployed yet |
| 1.6 | Districts, identities, cron | Done | 20,449 district rows; 446 KYCs linked to 407 identities; 3 CKYC cron jobs |

### Staging — test fund `testbank` (Part 2, round 1 UAT)

Digio's "Test Bank Ltd" registration (RE ID `TBRC00369`), port 1431, connected to CapHive entity 157 "Demo Fund".

| Step | What | Status | Notes |
|---|---|---|---|
| 2.1–2.2 | Fund details and secrets in SSM | Done | `/ckyc/staging/testbank/` |
| 2.3 | Database `ckyc_testbank` and queue | Done | |
| 2.4 | Digio's setup, service running, keys | Done | New keys generated: the kit's own keys don't match its certificates |
| 2.4 | Key backup in IRM | Done | `config/ckyc_keys/staging.in/testbank.yml.enc`, hashes match the host |
| 2.5 | CapHive's API client in Digio | Done | id and secret in SSM |
| 2.6 | Certificates in IRM-Infra | Done | `ckyc/certificates/staging/testbank/` |
| 2.6 | Certificates and IP sent to Digio | Done | Email of 2026-12-03 |
| 2.6 | CERSAI installs the certificates and approves `15.252.207.43` | **Waiting** (Digio / CERSAI) | Until then CERSAI answers "The SSL certificate error" |
| 2.6 | `--verify-cersai` says SUCCESS | Pending | After CERSAI approval |
| 2.7 | Connection for Demo Fund (UAT) | Done | Status **Failed** until CERSAI approval |
| 2.7 | Test connection → Connected | Pending | After CERSAI approval |
| 2.7 | Verifying officer | Done, **check after redeploy** | FM7 User1 (user 103), placeholder CKYC number `90000000000103`; the migration should tag them `CkycOfficer` |
| 2.7 | Enable CKYC for Demo Fund | Pending | Needs Test connection → Connected |
| 2.8 | Staging test plan signed off | Pending | |

### Production (Parts 1–2, round 2 Live)

Started 2026-12-03 without an app deploy: Part 1 except 1.5–1.6 is infrastructure only. Production's Pulumi
state is in S3 (`irm-pulumi-state-production-primary-ap-south-1`); its passphrase is only in IRM's
`production.in` credentials. AWS user `dev`, account `825199636520`.

| Step | What | Status | Notes |
|---|---|---|---|
| 1.1 | Staging round signed off | Pending | Gate for switching CKYC on (2.7), not for building the host |
| 1.1 | AWS permissions for `dev` | Done | Managed `ckyc-alerts` added for SNS |
| 1.1 | Decide on a CKYC IP for the DR region | Pending | A failover host in ap-south-2 needs its own Elastic IP whitelisted by each fund |
| 1.2 | Pulumi config | Done | `manage_ckyc_host`, AMI `ami-019b0ae26e4690753`, `ckyc_alert_email` support@caphive.com (IRM-Infra `88a06c3`) |
| 1.2 | Preview | Done | 19 CKYC creates, plus **43 unrelated pending changes** (DB and web instances, load balancer, VPC, NAT gateway): targeted up only |
| 1.2 | CKYC host, Elastic IP, backups, alarms | Done | Host `i-0df38ef157ffca0ac`, private `10.0.1.85`, Elastic IP **`13.205.124.121`** (tagged `DoNotRelease`; the Live address for Exponentia). Alarms show ALARM until the host's jobs report |
| 1.2 | Alert email confirmed | Done | |
| 1.2 | Old host from the first build | **Pending** | `i-00fb86d01462f6ae7` (key `caphive`) **stopped** 2026-12-03, still marked pending-delete in Pulumi state. To finish: terminate it, delete its empty detached 50 GB data disk, check a preview shows no CKYC changes |
| 1.2 | Production CKYC host **parked** | Stopped 2026-12-03 | `i-0df38ef157ffca0ac` stopped while unused; Elastic IP and private IP kept. Its 3 alarms' actions are **off**. Before Exponentia's certificates or fund set-up: `aws ec2 start-instances --instance-ids i-0df38ef157ffca0ac`, wait ~1 min, then `aws cloudwatch enable-alarm-actions --alarm-names ckyc-ap-south-1-production-{backups,disk,services-down}` |
| 1.2 | First boot checked | Done | cloud-init done, data disk 49G on `/opt/ckyc`, Docker and AWS CLI in, outbound IP is the Elastic IP. Production SSH from outside is normally closed: open port 22 on `web-sg` for your IP first |
| 1.3 | Stack secrets in SSM | Done 2026-12-13 | Postgres password stored; the service user `ckyc-service-production-ap-south-1`'s access key made for Exponentia's service and stored as `service_access_key_id` and `service_secret_access_key` (one key) |
| 1.4 | Scripts, Digio's SQL, host jobs | Done | `provision_fund.sh`, `digio-sql/` (copied from the staging host, same hashes), `/etc/cron.d/ckyc`; health and backup jobs ran once and reported |
| 1.5 | `CKYC_ALLOWED_HOSTS` in `.env.production.in` | Done | `10.0.1.85`, on the branch; no `CKYC_ALLOW_UAT` |
| 1.5 | Production deploy of the branch | **Pending** | Needs the branch merged and released |
| 1.4 | Port 22 on production `web-sg` closed again | **Pending** | Opened 2026-12-03 for this work |
| 1.4 | Network checks | Done | Both app servers reach the CKYC host's fund ports; the host reaches CERSAI live (443), CERSAI UAT (8444) and Digio |
| 1.6 | Districts, identities, cron | Pending | |
| 1.6 | Funds on CKYC 1.0 told lookups pause until connected | Pending | Customer Success |
| 2.x | First fund's Live round | Pending | Exponentia, below |

### Production — first client: Exponentia

CapHive production entity 8022 "Xponentia Capital" (Investment Fund); the guide and email spell it "Exponentia".
Guide sent with the email: `docs/modules/investors/ckyc_2_0_onboarding_exponentia.md`. Test round on staging
(`15.252.207.43`, a second fund next to `testbank`), Live on production (`13.205.124.121`).

**Since 8 December 2026 Exponentia has its own CKYC host on each stack** (`config/ckyc/exponentia/hosts.yml`):
staging `43.204.198.206`, production **`13.207.139.133`**. These are the IPs the fund whitelists, not the shared
hosts' above. One key for all rounds: made on staging on 9 December 2026 (subject the fund's legal name,
expires 2027-12-09, SHA-256 `C2:31:C9:8A:…:A8:92:EB:D8`), restored onto the production host.

| What | Status | Notes |
|---|---|---|
| Own production host | Done 2026-12-13 | `ckyc:host:create CLIENT=exponentia ENV_NAME=production.in`: `i-00dfbe6dbf8cb63a9`, private `10.0.1.111`, Elastic IP `13.207.139.133` (tagged `DoNotRelease`), security group `sg-0ae24b3142572fdcd`. The IP check from AWS printed `13.207.139.133` |
| Laptop SSH to it | Done 2026-12-13 | First SSH gave `Permission denied (publickey)`: the host has the app server's key pair `caphive` (`SHA256:Pf0ztL…`, only on the app server), laptops have `caphive2.pem` (`SHA256:Mq8u57…`). Fix in the setup guide, line 3: add the laptop's public key through the app server (done; `added`) |
| First boot checked (Docker, `/opt/ckyc`, images, outbound IP) | Done 2026-12-13 | `cloud-init` done; `/opt/ckyc` 20G; `digio-ckyc:digio_ckyc_v4.1.3.014` and `digio-ckyc-ui:amd_v1.1.7` pulled; `checkip` prints `13.207.139.133` = the Elastic IP |
| `CKYC_ALLOWED_HOSTS` gets `10.0.1.111` | Merged (#2038), **not deployed** | Needed before the connection (guide line 31), not for the certificate |
| Staging key restored onto the production host | Done 2026-12-13 | Hashes on the host match. Guide line 12 (2.6, "Round 3"): production backup `config/ckyc_keys/production.in/exponentia.yml.enc`, hashes `25acdc67…` (keystore) and `a68b97f0…` (certificate) |
| Keystore password in production SSM | Done 2026-12-13 | Copied from `/ckyc/staging/exponentia/keystore_password` to `/ckyc/production/exponentia/keystore_password` |
| Fund secrets in production SSM, `/ckyc/production/exponentia/` | Done 2026-12-13 | All seven in `ap-south-1`: `keystore_password`, `db_password`, `digio_auth_key` (production `DIGIO_CLIENT_ID`/`DIGIO_SECRET`), `digio_admin_username`, `digio_admin_password`, `api_client_id`, `api_client_secret`. The last four were first saved in `us-east-1` from a terminal without `AWS_REGION`; moved, hashes compared, the `us-east-1` copies deleted (guide, "The region") |
| Scripts, SQL and jobs on the new host (guide line 6a) | Done 2026-12-13 | `/opt/ckyc/provision_fund.sh`; `/opt/ckyc/digio-sql-v4.1` (12 files, from the staging host); backup and health jobs installed; `config-setup.sh` and CERSAI's live certificate (`CN=DS CERSAI`, expires 2027-09-24) in `/opt/ckyc/exponentia/setup/` |
| Database and queue | Done 2026-12-13 | `ckyc_exponentia` (33 tables) in `ckyc-postgres` (postgres:16); queue `ckyc-production-exponentia` |
| `config-setup.sh` | Done 2026-12-13 | Run unattended as on staging; keys `path`, alias `exponentia-ckyc`, `digio-env` PROD, live FI code. First run failed with exit 126 until `chmod +x` (guide line 16). After the unzip the keystore and `.cer` hashes still match the backup |
| Service `ckyc-exponentia` on the production host | Up 2026-12-13 | Port 1431 (UI 127.0.0.1:4231); health `UP`, database `UP`; images `digio_ckyc_v4.1.3.014` / `amd_v1.1.7` |
| Digio's UI: institution, admin, API client (step 5) | Done 2026-12-13 | Through the SSH tunnel. Institution code the live FI code; admin username `support`, email `support@caphive.com`; API client in SSM |
| Certificate and IPs sent to the fund | Pending | `exponentia_public_key.cer`; testbed `43.204.198.206`; live `13.207.139.133` only: no live round from staging (round 2 skipped) (`cersai_instructions.md`) |

| What | Status | Notes |
|---|---|---|
| Email and guide sent to Exponentia | Pending | Text drafted 2026-12-03; fill in the secure channel first |
| Secure channel for their consumer key and secret | **Pending** (CapHive) | Not decided |
| Legal organisation name (goes into the certificates) | Received 2026-12-09 | Kept out of git: ask CapHive ops |
| CERSAI CKYC 2.0 registration, test and live | **Waiting** (Exponentia) | |
| FI code, region and branch codes, maker and checker user IDs | Received 2026-12-09 | Testbed and live codes differ. Kept out of git: ask CapHive ops. No RE ID: that is CKYC 2.0's, and 1.0 doesn't use it |
| Maker and checker portal logins working | **Waiting** (Exponentia) | Passwords had expired; reset links sent to both 2026-12-09. The fund keeps its passwords: we don't need them |
| Test PANs from CERSAI | **Waiting** (Exponentia) | |
| Verifying officers: name, designation, employee code, 14-digit CKYC number | **Waiting** (Exponentia) | Tagged `CkycOfficer` by their company admin |
| What Digio must provide for Exponentia | **Pending** (ask Digio) | The 3 items in the table below |
| Certificate made (one key for testbed and live) | Done 2026-12-09 | On the staging host `/opt/ckyc/exponentia/api-server/ckyc-keys/`; subject `CN` and `O` the legal name, `C=IN`; expires **2027-12-09**; SHA-256 `C2:31:C9:8A:61:0B:64:7F:81:71:C0:DF:9B:69:E4:0E:61:96:19:CF:8D:96:3F:05:DB:05:6E:33:A8:92:EB:D8`. Password in SSM `/ckyc/staging/exponentia/keystore_password`; backup `config/ckyc_keys/staging.in/exponentia.yml.enc`; certificate `config/ckyc/exponentia/exponentia_public_key.cer` |
| Certificate sent to the fund, with the IP `43.204.198.206` | Pending | |
| Round 1 service `exponentia_uat` on the staging host | Up 2026-12-09 | Port 1432 (UI 127.0.0.1:4232); DB `ckyc_exponentia_uat` (33 tables); queue `ckyc-staging-exponentia_uat`; images `digio_ckyc_v4.1.3.014` / `amd_v1.1.7`; `digio-env` UAT; Digio auth key = live Digio pair (SSM). `config-setup.sh` run unattended from a pre-filled `.ckyc-deploy-config.json` (secrets read from SSM on the host), `keytool` via the `eclipse-temurin:17-jre` container |
| Round 1: institution, admin and API client in Digio's UI (step 5) | Done 2026-12-09 | Institution code the testbed FI code; admin `support@caphive.com`; SSM `digio_admin_password`, `api_client_id`, `api_client_secret` under `/ckyc/staging/exponentia_uat/` |
| Round 1: CKYC connection in CapHive Admin, Test connection | Waiting (the fund's checker approval; CERSAI might also have to activate it) | |
| Fund's checker approves the certificate and IP on each portal | **Waiting** (Exponentia) | The checker's approval completes it (CERSAI manual 4.2.9); CERSAI might still have to activate it |

#### What Digio must do for Exponentia

Digio does **nothing on CERSAI's website** for Exponentia: certificate upload and IP approval are Exponentia's,
under its own CERSAI login (Digio did them for `testbank` only because Test Bank Ltd is Digio's own
registration). Digio has three things to provide, all to CapHive. Ask for them in one email to Digio.

| # | Ask Digio for | Round | Why we need it | Blocks | Status |
|---|---|---|---|---|---|
| D1 | **A Digio auth key for Exponentia**, one for UAT and one for Live, billed to CapHive | Both | Digio's `config-setup-2-0.sh` checks the key with Digio's billing (`billing_preflight`) before it builds the fund's service; it goes into SSM `/ckyc/<stack>/<fund>/digio_auth_key` | Setting up Exponentia on either host (2.4) | **Pending** |
| D2 | **CERSAI's Live public files:** CERSAI's encryption public key, signing public key and mTLS root certificate for `secureapi.ckycregistry.co.in`, or written confirmation that the kit's files are valid for Live | Live | The script copies them into `ckyc2-keys/` as `cersai_encryption_public_key.pem`, `cersai_signing_public_key.pem`, `cersai_root_mtls.cer`. The kit was only ever used against CERSAI's UAT gateway; with UAT files, every Live call fails | Exponentia's Live set-up on production (2.4) | **Pending** |
| D3 | **Confirmation that the production host may run Digio's software:** same image version (`digio_ckyc_v4.2.001R`), same download access, and that rotating the kit's credentials won't cut that access | Live | Production's host has Digio's SQL but has never pulled Digio's image | Exponentia's Live set-up on production (2.4) | **Pending** |

Optional: if Exponentia's team gets stuck on CERSAI's portal, ask Digio to walk them through the upload and IP
request screens.

Still owed by Digio from the email of 2026-12-03, not Exponentia-specific: CERSAI approval for `testbank`
(staging). Not chased: that host is stopped and CKYC 2.0 isn't in use.

### Also open

| Item | Status | Notes |
|---|---|---|
| Staging Pulumi stack has ~44 unrelated pending changes (ACM certificate replace, new web server, db replica, route table delete, stale AMI ids) | Pending | Not CKYC's; review before anyone runs a plain `pulumi up` on staging |
| Digio's kit problems reported (mismatched keys, CKYC 1.0 URL in the SQL seed, `ckyc_bulk_download` crash) | Done | Same email; workarounds are in the steps below |

---

## Where commands run

| Name below | Machine | Directory |
|---|---|---|
| **Laptop · IRM-Infra** | your machine | `~/work/IRM-Infra` |
| **Laptop · IRM** | your machine | `~/work/IRM` |
| **App server** | any app server of the stack | `/home/ubuntu/IRM/current` |
| **CKYC host** | the CKYC EC2 host, reached through an app server | `/opt/ckyc` and below |

Set these once per shell on your laptop. They are used by every block below. Pick the column for the round.

| Setting | Staging | Production |
|---|---|---|
| `STACK` | `staging` | `production` |
| `ENVNAME` (Capistrano stage) | `staging_in` | `production_in` |
| `RAILS_ENV` | `staging` | `production` |
| AWS account (keys from IRM's Rails credentials) | `174852986003`, from `config/credentials/staging.in.yml.enc` | `825199636520`, from `config/credentials/production.in.yml.enc` |
| `APP` (an app server, from `config/deploy/<stage>.rb`) | `52.66.163.132` | `15.206.165.118` |
| `CKYC` (CKYC host private IP, `pulumi stack output ckyc_host_private_ip`) | `10.0.1.236` | `10.0.1.85` |
| CKYC host Elastic IP (what CERSAI approves) | `15.252.207.43` | `13.205.124.121` |
| SSH key | `~/.ssh/altxdev.pem` for both hops | `~/.ssh/caphive2.pem` for both hops (the CKYC host's key pair is set by `ckyc_key_name: caphive2`) |
| Pulumi state | S3: `s3://irm-pulumi-state-staging-primary-ap-south-1` | S3: `s3://irm-pulumi-state-production-primary-ap-south-1` (passphrase in `production.in` credentials) |

**Staging:**
```bash
# Laptop, in ~/work/IRM (to read the AWS keys from the staging credentials without printing them)
cd ~/work/IRM
export STACK=staging ENVNAME=staging_in RAILS_ENV=staging AWS_REGION=ap-south-1 AWS_DEFAULT_REGION=ap-south-1
unset AWS_PROFILE AWS_SESSION_TOKEN
eval "$(bundle exec ruby -rshellwords -ractive_support -ractive_support/encrypted_configuration -e '
  c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/staging.in.yml.enc",
        key_path: "config/credentials/staging.in.key", env_key: "NONE", raise_if_missing_key: true).config
  puts "export AWS_ACCESS_KEY_ID=#{c[:AWS_ACCESS_KEY_ID].to_s.shellescape} AWS_SECRET_ACCESS_KEY=#{c[:AWS_SECRET_ACCESS_KEY].to_s.shellescape}"')"
aws sts get-caller-identity --query Account --output text     # must print 174852986003
export APP=52.66.163.132 CKYC=10.0.1.236
ssh-add ~/.ssh/altxdev.pem
ssh ubuntu@$APP hostname                                       # must answer
```

**Production:** the same block with `STACK=production ENVNAME=production_in RAILS_ENV=production`,
`production.in.yml.enc` / `production.in.key`, account `825199636520`, `APP=15.206.165.118` and
`ssh-add ~/.ssh/caphive2.pem`.

Use a fresh terminal for each round, so staging keys are never live while you work on production.

---

## Part 1. Once per environment

### 1.1 Before you start

- [ ] Staging only: Digio's setup folder `config-setup-2-0`, its SQL folder `DB Setup Migration Files` and image
  names are on your laptop, received through a secure channel. Below they are in `~/ckyc-digio/`.
- [ ] Production only: the staging round is signed off (2.8), and branch `ckyc-2-0-digio` is merged in IRM and
  IRM-Infra.
- [ ] **AWS permissions.** The identity that runs Pulumi and the SSM steps needs SSM parameters under `/ckyc/*`,
  and SNS topics and CloudWatch alarms named `ckyc-*`. Check:
  ```bash
  # Laptop, any directory
  ME=$(aws sts get-caller-identity --query Arn --output text)
  ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
  aws iam simulate-principal-policy --policy-source-arn "$ME" \
    --action-names ssm:PutParameter sns:CreateTopic cloudwatch:PutMetricAlarm \
    --resource-arns "arn:aws:ssm:ap-south-1:${ACCOUNT}:parameter/ckyc/x" \
    --query "EvaluationResults[].[EvalActionName,EvalDecision]" --output text
  # all three "allowed". Any "implicitDeny": an account admin runs the block below once.
  ```
  Grant as one **managed** policy: AWS caps a user's inline policies at 2,048 bytes in total, which staging's
  `developer` had nearly used up.
  ```bash
  # Laptop, any directory, as an account admin. USER = the IAM user that runs Pulumi.
  USER=<iam user>
  ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
  cat > /tmp/ckyc-ops.json <<EOF
  {"Version": "2012-10-17", "Statement": [
    {"Effect": "Allow", "Action": ["ssm:PutParameter", "ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath",
                                   "ssm:DeleteParameter", "ssm:AddTagsToResource"],
     "Resource": "arn:aws:ssm:ap-south-1:${ACCOUNT}:parameter/ckyc/*"},
    {"Effect": "Allow", "Action": ["sns:CreateTopic", "sns:DeleteTopic", "sns:GetTopicAttributes", "sns:SetTopicAttributes",
                                   "sns:Subscribe", "sns:Unsubscribe", "sns:GetSubscriptionAttributes", "sns:SetSubscriptionAttributes",
                                   "sns:ListSubscriptionsByTopic", "sns:ListTagsForResource", "sns:TagResource", "sns:UntagResource"],
     "Resource": "arn:aws:sns:*:${ACCOUNT}:ckyc-*"},
    {"Effect": "Allow", "Action": ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms", "cloudwatch:DescribeAlarms",
                                   "cloudwatch:ListTagsForResource", "cloudwatch:TagResource", "cloudwatch:UntagResource"],
     "Resource": "arn:aws:cloudwatch:*:${ACCOUNT}:alarm:ckyc-*"}]}
  EOF
  aws iam create-policy --policy-name ckyc-ops --policy-document file:///tmp/ckyc-ops.json
  aws iam attach-user-policy --user-name "$USER" --policy-arn "arn:aws:iam::${ACCOUNT}:policy/ckyc-ops"
  rm /tmp/ckyc-ops.json
  ```
  (Staging has the same permissions as inline `ckyc-ssm-parameters` plus managed `ckyc-alerts`.)

### 1.2 Create the CKYC host — Laptop · IRM-Infra

- [ ] Log in to the stack's Pulumi state and select the stack. Staging's state is in S3; check production's:
  ```bash
  cd ~/work/IRM-Infra
  source venv/bin/activate
  aws s3api head-bucket --bucket irm-pulumi-state-${STACK}-primary-ap-south-1 --region ap-south-1 \
    && echo "S3 state: use (b)" || echo "No S3 state bucket: use (a)"
  ```
  **(a) Pulumi Cloud** (state not moved to S3 yet; log in with the account that holds the stacks):
  ```bash
  cd ~/work/IRM-Infra
  pulumi login https://api.pulumi.com
  pulumi stack ls                          # must list ${STACK}-ap-south-1
  pulumi stack select ${STACK}-ap-south-1
  ```
  **(b) S3.** The state passphrase is kept in up to three places; this tries them in turn (the same order as
  IRM's DR tasks, `load_pulumi_passphrase!`):
  ```bash
  cd ~/work/IRM-Infra
  unset PULUMI_CONFIG_PASSPHRASE
  for name in /irm/pulumi/passphrase/${STACK}.in /irm/pulumi/passphrase; do      # 1-2: SSM, per env then older shared name
    PULUMI_CONFIG_PASSPHRASE=$(aws ssm get-parameter --name $name --with-decryption --region ap-south-1 \
      --query Parameter.Value --output text 2>/dev/null) && break
  done
  if [ -z "$PULUMI_CONFIG_PASSPHRASE" ]; then                                    # 3: IRM's Rails credentials
    PULUMI_CONFIG_PASSPHRASE=$(cd ~/work/IRM && bundle exec ruby -ractive_support -ractive_support/encrypted_configuration -e '
      c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/#{ARGV[0]}.in.yml.enc",
            key_path: "config/credentials/#{ARGV[0]}.in.key", env_key: "NONE", raise_if_missing_key: true).config
      print c[:PULUMI_CONFIG_PASSPHRASE]' $STACK)
  fi
  export PULUMI_CONFIG_PASSPHRASE
  [ -n "$PULUMI_CONFIG_PASSPHRASE" ] && echo "passphrase found" || echo "NO PASSPHRASE: ask whoever ran the state migration"
  pulumi login "s3://irm-pulumi-state-${STACK}-primary-ap-south-1?region=ap-south-1"
  pulumi stack select ${STACK}-ap-south-1
  pulumi config get key_name                   # staging: altx.dev   production: caphive
  ```
  Done when `pulumi stack --show-name` prints `${STACK}-ap-south-1`.
- [ ] Switch the CKYC host on:
  ```bash
  cd ~/work/IRM-Infra
  pulumi config set manage_ckyc_host true
  # Canonical's current Ubuntu 24.04 image for ap-south-1 (the host is a t3.medium, so amd64)
  AMI=$(aws ssm get-parameter --region ap-south-1 --query Parameter.Value --output text \
    --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id)
  echo $AMI                                          # ami-0…
  pulumi config set ckyc_host_ami $AMI
  pulumi config set ckyc_alert_email <ops address>   # gets the CKYC host's alarms (staging: support@caphive.com)
  ```
- [ ] Preview, and create **only** the CKYC resources. A stack's state can be behind its code: staging's preview
  on 2026-12-03 also wanted a certificate replace, new servers, a route table delete and more. A plain
  `pulumi up` would have applied all of that, so always target:
  ```bash
  cd ~/work/IRM-Infra
  pulumi preview --json 2>/dev/null \
    | jq -r '.steps[] | select(.op != "same") | .urn | select(test("::ckyc-ap-south-1-"))' > /tmp/ckyc-urns.txt
  wc -l < /tmp/ckyc-urns.txt      # a new host: 19 (host, Elastic IP + association, security group, bucket + 4 settings,
                                  # service user + policy, role + policy + profile, alerts topic + email, 3 alarms)
  TARGETS=(); while read -r urn; do TARGETS+=(--target "$urn"); done < /tmp/ckyc-urns.txt
  pulumi preview "${TARGETS[@]}"  # only those, nothing replaced
  pulumi up "${TARGETS[@]}"
  rm /tmp/ckyc-urns.txt
  ```
  If an alarm fails with `ListTagsForResource … AccessDenied` right after a permission change, it was created
  anyway: run the same three lines again (staging needed this once).
- [ ] Note the addresses and check the host's first boot:
  ```bash
  cd ~/work/IRM-Infra
  pulumi stack output ckyc_host_private_ip     # → export CKYC=<this>, and the table above
  pulumi stack output ckyc_host_public_ip      # the Elastic IP CERSAI approves
  ssh -J ubuntu@$APP ubuntu@$CKYC 'cloud-init status; ls -ld /opt/ckyc && docker --version && aws --version'
  # want: status: done, /opt/ckyc owned by ubuntu, Docker and AWS CLI versions
  ```
  If the status is `error` or `/opt/ckyc` is missing, see why and run the first-boot setup again (safe to repeat):
  ```bash
  cd ~/work/IRM-Infra
  ssh -J ubuntu@$APP ubuntu@$CKYC 'sudo tail -20 /var/log/cloud-init-output.log'
  ssh -J ubuntu@$APP ubuntu@$CKYC 'sudo bash -s' < ckyc/host_setup.sh      # ends "CKYC host ready: … /opt/ckyc"
  ```
- [ ] Click the confirmation link AWS emailed to `ckyc_alert_email` ("AWS Notification - Subscription
  Confirmation"). Until then no alarm reaches anyone.

### 1.3 Stack secrets in SSM — Laptop, any directory

- [ ] The Postgres password first: it proves you can write to SSM **before** any access key is made.
  ```bash
  aws ssm put-parameter --region ap-south-1 --type SecureString --overwrite \
    --name /ckyc/${STACK}/postgres_password --value "$(openssl rand -hex 24)"
  ```
- [ ] Only if that worked: the service user's access key, straight into SSM. If storing fails, the key is
  deleted again (an AWS secret key is shown only once, so an unstored key is useless).
  ```bash
  USER=ckyc-service-${STACK}-ap-south-1
  read -r id secret < <(aws iam create-access-key --user-name $USER \
    --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
  aws ssm put-parameter --region ap-south-1 --type SecureString --overwrite --name /ckyc/${STACK}/service_access_key_id --value "$id" \
    && aws ssm put-parameter --region ap-south-1 --type SecureString --overwrite --name /ckyc/${STACK}/service_secret_access_key --value "$secret" \
    || { aws iam delete-access-key --user-name $USER --access-key-id "$id"; echo "NOT STORED: key deleted"; }
  unset id secret
  aws ssm get-parameters-by-path --region ap-south-1 --path /ckyc/${STACK} --query 'Parameters[].Name'   # 3 names
  aws iam list-access-keys --user-name $USER --query 'AccessKeyMetadata[].AccessKeyId'                   # exactly 1
  ```

### 1.4 Scripts, Digio's SQL and the host's jobs — Laptop · IRM-Infra

- [ ] ```bash
  cd ~/work/IRM-Infra
  scp -J ubuntu@$APP ckyc/provision_fund.sh ubuntu@$CKYC:/opt/ckyc/
  scp -J ubuntu@$APP -r ~/ckyc-digio/"DB Setup Migration Files" ubuntu@$CKYC:/opt/ckyc/digio-sql
  ssh -J ubuntu@$APP ubuntu@$CKYC 'chmod +x /opt/ckyc/provision_fund.sh && ls /opt/ckyc /opt/ckyc/digio-sql'
  ```
- [ ] The nightly database backup and the health reports (IRM-Infra `ckyc/README.md` "Backups and alerts"):
  ```bash
  cd ~/work/IRM-Infra
  scp -J ubuntu@$APP ckyc/backup_dbs.sh ckyc/health_report.sh ckyc/install_jobs.sh ubuntu@$CKYC:/tmp/
  ssh -J ubuntu@$APP ubuntu@$CKYC "cd /tmp && bash install_jobs.sh ${STACK} ap-south-1 && rm backup_dbs.sh health_report.sh install_jobs.sh"
  ssh -J ubuntu@$APP ubuntu@$CKYC "sudo STACK=${STACK} AWS_REGION=ap-south-1 /opt/ckyc/health_report.sh && echo reported"
  ```
  The `…-backups` alarm shows ALARM until the first night's backup has run (21:00 UTC); that's expected.

### 1.5 App settings and deploy — Laptop · IRM

The app's settings are in the repo's `.env.staging.in` / `.env.production.in` (not secrets: an IP and a flag).
`AWS_REGION=ap-south-1` and `SUPPORT_EMAIL_TO` are already there. Staging has `CKYC_ALLOWED_HOSTS=10.0.1.236`
and `CKYC_ALLOW_UAT=1`.

- [ ] ```bash
  cd ~/work/IRM
  # staging: both lines. production: only the first, never CKYC_ALLOW_UAT
  echo "CKYC_ALLOWED_HOSTS=$CKYC" >> .env.${RAILS_ENV}.in
  [ "$STACK" = staging ] && echo "CKYC_ALLOW_UAT=1" >> .env.staging.in
  grep -n 'CKYC_\|^AWS_REGION\|^SUPPORT_EMAIL_TO' .env.${RAILS_ENV}.in
  git add .env.${RAILS_ENV}.in && git commit -m "CKYC: allow the ${STACK} CKYC host" && git push
  bundle exec cap $ENVNAME deploy        # runs the migrations, restarts the app and Sidekiq
  ```

### 1.6 Data and checks — App server

- [ ] ```bash
  # Laptop
  ssh ubuntu@$APP
  ```
  ```bash
  # App server
  bash -l                      # a login shell: Ruby isn't on the PATH of a plain ssh command
  cd /home/ubuntu/IRM/current
  export RAILS_ENV=staging     # production on production
  bin/rails runner 'p ENV["CKYC_ALLOWED_HOSTS"], ENV["CKYC_ALLOW_UAT"], CkycConnection.india_region?'
  # staging: "<ip>", "1", true     production: "<ip>", nil, true

  bin/rails ckyc:import_districts                 # dry run: 20,449 rows, 831 districts
  EXECUTE=1 bin/rails ckyc:import_districts

  bin/rails ckyc:link_identities                  # dry run: "Would link N KYCs"
  EXECUTE=1 bin/rails ckyc:link_identities        # "Linked N KYCs", same N

  bin/rails runner 'p CkycDistrict.count, Sidekiq::Cron::Job.all.map(&:name).grep(/Ckyc/)'
  # 20449, ["CkycStatusPollJob", "CkycCertificateExpiryJob", "CkycDecisionExpiryJob"]
  ```
- [ ] The CKYC host answers from the app server on a fund's port (after step 2.4):
  ```bash
  # App server
  curl -s -o /dev/null -w '%{http_code}\n' http://<ckyc_host_private_ip>:1431/   # any HTTP code, not a timeout
  ```
- [ ] **Production only:** Customer Success has told funds that used CKYC 1.0 that lookups are paused until
  their CKYC 2.0 service is connected.

---

## Part 2. Once per fund, per round

Round 1 is **UAT on staging** (`STACK=staging`, `uat`). Round 2 is **Live on production**
(`STACK=production`, `live`), only after round 1 is signed off. Below, `acme` is the fund's short code and
`1431` its port: pick a free port (1431, 1432, …) on that host and write both down.

### 2.1 From the fund (secure channel)

Send the fund the [onboarding guide](../modules/investors/ckyc_2_0_fund_onboarding.md) first.


- [ ] FI code, RE ID, branch code, region code (UAT for round 1, Live for round 2)
- [ ] CERSAI consumer key and secret (UAT / Live)
- [ ] Someone at the fund who can log in to CERSAI's portal (for 2.6)

From **Digio** (CapHive pays Digio for each fund): the fund's Digio auth key.
- [ ] Verifying officers: which of the fund's CapHive users, with their designation, employee code and CKYC number
- [ ] Round 1: a few CERSAI test PANs

### 2.2 The fund's secrets in SSM — Laptop, any directory

- [ ] ```bash
  export CODE=acme PORT=1431
  for k in fi_code re_id branch_code region_code consumer_key consumer_secret digio_auth_key; do
    read -rs -p "$k: " v; echo
    aws ssm put-parameter --type SecureString --overwrite --name /ckyc/${STACK}/${CODE}/$k --value "$v"
  done
  aws ssm put-parameter --type SecureString --overwrite --name /ckyc/${STACK}/${CODE}/db_password --value "$(openssl rand -hex 24)"
  aws ssm get-parameters-by-path --path /ckyc/${STACK}/${CODE} --query 'Parameters[].Name'   # 8 names
  ```

### 2.3 Create the fund's database and queue — CKYC host

- [ ] ```bash
  # Laptop: copy Digio's setup folder for this fund, then log in
  ssh -J ubuntu@$APP ubuntu@$CKYC "mkdir -p /opt/ckyc/${CODE}/setup"
  scp -J ubuntu@$APP -r ~/ckyc-digio/config-setup-2-0/. ubuntu@$CKYC:/opt/ckyc/${CODE}/setup/
  ssh -J ubuntu@$APP ubuntu@$CKYC
  ```
  ```bash
  # CKYC host
  cd /opt/ckyc
  STACK=staging AWS_REGION=ap-south-1 ./provision_fund.sh acme uat 1431
  #     production round: STACK=production ... ./provision_fund.sh acme live 1431
  ```
  It creates database `ckyc_acme` and queue `ckyc-<stack>-acme`, sets CERSAI's 2.0 gateway in the database
  (Digio's SQL seeds the CKYC 1.0 address), then prints the answers for Digio's script. Keep that output on
  screen for the next step.

### 2.4 Digio's setup and the fund's keys — CKYC host

- [ ] ```bash
  # CKYC host
  cd /opt/ckyc/acme/setup
  ./config-setup-2-0.sh          # answer with the printed values; environment UAT (round 1) or LIVE (round 2);
                                 # keys: generate. Always: keys shipped in a kit may not match its certificates
                                 # (Digio's Test Bank kit's didn't), and keys are never copied between rounds
  ls deployment-output/          # digio-ckyc-2-0-api-server.zip and portal-upload/*.crt
  ```
- [ ] Put Digio's output where the script expects it (`/opt/ckyc/acme/api-server/docker-compose.yml`):
  ```bash
  # CKYC host
  cd /opt/ckyc/acme
  rm -rf /tmp/acme-out && unzip -q setup/deployment-output/digio-ckyc-2-0-api-server.zip -d /tmp/acme-out
  mkdir -p api-server
  if [ -f /tmp/acme-out/docker-compose.yml ]; then cp -r /tmp/acme-out/. api-server/; else cp -r /tmp/acme-out/*/. api-server/; fi
  ls api-server/docker-compose.yml
  ```
- [ ] In `api-server/ckyc-properties.yml`, set `enabled-feature` to `ckyc_search, ckyc_download, ckyc_upload`.
  Image `digio_ckyc_v4.2.001R` won't start with `ckyc_bulk_download` in that list.
- [ ] Start the fund's service:
  ```bash
  # CKYC host
  cd /opt/ckyc
  STACK=staging AWS_REGION=ap-south-1 ./provision_fund.sh acme uat 1431     # same arguments as 2.3
  docker compose ls | grep ckyc-acme                                         # running
  ```
- [ ] First start of the service:
  ```bash
  # CKYC host
  cd /opt/ckyc/acme/api-server
  ./preflight-check.sh
  ./init-setup.sh
  ```
  `init-setup.sh` assumes Digio's port 1423. If its calls fail, run them by hand against the fund's port.
- [ ] **Back up the fund's private keys.** They exist only on this host's disk; without them a lost disk means
  new keys and a new CERSAI approval. Encrypted with the environment's credentials key, like the credentials files:
  ```bash
  # Laptop
  cd ~/work/IRM
  ssh -J ubuntu@$APP ubuntu@$CKYC 'tar -C /opt/ckyc/acme/api-server -cf - ckyc2-keys jwt-keys ckyc-properties.yml' \
    | SOURCE="$CKYC /opt/ckyc/acme/api-server" ENV_NAME=${STACK}.in FUND=acme bin/rails ckyc:keys:backup
  ssh -J ubuntu@$APP ubuntu@$CKYC 'cd /opt/ckyc/acme/api-server && sha256sum ckyc2-keys/* jwt-keys/* ckyc-properties.yml | cut -c1-16'
  # the first 16 hex of each hash must match what backup printed
  git add config/ckyc_keys/${STACK}.in/acme.yml.enc && git commit -m "CKYC key backup: ${STACK} acme" && git push
  ```
  Re-run it whenever the keys change (each round, renewals) or `ckyc-properties.yml` is edited.
  **To restore** onto a new or rebuilt host (then run 2.3's `provision_fund.sh` again):
  ```bash
  # Laptop
  cd ~/work/IRM
  ENV_NAME=${STACK}.in FUND=acme bin/rails ckyc:keys:restore \
    | ssh -J ubuntu@$APP ubuntu@$CKYC 'mkdir -p /opt/ckyc/acme/api-server && tar -C /opt/ckyc/acme/api-server -xpf -'
  ```

### 2.5 API login for CapHive — Laptop + Digio's UI

- [ ] ```bash
  # Laptop: tunnel to Digio's UI (port + 2800), then open http://localhost:4231
  ssh -J ubuntu@$APP -L 4231:127.0.0.1:4231 ubuntu@$CKYC
  ```
  In Digio's UI › Cred Management, create an API client. Keep its id and secret for step 2.7 (paste them
  straight into the Admin form; don't save them anywhere else).

### 2.6 Certificates to the fund, CERSAI approval

- [ ] Fetch the three **public** certificates (never the keys) into IRM-Infra, and commit them
  (`ckyc/certificates/README.md`):
  ```bash
  # Laptop
  cd ~/work/IRM-Infra
  mkdir -p ckyc/certificates/${STACK}/acme
  ssh -J ubuntu@$APP ubuntu@$CKYC 'cd /opt/ckyc/acme/api-server/portal-upload && tar -cf - *.crt README.txt' \
    | tar -C ckyc/certificates/${STACK}/acme -xf -
  grep -l PRIVATE ckyc/certificates/${STACK}/acme/* || echo "public only"
  git add ckyc/certificates/${STACK}/acme && git commit -m "CKYC certificates: ${STACK} acme" && git push
  ```
- [ ] Send the fund the 3 `.crt` files, their `README.txt` (portal key type, dates, fingerprints) and this
  stack's Elastic IP (`pulumi stack output ckyc_host_public_ip`).
- [ ] The fund uploaded them on CERSAI's portal and asked CERSAI to approve the IP. *(Fund; usually several days)*
- [ ] CERSAI approved. Check from the host:
  ```bash
  # CKYC host
  cd /opt/ckyc/acme/setup
  ./config-setup-2-0.sh --verify-cersai      # must say SUCCESS
  ```
  Before approval CERSAI's gateway answers "The SSL certificate error" (nginx 495/400) and searches return
  "CKYC 2.0 token rejected".

### 2.7 Connect the fund in CapHive — browser (CapHive super user)

- [ ] **Admin › CKYC connections › New**: the fund; environment **UAT** (round 1) or **Live** (round 2); service
  URL `http://<ckyc_host_private_ip>:1431`; the API client id and secret from 2.5; RE ID, branch, region; the
  three certificates (paste the text of each `.crt` from `ckyc/certificates/<stack>/acme/`). The fund's FI code
  must already be set in its entity settings.
- [ ] **Test connection** → **Connected**. Before CERSAI's approval it says **Failed** with the registry's message.
- [ ] The fund's **company admin** tags each verifying officer: their user page › Tags `CkycOfficer`, then the
  three CKYC fields shown (designation, employee code, the officer's 14-digit CKYC number). A CapHive support
  user signed in as the fund's company admin can do it for them.
- [ ] Switch on **Enable CKYC** for the fund. CapHive refuses until Test connection says Connected.

### 2.8 Prove it

- [ ] **Round 1 (staging):** the [staging test plan](ckyc_staging_test_plan.md) run end to end and signed off,
  including the live photo on a real phone and laptop (task 8.8) and Digio's real answers recorded for A18, A36,
  A37, A39, A44, A46, A52 and E51 (test plan Part 5, task 8.9).
- [ ] **Round 2 (production):** one real lookup done with the fund (an investor who agreed to it).
- [ ] Calendar reminder for certificate renewal, 30 days before expiry (ops also get an email).

**The fund is live when** its production connection shows Live · Connected, CKYC is enabled and one real lookup
worked.

---

## Part 3. After go-live

- [ ] Daily checks in the [runbook § 3](ckyc_host_runbook.md#3-everyday-checks). The host's alarms (disk,
  services, backups) email `ckyc_alert_email`.
- [ ] Yearly certificate renewal per fund: repeat 2.4 (keys: generate, then back up), 2.6 and 2.7's Test connection.
- [ ] Known gaps tracked: no ops alert on repeated poll failures, Digio's SQS notices not read, no CKYC host in
  the DR region ([feature README › Open items](../../openspec/changes/ckyc-2-0-digio/README.md#open-items-before-go-live)).
