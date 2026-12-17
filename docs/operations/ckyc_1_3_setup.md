# CKYC 1.0 (Digio DigiCKYC, API document v1.3): setting up a fund, step by step

CKYC 1.0 is the CKYC lookup that is live in CapHive: search by PAN, send an OTP to the investor's CKYC mobile,
download the record. CapHive does not call Digio's own servers for this. Each fund gets its **own** copy of
Digio's DigiCKYC service. It runs in Docker on CapHive's CKYC host. CapHive calls that service, and the service
calls CERSAI (the CKYC registry) **in the fund's name**, under the fund's FI code and registration.

```
 CapHive app --(service URL + API login)--> fund's DigiCKYC service --(signed with the fund's key, from our IP)--> CERSAI
                                             on CapHive's CKYC host
```

| Who | Does |
|---|---|
| **Fund** (its CKYC Institutional Admins, maker and checker) | Registers with CERSAI, creates region and branch, uploads our certificate and IP on the CKYC portal |
| **CapHive ops** | Starts the CKYC host, generates the fund's key and certificate, deploys the fund's DigiCKYC service, connects it in CapHive |
| **Digio** | Supplies the setup script, images and SQL; per their guide they run or check the Docker deployment over remote access |

Commands and host details are in the [host runbook](ckyc_host_runbook.md) and the
[setup checklist](ckyc_setup_checklist.md). Digio's and CERSAI's source files are kept in [ckyc_1_3_digio/](ckyc_1_3_digio/README.md).

## We call CERSAI directly, through tinyproxy

> Since the `ckyc-direct-cersai-1-3` change, CKYC 1.0 lookups **do not use Digio's DigiCKYC service**. CapHive signs
> the request with the fund's key and sends it to CERSAI itself. Where this page talks about deploying or connecting
> the DigiCKYC service (steps 4 to 6), that is the old path.

CERSAI answers only calls that come from the IP the fund whitelisted. That IP is the CKYC host's. Our app runs on
other servers, with other IPs. So the CKYC host runs **tinyproxy**, a small forwarding proxy: the app sends its
CERSAI calls to it, and it passes them on, so CERSAI sees the whitelisted IP.

```
 app server  --port 8888-->  CKYC host (tinyproxy)  -->  CERSAI
 own IP, not whitelisted     whitelisted IP              sees the whitelisted IP
```

- It only forwards. TLS runs from the app to CERSAI, so tinyproxy can't read or change the request or the answer. It
  holds no keys and no investor data.
- It forwards only to `testbed.ckycindia.in` and `www.ckycindia.in`, and port 8888 is open only to the app servers.
- The app finds it through the env var `CKYC_EGRESS_PROXY=http://<CKYC host private IP>:8888`.
- **If tinyproxy or the CKYC host is down, CKYC lookups fail for every fund.** `CkycProxyCheckJob` checks every 5
  minutes and emails `SUPPORT_EMAIL_TO` after two failures in a row, and again when it is back. To check by hand, run
  `bin/rails ckyc:proxy:check` on an app server. If it fails, check `systemctl status tinyproxy` on the host first.
- **Setting it up, or testing from a laptop: [CKYC direct infrastructure setup](ckyc_direct_infra_setup.md).**

To debug a lookup, grep `ckyc_direct.` in the Rails log: each request and CERSAI's answer are logged, including
investor data (OTP masked). `CKYC_LOG_EXCHANGES=false` turns this off.

## Terms used on this page

### `<code>`: the fund's short name

Wherever this page writes `<code>`, put a short lowercase name that we pick for the fund. Examples are `testbank`
(the test fund already set up on staging) and `exponentia`. Use letters and digits only, no spaces.

Several funds share one CKYC host, so each fund's pieces need a name that keeps them apart. The code is used for:

| What | Name | Example for `exponentia` |
|---|---|---|
| The fund's folder on the CKYC host | `/opt/ckyc/<code>/` | `/opt/ckyc/exponentia/` |
| Its Docker Compose project (its running service) | `ckyc-<code>` | `ckyc-exponentia` |
| Round 1's testbed service | `ckyc-<code>_uat` | `ckyc-exponentia_uat` |
| Its secrets in SSM (below) | `/ckyc/<stack>/<code>/...` | `/ckyc/staging/exponentia/api_client_secret` |
| Its key alias in the keystore | `<code>-ckyc` | `exponentia-ckyc` |

Pick the code once, write it in the [checklist](ckyc_setup_checklist.md), and use the same code on staging and
production. Each stack has its own host and its own AWS account, so the same code never collides.

### SSM: where secrets are kept

SSM is **AWS Systems Manager Parameter Store**, a service in our AWS account that stores values encrypted. We use
it so secrets never sit in files, email, chat or tickets. Staging and production are separate AWS accounts, so each
has its own SSM.

**Where the values are.** Not on the laptop and not on the CKYC host: SSM is an AWS service, so the values live
encrypted in the stack's AWS account (staging `174852986003`, production `825199636520`), **region `ap-south-1`**.
SSM is per region: a value saved in another region is invisible to the host (see "The region" below). The laptop only sends them there;
the host only reads them through its AWS role. In the AWS Console: Systems Manager › Parameter Store. The one
exception is Digio's setup script, which copies some of them in plain text into `.ckyc-deploy-config.json` and
`config-setup.log` on the host (mode 600, 4.3).

**What goes into SSM for a fund.** The keystore password is per fund, `/ckyc/<stack>/<code>/keystore_password`
(step 2.2). Everything else is per service, `/ckyc/<stack>/<service>/` (`<code>_uat` in round 1, `<code>` in rounds 2
and 3, so the two staging services don't overwrite each other):
- `digio_auth_key`: Digio's auth key (line 15)
- `db_password`: the service's database password (line 18)
- `digio_admin_username`, `digio_admin_password`: the login of Digio's admin user in its UI (step 5)
- `api_client_id`, `api_client_secret`: CapHive's API client from Digio's UI (step 5)

So a service has six values, seven when the service and the fund share a name (rounds 2 and 3, where
`keystore_password` sits in the same folder).

We don't hold the fund's CERSAI portal passwords: its admins do the portal steps themselves (step 3).

Once per stack, not per fund: the shared Postgres password at `/ckyc/<stack>/postgres_password` (see the
[host runbook](ckyc_host_runbook.md), section 1).

The API client id and secret are also typed into CapHive's Admin › CKYC connections form (step 6.3). CapHive keeps
the secret encrypted in its own database.

**Who reads it:**
- The CKYC host, through its AWS role. `provision_fund.sh` uses this to fetch the values it needs.
- Ops, with the AWS CLI on a laptop set up for that stack. See "Where commands run" in the
  [checklist](ckyc_setup_checklist.md).

**Logging in to the stack's AWS account from the laptop.** There is no separate AWS login: the stack's AWS keys are
in IRM's Rails credentials, and this block decrypts them (with `config/credentials/<stack>.in.key`) into the
environment of the current terminal only. Nothing is printed. Use a fresh terminal on the laptop, not an SSH
session:
```bash
cd ~/work/IRM
export AWS_REGION=ap-south-1 AWS_DEFAULT_REGION=ap-south-1
unset AWS_PROFILE AWS_SESSION_TOKEN
eval "$(bundle exec ruby -rshellwords -ractive_support -ractive_support/encrypted_configuration -e '
  c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/staging.in.yml.enc",
        key_path: "config/credentials/staging.in.key", env_key: "NONE", raise_if_missing_key: true).config
  puts "export AWS_ACCESS_KEY_ID=#{c[:AWS_ACCESS_KEY_ID].to_s.shellescape} AWS_SECRET_ACCESS_KEY=#{c[:AWS_SECRET_ACCESS_KEY].to_s.shellescape}"')"
aws sts get-caller-identity --query Account --output text   # must print 174852986003 (production: 825199636520)
```
The `unset` only affects this terminal: a profile or session token left over from another login would otherwise win
over the staging keys. Closing the terminal ends the login. Production: `production.in.yml.enc` and
`production.in.key`, run by someone with production access.

**The region: run the whole block in every new terminal.** The `export AWS_REGION` line matters as much as the
keys. A terminal without it uses the laptop's default region from `~/.aws/config` (`us-east-1` on ops laptops), and
`put-parameter` then succeeds there without a word, where the host never looks. `get-caller-identity` doesn't
catch this: it prints the right account in any region. On 13 December 2026 (Exponentia, production) a second
terminal opened for Digio's UI had the keys but not the region, and the four values of step 5 went to
`us-east-1`. The sign: listing the service's folder shows some of its values and not others.

Check: `aws configure list | grep region` must say `ap-south-1` (type `env`). To move values saved in the wrong
region (no value is printed; each line must end in `1`):
```bash
P=/ckyc/$STACK/$SVC
for n in digio_admin_username digio_admin_password api_client_id api_client_secret; do   # the names that landed there
  t=$(aws ssm get-parameter --region us-east-1 --name $P/$n --query Parameter.Type --output text) &&
  v=$(aws ssm get-parameter --region us-east-1 --with-decryption --name $P/$n --query Parameter.Value --output text) &&
  echo "$n $(aws ssm put-parameter --region ap-south-1 --type $t --name $P/$n --value "$v" --query Version --output text)"
  unset v
done
```
Then compare each pair by hash (both regions, `--with-decryption ... | sha256sum`), and only when all match delete
the stray copies: `aws ssm delete-parameters --region us-east-1 --names $P/...`.
`aws ssm get-parameters-by-path --region us-east-1 --path /ckyc/ --recursive` must then print nothing.

**Saving a value.** `read -rs` asks for the value without showing it, so it isn't kept in the shell history.
Paste the value, then press Enter:
```bash
read -rs SECRET && aws ssm put-parameter --type SecureString --name /ckyc/staging/<service>/api_client_secret --value "$SECRET"; unset SECRET
```
It prints `{"Version": 1, "Tier": "Standard"}`. To change a value that is already saved, add `--overwrite` (the
version goes up). To check a saved value against one you have without showing either, compare hashes, and remember
that `--output text` adds a newline: `aws ssm get-parameter ... --output text | tr -d '\n' | sha256sum`.

**Reading a value back**, for example to type it into the CapHive Admin form:
```bash
aws ssm get-parameter --with-decryption --name /ckyc/staging/<service>/api_client_secret --query Parameter.Value --output text
```

**Listing what a fund has:**
```bash
aws ssm get-parameters-by-path --path /ckyc/staging/<service>/ --query "Parameters[].Name" --output text
```

**Secrets** never go into email, chat, tickets or files: only into SSM or the CapHive Admin form.

A fund's **private key** stays on our CKYC hosts. The one exception is the encrypted backup in IRM (step 2.6).

---

## Testbed and live

CERSAI runs two separate environments, and the fund is registered on each separately.

| | Testbed (UAT) | Live |
|---|---|---|
| What it is | CERSAI's test copy of the registry | The real CKYC registry |
| Registration | Separate, quick, no documents; uses the live registration's 6-digit reference | The full FI registration with documents |
| Portal logins | Testbed logins | Live logins |
| FI code, region, branch | The fund's **testbed** codes: a separate registration, different from live | The fund's live codes |
| Records | Test records the fund itself uploaded on the testbed, or new ones it registers there | Real investors' records |
| OTP | Per CERSAI's test sheet | Sent to the investor's real phone |
| Cost | Free | Every download is charged |
| Certificate and IP | Uploaded on the **testbed** portal | Uploaded on the **live** portal, separately (the same certificate) |
| Digio `digio-env` | `UAT` | `PROD` |
| CapHive connection environment | UAT (staging only, `CKYC_ALLOW_UAT=1`) | Live |

## Three rounds per fund

Do steps 2 to 6 below once for each round, in this order. Step 1 is done once.

| | Round 1: testbed on staging | Round 2: live on staging | Round 3: live on production |
|---|---|---|---|
| Why | Prove the setup with no cost and no real data | Prove the live registration, key and whitelist before production | Go live |
| CERSAI environment | Testbed | Live | Live |
| CKYC host | Staging `i-0ff8246a92bd61b80` | Staging `i-0ff8246a92bd61b80` | Production `i-0df38ef157ffca0ac` |
| Private IP (CapHive calls this) | `10.0.1.236` | `10.0.1.236` | `10.0.1.85` |
| **Public IP (CERSAI whitelists this)** | **`15.252.207.43`** | **`15.252.207.43`** | **`13.205.124.121`** |
| Key | **The fund's key**, made on staging | The same key | The same key, restored on production |
| Certificate upload | Testbed portal, staging IP | The same `.cer` on the live portal, **both** IPs at once | None (done in round 2) |
| Fund's service on the host | `ckyc-<code>_uat`, `digio-env` UAT | `ckyc-<code>`, `digio-env` PROD | `ckyc-<code>`, `digio-env` PROD |
| CapHive entity | One staging test entity for the fund | **The same** staging entity | The fund's real entity |
| Connection environment | UAT | Live | Live |

**Round 2 needs care: it brings real data and real charges onto staging.**
- **Who you test with:** only CapHive staff who agree to it, using their own PAN and phone. Never a real investor.
- **Afterwards:** delete the KYC data you fetched from staging.
- **The key:** it is used on two hosts, so it reaches production through the encrypted backup (step 2.6).
- **Once round 3 works:**
  - stop staging's live service (`ckyc-<code>`)
  - the fund removes `15.252.207.43` from its live whitelist (maker, then checker)
  - if the fund will want testbed testing later: make a fresh testbed-only key for round 1's service (step 2),
    the fund uploads it on the testbed portal (step 3), then delete the shared key from staging
  - if not: stop round 1's service too, and delete the shared key from staging

**One staging entity for rounds 1 and 2.** An entity has one connection, so in round 2 the staging entity's
connection is switched from the testbed service to the live service (6.3). Round 1's service stays on the host, but
CapHive stops using it. To test on the testbed again, switch the connection back (Environment UAT, round 1's port
and API login) and run Test connection.

**Why one key for all three rounds:**
- There is one key, one fingerprint and one expiry date per fund, and the fund has one FI code.
- On the live portal, the fund uploads the certificate and both IPs in one maker/checker approval.
- CERSAI checks the live key from the very first live call, before production.

The price: the key used for live is also used for testbed testing on staging, until the clean-up above.

**Why all funds share one IP per stack:** each stack has one CKYC host with one fixed public IP (an Elastic IP).
Every fund's service runs on that host, so all their calls to CERSAI leave from that IP. Each fund whitelists the
same IP under its own registration. This is one of the things we will ask Digio to confirm ("To ask Digio", at
the end of this page).

---

## Line by line: one round, start to finish

Every line in order, for one fund and one round. The numbered steps further down explain each line; this list is
for doing it. Written for round 1 (testbed on staging); the lines marked **R2** or **R3** change in the later
rounds. Nothing here waits on Digio except the inputs in lines 13 and 14.

**Names used below.** Set them in every shell, laptop and host:
```bash
CODE=<code>          # the fund's short name, e.g. acme
SVC=${CODE}_uat      # R2 and R3: SVC=$CODE (letters, digits and _ only: no -)
PORT=1431            # a free port on that host; the UI is on PORT+2800
DENV=UAT             # Digio's environment; R2 and R3: DENV=PROD
MODE=uat             # for provision_fund.sh and SSM names; R2 and R3: MODE=live
```

For **Exponentia** (production entity 8022 "Xponentia Capital"), the first fund:

| Round | `CODE` | `SVC` | `PORT` (UI on `PORT+2800`) | `DENV` | `MODE` |
|---|---|---|---|---|---|
| 1: testbed on staging | `exponentia` | `exponentia_uat` | `1432` (4232) | `UAT` | `uat` |
| 2: live on staging | `exponentia` | `exponentia` | `1433` (4233) | `PROD` | `live` |
| 3: live on production | `exponentia` | `exponentia` | `1431` (4231) | `PROD` | `live` |

**Exponentia has its own CKYC host on each stack**, not the shared one in the rounds table above. It was made with
`bin/rails ckyc:host:create CLIENT=exponentia ENV_NAME=<stack>.in` (IRM `lib/tasks/ckyc.rake`), and what it made is
recorded in `config/ckyc/exponentia/hosts.yml`:

| Stack | Instance | Private IP (`CKYC`) | Public IP (CERSAI whitelists) |
|---|---|---|---|
| Staging (rounds 1 and 2) | `i-0be8ba05ad363ae29` | `10.0.1.162` | **`43.204.198.206`** |
| Production (round 3) | `i-00dfbe6dbf8cb63a9` (made 13 December 2026) | `10.0.1.111` | **`13.207.139.133`** |

The staging host was set up on 8 December 2026: Docker, the data disk at `/opt/ckyc`, both pinned images pulled,
`provision_fund.sh` and Digio's 1.0 SQL (`/opt/ckyc/digio-sql-v4.1`, V1 fixed) copied, backup and health jobs
installed. So lines 3 to 5 and line 18's SQL copy are already done for it. Its ports are all free.
The production host was made on 13 December 2026 and needed all of that (line 6a).

**Exponentia skipped round 2.** There was no live round from staging, so the live portal gets only the production
IP, `13.207.139.133`, in round 3. For Exponentia, line 11 in round 3 sends the `.cer` with that IP for the live
portal (`config/ckyc/exponentia/cersai_instructions.md`), and the round 2 clean-up in "Three rounds per fund" doesn't
apply.

**Where each line runs.** Every line starts with one of these:

| Tag | Where | How you get there |
|---|---|---|
| **[Laptop]** | Your machine, in `~/work/IRM`, in the terminal set up in line 2 | Runs `aws`, `bin/rails`, `ssh`/`scp` |
| **[CKYC host]** | The fund's CKYC EC2 (Exponentia's own host; `$CKYC` is its private IP) | `ssh -J ubuntu@$APP ubuntu@$CKYC` from the laptop |
| **[CKYC host › Docker]** | A container on the CKYC host: Java's `keytool` (lines 7, 9) or Digio's service (lines 24, 25) | Started by the command, on the CKYC host |
| **[Browser]** | Digio's UI (lines 26 to 28) or CapHive's Admin (lines 30 to 34) | Your browser |
| **[Fund]** | The fund's admins, on CERSAI's portal | Not us |

The app server (`$APP`) is only the SSH jump to the CKYC host: nothing is run on it. The CKYC host has no public
SSH; its security group lets in only the app servers.

**Before you start**
1. **[Fund]** The fund has done step 1: FI code, region and branch codes, two admins each with a Class 3 DSC, and its
   testbed login (R2 and R3: its live login).
2. **[Laptop]** Set up the terminal. Every later command uses what this sets: the AWS login for the stack (read from
   IRM's Rails credentials, never printed), the app server you jump through (`APP`), the CKYC server's private IP
   (`CKYC`) and the SSH key. Use a fresh terminal for each round. Staging (rounds 1 and 2):
   ```bash
   cd ~/work/IRM
   export STACK=staging AWS_REGION=ap-south-1 AWS_DEFAULT_REGION=ap-south-1
   unset AWS_PROFILE AWS_SESSION_TOKEN
   eval "$(bundle exec ruby -rshellwords -ractive_support -ractive_support/encrypted_configuration -e '
     c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/staging.in.yml.enc",
           key_path: "config/credentials/staging.in.key", env_key: "NONE", raise_if_missing_key: true).config
     puts "export AWS_ACCESS_KEY_ID=#{c[:AWS_ACCESS_KEY_ID].to_s.shellescape} AWS_SECRET_ACCESS_KEY=#{c[:AWS_SECRET_ACCESS_KEY].to_s.shellescape}"')"
   aws sts get-caller-identity --query Account --output text   # must print 174852986003
   export APP=52.66.163.132 CKYC=10.0.1.162   # Exponentia's own host; the shared host is 10.0.1.236
   ssh-add ~/.ssh/altxdev.pem
   ssh ubuntu@$APP hostname                                     # must answer
   ```
   Production (round 3, live):
   ```bash
   cd ~/work/IRM
   export STACK=production AWS_REGION=ap-south-1 AWS_DEFAULT_REGION=ap-south-1
   unset AWS_PROFILE AWS_SESSION_TOKEN
   eval "$(bundle exec ruby -rshellwords -ractive_support -ractive_support/encrypted_configuration -e '
     c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/production.in.yml.enc",
           key_path: "config/credentials/production.in.key", env_key: "NONE", raise_if_missing_key: true).config
     puts "export AWS_ACCESS_KEY_ID=#{c[:AWS_ACCESS_KEY_ID].to_s.shellescape} AWS_SECRET_ACCESS_KEY=#{c[:AWS_SECRET_ACCESS_KEY].to_s.shellescape}"')"
   aws sts get-caller-identity --query Account --output text   # must print 825199636520
   export APP=15.206.165.118                                    # config/deploy/production_in.rb, primary
   ssh-add ~/.ssh/caphive2.pem
   ssh ubuntu@$APP hostname                                     # must answer
   ```
   `CKYC` is set in line 3, once the host exists. (`10.0.1.85` is the shared production host, not Exponentia's.)
   Then set the names at the top of this list (`CODE`, `SVC`, `PORT`, `DENV`, `MODE`) in the same terminal.

   **Any other terminal you open later needs this whole block again**, not only `APP` and `CKYC`: line 26's SSH
   tunnel keeps one terminal busy, and SSM commands typed in a second terminal without the `export AWS_REGION`
   line go to the wrong region ("The region", near the top). Run `aws` commands only on the laptop, never in the
   tunnel's terminal or on the CKYC host.

**The host**
3. **[Laptop]** Start it: `aws ec2 start-instances --instance-ids i-0ff8246a92bd61b80` (R3: `i-0df38ef157ffca0ac`). Wait a
   minute.
   A fund with its own host (Exponentia) on a stack where it doesn't exist yet: make it instead.
   **A host made now is for direct CKYC and KRA only** (t3.small, tinyproxy, no Docker, no data disk, no Digio images),
   so it can't run Digio's service or the Docker steps here: see [CKYC direct](ckyc_direct_infra_setup.md). The
   Docker checks below apply only to hosts made before 17 December 2026:
   ```bash
   # NEW_IP=1: this fund has no Elastic IP yet. Leave it out when it has one, so the whitelisted IP is reused
   bin/rails ckyc:host:create CLIENT=$CODE ENV_NAME=production.in CONFIRM_PRODUCTION=true NEW_IP=1            # dry run: read it
   bin/rails ckyc:host:create CLIENT=$CODE ENV_NAME=production.in CONFIRM_PRODUCTION=true NEW_IP=1 EXECUTE=1
   export CKYC=$(ruby -ryaml -e "puts YAML.load_file('config/ckyc/$CODE/hosts.yml').dig('production', 'private_ip')")
   ssh -J ubuntu@$APP ubuntu@$CKYC 'cloud-init status --wait; df -h /opt/ckyc; docker images'   # runs on the CKYC host: done, disk, 2 images
   ```

   **Production: `Permission denied (publickey)` on that SSH.** The new host trusts only the SSH key of the AWS key
   pair it was launched with, and `ckyc:host:create` uses the app server's key pair. On production that is `caphive`,
   whose private key is `~/.ssh/caphive.pem` **on the app server** (fingerprint `SHA256:Pf0ztL…`). Ops laptops have a
   different key, `~/.ssh/caphive2.pem` (`SHA256:Mq8u57…`), which the app servers also accept because it was added to
   their `authorized_keys`. So the jump to the app server works, but the CKYC host refuses the laptop. Renaming the
   laptop's file doesn't help: SSH compares the key, not the file name. Compare fingerprints with
   `ssh-keygen -lf ~/.ssh/caphive2.pem` (laptop) and `ssh ubuntu@$APP 'ssh-keygen -lf ~/.ssh/caphive.pem'`; they
   print only the public fingerprint.

   The fix, once per new host (seen on Exponentia's production host, 13 December 2026): add the laptop's **public**
   key to the CKYC host, logging in that one time with the app server's `caphive.pem`. Only the public half travels;
   no private key leaves the machine it is on.
   ```bash
   ssh-keygen -y -f ~/.ssh/caphive2.pem | ssh ubuntu@$APP 'ssh -i ~/.ssh/caphive.pem -o StrictHostKeyChecking=accept-new ubuntu@'$CKYC' "cat >> ~/.ssh/authorized_keys && echo added"'
   ```
   Then run the check above again. A host less than a minute old can also refuse a correct key, because its first
   boot hasn't installed the key yet: if the fingerprints match, wait a minute and retry instead.
4. **[Laptop]** Shared host only (a fund's own host has no alarms): alarms back on: `aws cloudwatch enable-alarm-actions --alarm-names ckyc-ap-south-1-$STACK-{backups,disk,services-down}`.
5. **[Laptop]** Its fixed IP: `aws ec2 describe-addresses --region ap-south-1 --filters Name=instance-id,Values=<instance id> --query 'Addresses[].PublicIp' --output text`.
   It must be the one in the rounds table.
6. **[Laptop → CKYC host]** Log in: `ssh -J ubuntu@$APP ubuntu@$CKYC`. On the CKYC host, `curl -s https://checkip.amazonaws.com` must print
   the same IP. If any of the three differ, stop.

6a. **[Laptop]** **A new host only** (Exponentia's production host, 13 December 2026). `host_setup.sh` gives it
   Docker, the disk and the images, but not our scripts. Before line 18, do on it what the
   [checklist](ckyc_setup_checklist.md) does once per stack:
   - 1.3, if the stack's SSM has no `/ckyc/$STACK/service_access_key_id` yet: the service user's access key
     (`aws ssm get-parameters-by-path --path /ckyc/$STACK --query 'Parameters[].Name'` shows what is there).
     Production had only `postgres_password` until 13 December 2026.
   - 1.4: `provision_fund.sh` and Digio's SQL (from the staging host's `/opt/ckyc/digio-sql-v4.1`, V1 already
     fixed: 12 files), then the backup and health jobs with `install_jobs.sh`.
   - `chmod +x` every script you copy: `scp` copies files as they are in git, without the execute bit.

**The key** (round 1 only; R2 reuses it; R3 restores it in line 12)

Never make a second key for a fund that has one: on production, restore the staging key (line 12), even when
production is set up before round 2. One key means one certificate the fund uploads on both portals, both IPs
in one approval, and one expiry and fingerprint to track. A second key would be a second certificate to upload
and approve, and a mix-up between them shows only as CERSAI refusing lookups. Exponentia's key was made on staging
on 9 December 2026; its production host got it by line 12.
7. **[Laptop]** Make the keystore password straight into SSM (2.2, step 1). Nothing is printed.
8. **[CKYC host › Docker]** Read it from SSM and make the keystore in `/opt/ckyc/$CODE/api-server/ckyc-keys/` with
   `keytool`, which runs in a throwaway Java container (2.2, step 2).
9. **[CKYC host › Docker]** Export the `.cer` with `keytool` (2.3); **[CKYC host]** check it with `openssl` (2.4).
   Write its expiry date and fingerprint in the checklist.
10. **[Laptop]** Back up the keystore (it reads it from the CKYC host over SSH) and check the hashes match (2.6,
    steps 1 and 2).
11. **[Laptop]** Copy the `.cer` off the CKYC host (2.5) and email it to the fund with the IP: R1 the staging IP for the
    testbed portal; R2 both IPs for the live portal; R3 nothing to send (if round 2 was skipped, as for Exponentia:
    the `.cer` with the production IP, for the live portal).
12. **[Laptop]** **R3 only:** restore the keystore onto the production host (2.6, "Round 3").

**The fund** (runs alongside the next lines)
13. **[Fund]** The fund uploads the `.cer` and IP on the portal: undertaking, Enable, maker, then checker (step 3). The
    checker's approval completes it (CERSAI's manual, 4.2.9); CERSAI might still have to activate it on its side,
    which might take a few days. Lines 14 to 30 don't need to wait, but the test in line 32 does.

**Inputs**
14. **[Laptop]** Images: `digiotech/digio-ckyc:digio_ckyc_v4.1.3.014` and `digiotech/digio-ckyc-ui:amd_v1.1.7` (4.1). The
    database scripts: Digio's "Axon V4 Migrations" folder ("The database schema" in 4.5). Line 18 copies it to
    the host.
15. **[Laptop]** Digio's auth key into SSM. It is `Basic ` plus base64 of our live Digio account's client id and secret, the
    pair KRA uses (`digio_credentials` in `kyc_verify.rb`; "To ask Digio", question 9). Every round uses the live
    account, the UAT round too:
    - R1 and R2 (staging): `DIGIO_CLIENT_ID_PROD` and `DIGIO_SECRET_PROD` from `staging.in` credentials
    - R3 (production): `DIGIO_CLIENT_ID` and `DIGIO_SECRET` from `production.in` credentials

    If R1's lookups fail because Digio refuses the live key against the testbed, use the sandbox pair
    (`DIGIO_CLIENT_ID` and `DIGIO_SECRET` from `staging.in`) and run this line again.
    ```bash
    cd ~/work/IRM
    export ID=DIGIO_CLIENT_ID_PROD SEC=DIGIO_SECRET_PROD CREDS=staging.in   # R3: ID=DIGIO_CLIENT_ID SEC=DIGIO_SECRET CREDS=production.in
    KEY=$(bundle exec ruby -rbase64 -ractive_support -ractive_support/encrypted_configuration -e '
      c = ActiveSupport::EncryptedConfiguration.new(config_path: "config/credentials/#{ENV["CREDS"]}.yml.enc",
            key_path: "config/credentials/#{ENV["CREDS"]}.key", env_key: "NONE", raise_if_missing_key: true).config
      print "Basic " + Base64.strict_encode64("#{c[ENV["ID"].to_sym]}:#{c[ENV["SEC"].to_sym]}")') \
      && aws ssm put-parameter --type SecureString --overwrite --name /ckyc/$STACK/$SVC/digio_auth_key --value "$KEY"
    unset KEY
    ```
    Nothing is printed.
16. **[Laptop]** Copy the kit to the CKYC host: `ssh -J ubuntu@$APP ubuntu@$CKYC "mkdir -p /opt/ckyc/$SVC/setup"`, then
    `scp -J ubuntu@$APP docs/operations/ckyc_1_3_digio/config-setup.sh ubuntu@$CKYC:/opt/ckyc/$SVC/setup/`
    (from `~/work/IRM`), then `ssh -J ubuntu@$APP ubuntu@$CKYC "chmod +x /opt/ckyc/$SVC/setup/config-setup.sh"`.
    Git keeps the script without the execute bit, so without the `chmod` line 20 stops at once with
    `Permission denied` (exit 126; seen on production, 13 December 2026).
17. **[Laptop]** Copy CERSAI's certificate: `scp -J ubuntu@$APP docs/operations/ckyc_1_3_digio/Cersai_pub_uat.cer ubuntu@$CKYC:/opt/ckyc/$SVC/setup/cersai_public.cer`
    (R2 and R3: `Cersai_pub_prod.cer`). **[CKYC host]** Its fingerprint must match the one in 4.3.

**The fund's service**
18. **[Laptop]** The database password into SSM (the host may only read SSM):
    `aws ssm put-parameter --type SecureString --name /ckyc/$STACK/$SVC/db_password --value "$(openssl rand -hex 24)"`.
    **[CKYC host]** `cd /opt/ckyc && STACK=$STACK AWS_REGION=ap-south-1 ADMIN_HOST=<public IP> ./provision_fund.sh $SVC $MODE $PORT`.
    It creates the 1.0 database and loads the 12 SQL files (4.2), the queue, and prints the answers. It says
    `tables: 33`. `ADMIN_HOST` is for line 26's HTTP access; leave it out to use the SSH tunnel.
    It skips the database because it exists. Keep its output on screen.
19. **[CKYC host]** Round 1 only: copy the keystore into the round's folder (4.3):
    `mkdir -p /opt/ckyc/$SVC/api-server && cp -rp /opt/ckyc/$CODE/api-server/ckyc-keys /opt/ckyc/$SVC/api-server/`.
20. **[CKYC host]** `cd /opt/ckyc/$SVC/setup && ./config-setup.sh`. Answer as in the 4.3 table. In short: the two image tags;
    environment `$DENV`; the FI code, branch and region codes; the maker user ID and a blank checker ID; the
    database and storage values line 18 printed; the auth key (read it from SSM, line 15); keys **`path`**, the
    keystore from line 7 or 19 with its password from SSM; `public_key.cer` is `cersai_public.cer`; JWT keys
    `generate`.
21. **[CKYC host]** `chmod 600 .ckyc-deploy-config.json`. It holds every password in plain text.
22. **[CKYC host]** Unzip `deployment-output/digio-ckyc-api-server.zip` into `/opt/ckyc/$SVC/api-server/` (4.4). Ignore the SFTP
    zip and the script's "Next Steps". Then `sha256sum /opt/ckyc/$SVC/api-server/ckyc-keys/*`: `private_key.jks` and the fund's
    `.cer` must still have the backup's hashes (`bin/rails ckyc:keys:show`; Exponentia `25acdc67…` and
    `a68b97f0…`). A different `private_key.jks` means the script made a new key (keys answered `generate`):
    restore the backup before going on.
23. **[CKYC host]** Go through 4.5: database host, storage folder, UI port `PORT+2800:80`, time zone, keystore volume, and run
    Digio's SQL with the `IF NOT EXISTS` fix.
24. **[CKYC host › Docker]** Start it (Digio's containers, compose project `ckyc-$SVC`): run line 18's `provision_fund.sh` command again with the same arguments.
25. **[CKYC host]** Check it: `curl -s http://localhost:$PORT/digio-ckyc/actuator/health` must say `"status":"UP"`. If not:
    `docker compose -p ckyc-$SVC ps` and `docker compose -p ckyc-$SVC logs`.

**Digio's UI** (step 5)
26. **[Laptop]** Open Digio's UI, one of two ways:
    - **Over HTTP, from your IP only** (if line 18 had `ADMIN_HOST`): `bin/rails ckyc:host:admin_open CLIENT=$CODE
      ENV_NAME=staging.in PORT=$PORT EXECUTE=1` (laptop, `~/work/IRM`). It opens `PORT` and `PORT+2800` to your
      public IP and prints the UI's address, `http://<public IP>:<PORT+2800>/digi-ckyc/`.
    - **Through the SSH tunnel:** `ssh -J ubuntu@$APP -L $((PORT+2800)):127.0.0.1:$((PORT+2800)) -L $PORT:127.0.0.1:$PORT ubuntu@$CKYC`,
      then **[Browser]** `http://localhost:<PORT+2800>/digi-ckyc/`. The tunnel's terminal is a new one: set `APP`,
      `CKYC` and `PORT` in it first, or type the IPs and ports out. Leave it open, and use line 2's terminal for
      every `aws` command that follows.
27. **[Browser]** Set Up Institution (5.2): the fund's name, and its FI code as the institution code. Then the admin
    (5.3): a username, a CapHive ops mailbox and a new strong password. **The username is the login**, not the
    email. **[Laptop]** Save both to SSM as `/ckyc/$STACK/$SVC/digio_admin_username` and `digio_admin_password`.
28. **[Browser]** Log in as that admin. Cred Management › Add Credential › Confirm. **[Laptop]** Save the client id and secret straight to
    SSM as `/ckyc/$STACK/$SVC/api_client_id` and `/ckyc/$STACK/$SVC/api_client_secret`. The secret is shown once.
    Then list the folder (5.4, step 7): all the service's values must be there, in `ap-south-1`.
28a. **[Laptop]** If you opened it over HTTP: close it, `bin/rails ckyc:host:admin_close CLIENT=$CODE ENV_NAME=staging.in EXECUTE=1`,
    then **[CKYC host]** run line 18's `provision_fund.sh` again **without** `ADMIN_HOST`, so the UI is back on localhost.
    `bin/rails ckyc:host:show CLIENT=$CODE ENV_NAME=staging.in` must list only the web-sg rules.

**CapHive** (super user, step 6)
29. **[Laptop]** Stack settings, once per stack (6.1), in IRM's `.env.<stack>.in`, then deploy: `CKYC_VERSION` not set; `CKYC_ALLOWED_HOSTS` has the host's private IP;
    staging also `CKYC_ALLOW_UAT=1`. A new host means a new IP in `CKYC_ALLOWED_HOSTS` and a deploy: Exponentia's
    production `10.0.1.111` was added by PR #2038 (merged 13 December 2026).
30. **[Browser]** Admin › Entity settings › the round's entity: its FI code (6.2).
31. **[Browser]** Admin › CKYC connections › New (R2: Edit the same connection) (6.3): Environment UAT (R2 and R3: Live);
    Service URL `http://<host private IP>:$PORT`; the API client id and secret from line 28; paste the fund's
    `.cer` into Signing certificate.
32. **[Browser]** Once the fund's checker has approved line 13 (and CERSAI has activated it, if it has to): **Test connection**. It must say **Connected**. If not, see 6.3's list.
33. **[Browser]** Turn on Enable CKYC for the entity (R2: already on) (6.4).
34. **[Browser]** One real lookup end to end (6.5): R1 a testbed record with a mobile we can read; R2 a staff volunteer; R3 one
    agreeing investor.

**After**
35. **[Laptop]** Write in the checklist: the image tags, the port, the certificate's expiry and fingerprint, and the date.
36. **[Browser]** R2: delete the fetched KYC data from staging. After R3: the clean-up in "Three rounds per fund".
37. **[Laptop]** If the host isn't needed again soon, park it: alarm actions off, then
    `aws ec2 stop-instances --instance-ids <instance id>`.

---

## Step 1. The fund registers with CERSAI (once; takes weeks)

Most funds that already "do CKYC themselves" have done this. Ask which parts are done and skip those.

**Ask the fund for:**
- its **legal name** as registered with CERSAI (it goes into the certificate)
- its **FI code** on live and on the testbed: they differ, each is its own registration
- whether it has a **working testbed login** (see "Does the fund have a testbed login?" below)
- the **region and branch codes**, on live and on the testbed. A fund may have several; any one pair under
  that FI code works, and it must match what is set on that portal
- the names of its two **Institutional Admins**, and whether each has a **Class 3 DSC** in their own
  name. They can't log in to the portal or approve the certificate upload in step 3 without one (1.2). The DSC
  must match the admin's CKYC username.

Don't ask the fund for a Class 3 certificate up front: we start with a self-made one (step 2). Only if CERSAI
rejects it, see "If CERSAI needs a Class 3 certificate" in step 2.

**Does the fund have a testbed login?** CERSAI gives live logins only after the testbed: the fund registers on the
testbed, CERSAI emails testbed logins to its two Institutional Admins (within 24 working hours), the fund tests
and submits the checklist (Administration tab), and CKYCRR sends a sign-off email before the live logins. So:
- **A fund with live CKYC access has been through the testbed.** Its testbed account may still be stale: an admin
  who has left, a DSC that has changed, or a password that has expired.
- **To be sure, ask an Institutional Admin to log in at `https://testbed.ckycindia.in`** with their DSC, and open
  User Management › Upload Public Key. If that works, round 1 can go ahead.
- **Evidence they may have:** the testbed login email from CERSAI, and CKYCRR's testing sign-off email.
- **If the login doesn't work:** the admin resets the password or changes the DSC from the testbed login screen, or
  the fund contacts the CKYC helpdesk. A replaced admin goes through "Institution Admin Request" (User
  Management), which CERSAI approves.
- **If the fund never registered on the testbed** (it has no live access either): it starts at 1.1.

### 1.1 FI registration
1. The Nodal Officer fills in the FI registration form on the live portal
   (`https://www.ckycindia.in/admin/FIRegistrationStart.jsp`). CERSAI emails a PDF with a 6-digit reference.
2. The fund posts the signed form and its documents to CERSAI. These are:
   - the regulator licence
   - the entity's PAN and CIN
   - an authorisation letter for its two admin users
   - certified ID proof of those users
3. CERSAI approves the registration, rejects it, or puts it on hold for corrections.
4. The fund registers on the **testbed** with that 6-digit reference. Testbed logins come by email.
5. The fund does the testbed testing and submits the checklist (Administration tab). CERSAI then sends sign-off
   and the **live** logins.

### 1.2 Maker and checker logins
1. Each admin sets a password from the activation email. They need their registered 10-digit mobile for the OTP.
2. Each admin logs in with a **Class 3 DSC** that matches their CKYC username. The DSC is checked on
   every login.
3. Every change on the portal is **maker then checker**. Two people are needed at step 3.

### 1.3 Region and branch (as Institutional Admin, on each portal)
1. Go to User Management → Region Master. Enter the Region Name and Region Code, then click Save.
2. Go to User Management → Branch Master. Pick the region, enter the Branch Name and Branch Code, then click Save.

> SFTP, the "Application Integration Services" form and a second server are **not** needed. They are for
> registering and bulk-downloading KYCs. CapHive only searches and downloads with OTP.

---

## Step 2. CapHive makes the key and certificate (each round that needs a key)

DigiCKYC signs every request to CERSAI with the fund's private key (XML signature, RSA-SHA1). CERSAI checks the
signature against the certificate the fund uploads in step 3. That means:
- **Private key:** it stays in a keystore (`.jks`) on the CKYC host and is used by the fund's DigiCKYC service.
- **Certificate (`.cer`):** the public half. This is the only file the fund uploads to CERSAI.

Each fund has **one key**, made in round 1 and used in all three rounds. It is valid 365 days.

### 2.1 Start the CKYC host (both hosts are parked)
1. Start the instance: `aws ec2 start-instances --instance-ids <id>`.
2. Turn its 3 CloudWatch alarms' actions back on (they were switched off when the host was parked).
3. SSH in through an app server (see "Where commands run" in the [checklist](ckyc_setup_checklist.md)).
4. Check the host's outbound IP: `curl -s https://checkip.amazonaws.com` must print the public IP in the rounds
   table. That is the IP the fund whitelists. It is what CERSAI sees, so it is the check that counts.

   **Which IP the fund whitelists:** the host's **Elastic IP**, a fixed public IP AWS keeps for us, tagged
   `DoNotRelease`. A host without one gets a new public IP every time it is stopped and started, and the parked
   hosts are stopped often, so never whitelist anything else. To look it up without logging in to the host, use
   the stack's own AWS account (staging and production are separate):
   ```bash
   cd ~/work/IRM-Infra && pulumi stack output ckyc_host_public_ip
   # or
   aws ec2 describe-addresses --region ap-south-1 --filters Name=instance-id,Values=<instance id> \
     --query 'Addresses[].PublicIp' --output text
   ```
   If either answer differs from the rounds table, or from what `checkip` prints, stop: the fund must not
   whitelist an IP until all three agree.
5. Round 3 only: someone with production access does the production steps. Port 22 on production is opened only
   for the session and closed again afterwards.

### 2.2 Create the keystore
Round 1 only, on the staging CKYC host. The keystore lives in `/opt/ckyc/<code>/api-server/ckyc-keys/`. That is
the folder the backup (2.6) saves. Round 1's testbed service gets a copy in step 4.3.

**What goes into the certificate.** Only the fund's **legal name as registered with CERSAI**, as both the common
name (CN) and the organisation (O), and the country, `C=IN`. That is why step 1 asks for the legal name first. The
FI code, region and branch codes and the maker's user ID are not in the certificate: they are answers to Digio's
setup script (4.3). City and state are optional and were left out for Exponentia: CERSAI checks the signature, not
those fields.

**1. Laptop: make the password and put it straight into SSM**, before the key exists, so it is never typed or
shown (stack terminal from line 2):
```bash
aws ssm put-parameter --type SecureString --name /ckyc/$STACK/$CODE/keystore_password \
  --value "$(openssl rand -base64 36 | tr -d '/+=\n' | cut -c1-40)"
```

**2. Host: make the keystore.** `keytool` is Java's standard key tool, not a Digio tool. The host has Docker but no
Java, so it runs from a throwaway Java container that sees only the current folder (hence the `cd`). The password
comes from SSM into an environment variable, and `keytool` reads it with `:env`, so it is never on a command line
or in shell history:
```bash
CODE=<code>; STACK=<staging|production>
export KS_PASS=$(aws ssm get-parameter --region ap-south-1 --with-decryption \
  --name /ckyc/$STACK/$CODE/keystore_password --query Parameter.Value --output text)
keytool() { docker run --rm -u "$(id -u):$(id -g)" -e KS_PASS -v "$PWD:/w" -w /w eclipse-temurin:17-jre keytool "$@"; }

mkdir -p /opt/ckyc/$CODE/api-server/ckyc-keys && chmod 700 /opt/ckyc/$CODE/api-server/ckyc-keys
cd /opt/ckyc/$CODE/api-server
keytool -genkeypair -alias $CODE-ckyc -keyalg RSA -keysize 2048 -sigalg SHA256withRSA -validity 365 \
  -storetype JKS -keystore ckyc-keys/private_key.jks -storepass:env KS_PASS -keypass:env KS_PASS \
  -dname "CN=<fund legal name>, O=<fund legal name>, C=IN"
```

For Exponentia (9 December 2026) the subject was `CN` and `O` both the fund's legal name, then `C=IN`, and the
alias `exponentia-ckyc`. (There the password went to the host on the SSH session's standard input instead of being read
from SSM on the host; the result is the same.)

- `-storetype JKS` matters: recent `keytool` writes PKCS12 by default, even when the file is named `.jks`, and
  DigiCKYC reads JKS. Java then warns that JKS is a proprietary format; ignore it.
- `-keypass` is the same as the store password: Digio's script asks for only one.

### 2.3 Export the certificate
In the same shell:
```bash
keytool -exportcert -rfc -alias $CODE-ckyc -keystore ckyc-keys/private_key.jks -storepass:env KS_PASS \
  -file ckyc-keys/${CODE}_public_key.cer
keytool -list -keystore ckyc-keys/private_key.jks -storepass:env KS_PASS   # JKS, 1 entry, PrivateKeyEntry
chmod 600 ckyc-keys/*
unset KS_PASS
```

### 2.4 Check it
The subject must be the fund's name, and it must be valid from today for 365 days:
```bash
openssl x509 -in /opt/ckyc/$CODE/api-server/ckyc-keys/${CODE}_public_key.cer -noout -subject -dates -fingerprint -sha256
```
Note the expiry date and fingerprint in the checklist. The fingerprint lets you confirm later that the
certificate on the portal matches the keystore. Also copy the `.cer` into the repo as
`config/ckyc/<code>/<code>_public_key.cer` (it is public), with `ssh ... 'cat <path>' > config/ckyc/<code>/...`.

### 2.5 Send it to the fund
Copy `ckyc-keys/<code>_public_key.cer` off the host (`scp` through the app server). Send **only that file** and the IPs to the fund. They are not secrets, so email is fine.
- Round 1: the `.cer` and `15.252.207.43`, for the testbed portal.
- Round 2: the same `.cer` and both IPs, `15.252.207.43` and `13.205.124.121`, for the live portal.

### 2.6 Back up the key

**Why:** the keystore exists only on the CKYC host's disk. If that disk is lost, we need a new key. The fund then
has to upload and approve it again on both portals (CERSAI might also have to activate it), and the fund's CKYC is
down until it is.

**How it is kept:** the same way as 2.0's keys. `bin/rails ckyc:keys:backup` reads the `ckyc-keys` folder as a tar
stream over SSH, encrypts it with the stack's credentials key (`config/credentials/<stack>.in.key`, the key that
also opens that stack's Rails credentials), and writes `config/ckyc_keys/<stack>.in/<code>.yml.enc` in the IRM
repo. That file is committed. Nothing secret is printed: only file names, sizes and short fingerprints. The
keystore password is not in the backup; it is in SSM (2.2).

**Who can do it:** someone whose laptop has that stack's credentials key and SSH access to the CKYC host (see
"Where commands run" in the [checklist](ckyc_setup_checklist.md); it sets `STACK`, `APP` and `CKYC`).

**When:** after 2.2–2.4 in round 1, and again whenever the key changes (renewal, or the testbed-only key in the
clean-up).

1. Back up, from the laptop, with staging's settings:
   ```bash
   cd ~/work/IRM
   ssh -J ubuntu@$APP ubuntu@$CKYC 'tar -C /opt/ckyc/<code>/api-server -cf - ckyc-keys' \
     | SOURCE="$CKYC /opt/ckyc/<code>/api-server" ENV_NAME=staging.in FUND=<code> bin/rails ckyc:keys:backup
   ```
   It refuses a tar without `ckyc-keys/private_key.jks`, and any file other than keystores, certificates and
   Digio's settings file.
2. Check the backup matches the host. The first 16 characters of each hash must match what step 1 printed:
   ```bash
   ssh -J ubuntu@$APP ubuntu@$CKYC 'cd /opt/ckyc/<code>/api-server && sha256sum ckyc-keys/* | cut -c1-16'
   ENV_NAME=staging.in FUND=<code> bin/rails ckyc:keys:show      # what the backup holds, any time later
   ```
3. Commit it:
   ```bash
   git add config/ckyc_keys/staging.in/<code>.yml.enc
   git commit -m "CKYC key backup: staging <code>" && git push
   ```

**Round 3: moving the key to production.** Staging's backup only opens with staging's key, so it is copied into a
production backup first. This needs both `staging.in.key` and `production.in.key` on the laptop, so someone with
production access does it.
1. Copy the backup into a production backup, and commit it:
   ```bash
   cd ~/work/IRM
   ENV_NAME=staging.in FUND=<code> bin/rails ckyc:keys:restore \
     | SOURCE="copied from staging.in" ENV_NAME=production.in FUND=<code> bin/rails ckyc:keys:backup
   git add config/ckyc_keys/production.in/<code>.yml.enc
   git commit -m "CKYC key backup: production <code>" && git push
   ```
2. With production's `APP` and `CKYC` set, put the keystore on the production host:
   ```bash
   ENV_NAME=production.in FUND=<code> bin/rails ckyc:keys:restore \
     | ssh -J ubuntu@$APP ubuntu@$CKYC 'mkdir -p /opt/ckyc/<code>/api-server && tar -C /opt/ckyc/<code>/api-server -xpf -'
   ```
   The restored files are readable by `ubuntu` only. Check the hashes as in step 2, on the production host.

**Restoring after a lost disk** is the same command as step 2 above, with that stack's `ENV_NAME`, `APP` and
`CKYC`. Then start the fund's service again (4.6).

### 2.7 Expiry alert

CapHive emails ops 30 days before the certificate expires, once the `.cer` is on the fund's connection (6.3).
See "Expiry alerts" near the end.

### If CERSAI needs a Class 3 certificate

> **Not needed unless CERSAI refuses the self-signed certificate (13 December 2026).** CERSAI's manual says, on the
> API's own Upload Public Key page (4.2.9, step 3): "A valid Class II or III certificate must be uploaded". Digio
> reads that as being about portal logins, not the key that signs API requests, and says a self-signed certificate
> should work ("To ask Digio", question 1). That is Digio's reading; neither CERSAI nor a working lookup has
> confirmed it yet. So we start self-signed, and everything in this section, the HSM included, applies only if
> CERSAI refuses it. Once the testbed and live lookups pass with it, delete this section and its sub-sections.
> The admins' own Class 3 DSCs for logging in to CERSAI's portal (1.2) are required either way.


**Self-made or CA-issued.** The certificate `keytool` makes in 2.2 is **self-signed**: CapHive vouches for it, not
a Certifying Authority (CA), so it has no class at all. A class is the label a licensed Indian CA gives a
certificate (a DSC) after checking who holds it. India's CA regulator (CCA) stopped issuing Class 2 in 2021, so
any DSC bought now is Class 3.

What the sources say:
- **CERSAI asks for Class 2 or 3.** CERSAI's User Manual 1.12.3, section 4.2.9 Upload Public Key (pages 41-42; we
  have these two pages as `ckyc_1_3_digio/cersai_user_manual_4.2.9_upload_public_key.pdf`): "the institutional admins are required to upload the public key
  of their digital signature", and "A valid Class II or III certificate must be uploaded".
- **Digio's own key guide makes a self-signed one.** Digio's "Key Generation Guide" (the Drive link in Phase 3,
  step 5; we have it as `ckyc_1_3_digio/generating_keystore.md`) makes an RSA 2048 key with `openssl`, signs its own certificate
  for 365 days (`openssl x509 -req -days 365 ... -signkey private.key`), and converts it into a `.jks` with
  `keytool`. It ends: "public_certificate.cer needs to be uploaded at CKYC Portal".
- **Digio's setup script can make one too.** `config-setup.sh`, in its default `generate` mode, makes a
  self-signed key with `keytool -genkeypair`, valid **1,825 days**, not 365. We don't use that mode (4.3).
- **Against:** Digio's CKYC 2.0 feature list says "Class III DSC-based signing for API requests".

Our 2.2 makes the same thing as Digio's guide (a self-signed RSA 2048 certificate for 365 days in a `.jks`), in
one `keytool` step instead of `openssl` and a conversion.

**Digio's answer (8 December 2026):** a self-signed certificate should work; in Digio's reading, CERSAI's Class II
or III wording is about portal logins, not API encryption ("To ask Digio", question 1). CERSAI hasn't said so.

**Our plan: self-signed first.** We follow Digio's key guide: every fund starts with the self-made certificate of 2.2,
and the fund's first upload shows whether CERSAI accepts it. A refusal can show in three places:
- **the upload itself** (step 3): the portal rejects the `.cer` as not a Class II or III certificate
- **activation**: if CERSAI has to activate the registration on its side, it might refuse there
- **the first lookup** (Test connection, 6.3): a certificate or signature error although the upload was approved

Only then do we ask the fund for a Class 3 certificate and use this section. A new certificate needs no CapHive
deploy: it is a new keystore on the CKYC host, its backup, the fund's upload, and the connection's Signing
certificate. (Test Bank's certificates on staging don't answer this: they were CKYC 2.0's, a different upload.)

**What the fund is likely to have.** Every fund registered with CERSAI has Class 3 DSCs: its Institutional Admins
need one to log in to the CKYC portal (1.2), and its directors usually have one for company filings. Almost all of
them sit on a **USB token**, a small device whose private key can't be copied off it. A DSC on a token is no use
to us: the fund's DigiCKYC service on our host has to sign every request with the key, unattended, and our host has
no USB port. What we need is a Class 3 certificate in the fund's name issued as a **file** (`.pfx` or `.p12`) for
a server. CAs sell these as "document signer" certificates. Few funds will already have one. Expect most to buy one.

**What to ask the fund**, only once CERSAI has rejected the self-made certificate:
- Do you have a Class 3 DSC in the fund's (organisation's) name?
- Is it on a USB token, or a `.pfx` / `.p12` file?
- Who is it issued to, and when does it expire?
- Is it used for anything else, such as signing documents or filings? Whoever holds a copy of the key can sign as
  the fund. If it is used elsewhere, the fund should buy a separate one for CKYC only.

#### The fund has a file, or buys one

A token-only DSC can't be used: the fund buys a document signer certificate instead. Before it does, confirm
with the CA (eMudhra, Capricorn and others) that it issues one as a `.pfx` / `.p12` file. Some CAs now issue
document signer keys only into a hardware security module (HSM). If so, see "The CA issues the key only in an HSM"
below before going further.

The certificate replaces 2.2 (make the keystore) in round 1. Everything after it is the same: one certificate
serves all three rounds.

1. **Get the file.** The fund sends the `.pfx` file. It is protected by its password, which the fund gives
   CapHive separately, by phone. The password is a secret: it goes only into SSM ("SSM: where secrets are kept").
2. **Copy it to the staging CKYC host** through the app server (`$APP` and `$CKYC` as set in the checklist's
   "Where commands run"; the host has no public SSH). Then delete your local copy and the email attachment.
   ```bash
   scp -J ubuntu@$APP <file>.pfx ubuntu@$CKYC:/opt/ckyc/<code>/api-server/ckyc-keys/
   ```
3. **Check it** on the host. `keytool` asks for the `.pfx` password and prints what is inside:
   ```bash
   cd /opt/ckyc/<code>/api-server
   keytool -list -v -storetype PKCS12 -keystore ckyc-keys/<file>.pfx
   ```
   - **Entry type: PrivateKeyEntry.** The file holds the private key, not just the certificate. If it says
     trustedCertEntry, the fund sent only the public half: ask for the `.pfx` with the key.
   - **Owner:** the fund's name. **Issuer:** a licensed Indian CA's Class 3 issuing CA.
   - **Valid until:** in the future. Note it: it is the renewal date, usually 1 to 3 years away.
   - **Alias name:** CAs often give a long random one. Note it for the next step.
4. **Turn it into the keystore** that 2.2 would have made. A `.pfx` and a `.jks` are two file formats for the
   same thing, a private key with its certificate. DigiCKYC reads only `.jks`, so `keytool` copies the key and
   certificate from one format into the other. Nothing is generated and the key does not change, so the
   certificate stays the CA-issued one.
   ```bash
   # asks for the new keystore's password (a new strong one; put it in SSM), then the .pfx password
   keytool -importkeystore -srckeystore ckyc-keys/<file>.pfx -srcstoretype PKCS12 -srcalias <alias> \
     -destkeystore ckyc-keys/private_key.jks -deststoretype JKS -destalias <code>-ckyc
   # the key keeps the .pfx password; Digio's setup script takes one password for both, so make them the same
   keytool -keypasswd -alias <code>-ckyc -keystore ckyc-keys/private_key.jks
   keytool -list -keystore ckyc-keys/private_key.jks      # one PrivateKeyEntry, alias <code>-ckyc
   rm ckyc-keys/<file>.pfx
   ```
   The result is the same as 2.2's: `ckyc-keys/private_key.jks`, alias `<code>-ckyc`.
5. **Continue from 2.3**. The `.cer` 2.3 exports is the CA-issued
   certificate; the fund uploads it in step 3 exactly as it would a self-made one. Back up the keystore (2.6): from
   here on the backup is the only copy of the key.
6. **Renewal** follows the certificate's expiry, not 365 days: see "When a Class 3 certificate expires" below.

#### The CA issues the key only in an HSM

*Not required — confirmation pending: see the note at the top of "If CERSAI needs a Class 3 certificate".*

**What an HSM is.** A hardware security module is a small, tamper-resistant computer whose only job is to make
and use private keys:
- **Keys are made inside it and can't be taken out.** It has no command that returns a private key. Opening the
  case or tampering with it wipes the keys.
- **Programs ask it to use a key.** A program logs in, then sends a request like "sign this with the key named
  `<code>-ckyc`". The HSM signs inside the device and returns only the signature.
- **It has its own accounts.** An HSM keeps its own users, separate from any application's: an administrator (a
  "crypto officer") who creates users, and "crypto users" who make and use keys. A key can be used only by the
  crypto user who owns it.
- **It is certified.** Labs test HSMs against a US standard, FIPS 140. CAs that insist on an HSM usually ask for
  FIPS 140-2 Level 3 or better. Ask the CA which rule it follows.

A USB token is a tiny HSM of the same kind, which is why its key can't be copied either. **AWS CloudHSM** rents you
a dedicated HSM in an AWS data centre and plugs it into your VPC, so it gets a private IP in your subnet like any
server. AWS runs the hardware but has no account on it: only we can use or see the keys.

**Why it matters to us.** DigiCKYC, as Digio's guide sets it up, reads the key from a `.jks` file on our host. With
an HSM there is no file: DigiCKYC would have to send every request to the HSM to be signed. Whether it can is
Digio's call ("To ask Digio", question 1). **Don't buy an HSM or an HSM-bound certificate until Digio says yes.**

**How it would work for us.** Only where the fund's key sits changes. CapHive, DigiCKYC, our IP and CERSAI work as
they do now.

```
  CapHive app                CKYC host (EC2)                        CloudHSM (same VPC)
  -----------                ---------------                        -------------------
  lookup  ------------->  fund's DigiCKYC service
                          builds the request XML
                          "sign this"  ---- CloudHSM client ---->  finds the key "<code>-ckyc"
                                                                    signs inside the HSM
                          signature  <------------------------------ returns only the signature
                          adds it, sends from
                          the Elastic IP  ----------------------->  CERSAI
                                                                    checks the signature
                                                                    against the fund's .cer
```

1. A CapHive user starts a CKYC lookup. CapHive calls the fund's DigiCKYC service on the CKYC host, as now.
2. DigiCKYC builds the request to CERSAI. Before sending it, it needs it signed with the fund's key.
3. DigiCKYC is a Java program, and Java lets a program swap where its keys come from without changing its code.
   Today DigiCKYC's settings say "keystore type JKS, file `private_key.jks`". With an HSM they would say "keystore
   type CloudHSM", and AWS's CloudHSM library (a `.jar`, plus its settings file) would sit inside DigiCKYC's
   container. When DigiCKYC asks Java to sign, that library sends the request over the VPC to the HSM's private IP.
   Nothing outside DigiCKYC's own process is involved. Whether DigiCKYC lets us set the keystore type, or Digio
   has to build an image with the library in it, is Digio question 1.
   - To use the key, the library must log in to the HSM as a crypto user. That is an account **on the HSM**, not a
     CapHive app user: we create one, such as `ckyc-signer`, when we set up the cluster.
   - Its password is created at that moment and goes straight into SSM (`/ckyc/<stack>/hsm_password`), like the
     other secrets on this page. When the fund's service starts, the host reads it from SSM and hands it to the
     container, the same way the keystore password is handled today. It is never written into a file in the repo.
4. The HSM finds the fund's key by its label (`<code>-ckyc`), signs inside the device, and returns only the
   signature. The key never leaves the HSM, so nothing on the host, in a backup or in a log can leak it.
5. DigiCKYC adds the signature and sends the request to CERSAI from our Elastic IP, as now. CERSAI checks the
   signature against the `.cer` the fund uploaded, exactly as it would for a key in a `.jks`.
6. If CERSAI encrypts any reply to the fund's key, decrypting it goes through the HSM the same way.

Every fund's key sits in the same HSM cluster under its own label. Each fund's DigiCKYC service is set to use only
its own label. If the HSM can't be reached, every lookup fails, as it would if the keystore went missing.

**What it would take**, if Digio says yes:
- **An HSM that our host can reach.** On AWS this is **CloudHSM**, created in the same VPC as the CKYC host. It is
  FIPS-certified at the level the CA needs. One cluster can hold every fund's key. It is billed by the hour for
  each HSM, roughly US$1,000 to 1,500 a month for one (check AWS's current ap-south-1 price), and AWS recommends
  two for availability. Staging and production each need their own, since they are separate AWS accounts.
- **The key made inside it.** CapHive makes the fund's key pair in the HSM and a certificate signing request (CSR)
  from it. The fund sends the CSR to its CA and buys the certificate against it. The CA may ask for proof that the
  key was made in the HSM (an attestation, or an auditor's report).
- **DigiCKYC set up to use it.** This means a CloudHSM client on the host and DigiCKYC configured to sign through
  it, as Digio directs, instead of 2.2 and 4.3's keystore settings.
- **A different backup and renewal.** There is no keystore file, so `ckyc:keys:backup` (2.6) doesn't apply: the
  key is kept by CloudHSM's own backups. Renewal makes a new key and CSR in the HSM. The expiry alert still works:
  paste the CA's `.cer` into the connection's Signing certificate (6.3).

The certificate the fund uploads in step 3 is still just the `.cer`, and one certificate still serves all three
rounds, provided both hosts can reach the HSM that holds the key. Staging and production can't share one, so with
an HSM the fund needs one certificate on staging (rounds 1 and 2) and another on production (round 3). Ask Digio
whether the live portal takes two public keys for one FI at once; if not, round 3 replaces round 2's key and
staging stops working on live.

#### When a Class 3 certificate expires

*Not required — confirmation pending: only for a CA-issued certificate (see the note above).*

A CA-issued certificate runs 1 to 3 years, whatever length the fund bought, not the 365 days of a self-made one.
When it expires, CERSAI refuses every lookup for the fund, exactly as with a self-made one. Renewing a DSC means
**a new certificate and, normally, a new key**, so the fund has to upload it on CERSAI again.

**The alert.** Once the CA's `.cer` is in the connection's **Signing certificate** (6.3), CapHive's nightly check
reads its real expiry date. It emails CapHive support once, 30 days before ("Expiry alerts"). Buying from a CA
takes a few days, and CERSAI might take several more to activate the new key, so 30 days is tight: also put a calendar reminder
for 60 days before when the certificate is installed.

**The renewal**, starting at 60 days:
1. **The fund renews with its CA.**
   - File: the CA issues a new `.pfx`. Bring it in and convert it as in "The fund has a file, or buys one", steps 1
     to 4, but into a **new** keystore file (`private_key_<yyyy>.jks`), so the running service keeps working.
   - HSM: CapHive makes a new key pair (`<code>-ckyc-<yyyy>`) and a CSR in the HSM; the fund buys the renewal
     against that CSR. The old key stays in the HSM until the switch.
2. **Back up** the new keystore (2.6). With an HSM, CloudHSM's backups cover the new key.
3. **The fund uploads the new `.cer`** on the live portal (and the testbed, if it is still used), maker then
   checker (step 3). The IPs don't change.
4. **Switch on approval.** The day the checker approves (or CERSAI activates it, if it has to), point the fund's
   service at the new keystore or key label and restart it. Between that and this restart, lookups fail, unless CERSAI accepts both keys for a
   while. Ask Digio ("To ask Digio", question 6), and do the switch the same day either way.
5. **In CapHive**, paste the new `.cer` into the connection's Signing certificate, save, and click **Test
   connection**. The alert then watches the new date.
6. **Clean up** a few days later: delete the old keystore file, or the old key in the HSM.

---

## Step 3. The fund uploads the certificate and whitelists our IP (rounds 1 and 2)

Use the testbed portal in round 1 and the live portal in round 2, with the same `.cer`. Round 3 needs nothing here.

1. Log in as an Institutional Admin (the maker).
2. Go to **User Management → Upload Public Key**.
3. Tick the **undertaking** and confirm it. CERSAI forwards it to the fund's nodal officer and Institutional Admins
   (User Manual 4.2.9).
4. Click **Enable** (opt in to API access).
5. Upload the **`.cer`** that CapHive sent.
6. Enter the **public IP(s)** that CapHive sent. The portal accepts up to 20 static Indian IPs.
7. Click **Submit**. The request goes to the checker.
8. The **checker** logs in, opens the request and clicks **Approve**.
9. The fund tells CapHive it is approved. Until then CERSAI refuses every call with an IP or signature error.

Per CERSAI's manual (4.2.9), the checker's approval completes the registration: there is no separate CERSAI
approval step. CERSAI might still have to activate it on its side, which might take a few days; the first Test
connection (6.3) shows when it works. Step 4 doesn't depend on this, so it can run meanwhile.

---

## Step 4. Deploy the fund's DigiCKYC service (each round)

Digio's guide (Phase 6) says: "The client must NOT attempt to run Docker independently. Digio Support requires
Remote Desktop Access to initiate and verify the Docker setup." Nothing in the setup needs Digio's hands: the
script, the images and the SQL are all ours to run, and CapHive deployed `testbank` on staging itself. It is
Digio's support rule, not a technical need. Our plan is that CapHive runs this step and Digio checks it on a
shared-screen call, so no Digio login is ever made on our servers, production above all ("To ask Digio",
question 3). If Digio insists on access, give it on staging only, as a temporary SSH key for that session,
removed straight after.

On our host, each fund gets its own Docker Compose project for each round's service. Each has its own port (1431,
1432, ...), its own database in the host's shared Postgres, and its own storage. It does **not** use Digio's
default `/home/ubuntu/digio-ckyc` and ports 1423/4200: those would collide between funds.

### 4.1 Get Digio's kit
From Digio, through a secure channel:
- the setup script `config-setup.sh`
- the field guide for its questions
- the SQL migration folder
- the image names (on our x86_64 hosts). Use the newest on the v4.1.3 line, the one Digio's v1.3 document is for.
  As of 7 December 2026 that is:
  - `digiotech/digio-ckyc:digio_ckyc_v4.1.3.014` (3 December 2026)
  - `digiotech/digio-ckyc-ui:amd_v1.1.7` (16 October 2026)

  **Always pin an exact tag, never `:latest`.** Digio publishes no `latest` tag, so `:latest` fails to pull.
  Even if it existed, a restart or a new fund could silently pull a different version from the one we tested,
  funds on one host could end up on different versions, and there would be no known version to go back to. Write
  the tag used for each fund in the checklist.

  To see what is newest (public Docker Hub, no login needed):
  ```bash
  curl -s "https://hub.docker.com/v2/repositories/digiotech/digio-ckyc/tags?page_size=20&ordering=last_updated" | jq -r '.results[].name'
  curl -s "https://hub.docker.com/v2/repositories/digiotech/digio-ckyc-ui/tags?page_size=20&ordering=last_updated" | jq -r '.results[].name'
  ```
  Tags with `arm` are for ARM hosts; ours are x86_64. `test_...` tags are not releases. The `v4.2...` images and
  UI `v2.x` are for CKYC 2.0, which we don't use: ignore them.

### 4.2 Create the database, storage and port

**The script.** IRM-Infra's `ckyc/provision_fund.sh` (on `master`; pull first, a local `master` may be behind) is
copied to `/opt/ckyc/` on each CKYC host (see the [checklist](ckyc_setup_checklist.md), 1.4). It is run on the
host as `STACK=<stack> AWS_REGION=ap-south-1 ./provision_fund.sh <service> <uat|live> <port>` and does, skipping
whatever already exists:
1. starts the shared Postgres container `ckyc-postgres` (PostgreSQL 16), once per host
2. if the database `ckyc_<service>` doesn't exist: creates it and its role, with the password from SSM
   `/ckyc/<stack>/<service>/db_password`, and loads Digio's **CKYC 2.0** SQL
3. sets CERSAI's **2.0** address in `ckyc_config` (a row the 1.0 SQL doesn't have, so on a 1.0 database this
   changes nothing)
4. creates the SQS queue `ckyc-<stack>-<service>`
5. prints the answers for Digio's setup script
6. once Digio's files are unzipped in `/opt/ckyc/<service>/api-server`, starts the containers as compose project
   `ckyc-<service>`: the API on `<port>`, the UI on `127.0.0.1:<port+2800>`

`<service>` may hold only lowercase letters, digits and `_` (it becomes the Postgres name), so round 1's service
is `<code>_uat`, not `<code>-uat`.

Since IRM-Infra PR #5 (merged 8 December 2026) the script sets up **1.0 by default** (`CKYC_VERSION=2` for 2.0):
step 2 loads the 12 files of the 1.0 SQL below, step 3 is skipped, and step 5 prints the answers for
`config-setup.sh`. It needs the database password in SSM first (below, step 2) and stops with that command if it
is missing. The steps below are what it does, kept for checking and for doing it by hand.

#### Create the 1.0 database (what the script does)

**On the laptop** (stack shell from "Where commands run" in the checklist; `SVC` as in the line-by-line list):
1. Copy Digio's SQL folder ("Axon V4 Migrations", see "The database schema" in 4.5) to the host. Once per host:
   ```bash
   scp -J ubuntu@$APP -r docs/operations/ckyc_1_3_digio/axon_v4_migrations/. ubuntu@$CKYC:/opt/ckyc/digio-sql-v4.1/
   ```
2. Make the database password and put it straight into SSM. Nothing is printed; hex keeps it safe to use in SQL:
   ```bash
   aws ssm put-parameter --type SecureString --name /ckyc/$STACK/$SVC/db_password --value "$(openssl rand -hex 24)"
   ```

**On the host** (`ssh -J ubuntu@$APP ubuntu@$CKYC`):

3. Set the names and a helper:
   ```bash
   SVC=<service>; STACK=<staging|production>; DB=ckyc_$SVC; SQL=/opt/ckyc/digio-sql-v4.1
   psql_admin() { docker exec -i ckyc-postgres psql -v ON_ERROR_STOP=1 -U postgres "$@"; }
   ```
4. Postgres must be running: `docker ps --filter name=ckyc-postgres --format '{{.Names}} {{.Status}}'` shows
   `ckyc-postgres Up ...`. If it doesn't, start it with the `docker run` line in `provision_fund.sh`, step 1.
5. The database must not exist yet: `psql_admin -tAc "SELECT 1 FROM pg_database WHERE datname='$DB'"` prints
   nothing. If it prints `1`, see step 11.
6. Check the copy on the host is the fixed one (fixed in the repo, see "The database schema" in 4.5):
   `grep -c 'ADD CONSTRAINT IF NOT EXISTS' $SQL/Axon_Postgress_V1.sql` must print `0`. If not, copy the folder
   again (step 1).
7. Create the role and the database:
   ```bash
   DBPASS=$(aws ssm get-parameter --region ap-south-1 --with-decryption --name /ckyc/$STACK/$SVC/db_password --query Parameter.Value --output text)
   psql_admin -c "CREATE ROLE $DB LOGIN PASSWORD '$DBPASS'"
   psql_admin -c "CREATE DATABASE $DB OWNER $DB"
   unset DBPASS
   ```
8. Load the 12 files, in this order. Any error stops it and names the file:
   ```bash
   for f in Axon_Postgress_V{1..9}.sql INDEXES.sql Validations/pincode_mapping_V1.sql Validations/Validation_V2.sql; do
     psql_admin -q -d $DB < "$SQL/$f" > /dev/null || { echo "FAILED: $f"; break; }
   done
   ```
   Notices that a table or index "already exists, skipping" are normal.
9. Give the fund's role the tables (they were created as `postgres`):
   ```bash
   psql_admin -d $DB -c "GRANT ALL ON ALL TABLES IN SCHEMA public TO $DB; GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO $DB"
   ```
10. Check it. These are the counts from the test on 7 December 2026:
    ```bash
    psql_admin -d $DB -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema='public'"   # 33
    psql_admin -d $DB -tAc "SELECT count(*) FROM pincode_mapping"                                         # 18232
    psql_admin -d $DB -tAc "SELECT count(*) FROM ckyc_field_mapping"                                      # 244
    psql_admin -d $DB -tAc "SELECT id FROM ckyc_config ORDER BY id"     # 3 probable_match_... rows, no ckyc.api.url
    ```
11. **If a step failed, or to start again:** the files run only once, so drop the database and go back to
    step 7: `psql_admin -c "DROP DATABASE $DB"` and `psql_admin -c "DROP ROLE $DB"`. Only ever for this
    fund's round, and never on a database that holds lookups you need.

**Then run the script as usual:** `cd /opt/ckyc && STACK=$STACK AWS_REGION=ap-south-1 ./provision_fund.sh $SVC <uat|live> <port>`.
It prints `exists` for the database, creates the queue and prints the answers. Read them with 4.3's table: where
they say "config-setup-2-0.sh", "RE ID / Consumer Key" or "Keys: generate", they are 2.0's.

### 4.3 Run Digio's setup script
Where the keystore must be before you run the script:
- Round 1 (`/opt/ckyc/<code>_uat/`): copy it from where 2.2 made it:
  `mkdir -p /opt/ckyc/<code>_uat/api-server && cp -rp /opt/ckyc/<code>/api-server/ckyc-keys /opt/ckyc/<code>_uat/api-server/`.
- Round 2: it is already in `/opt/ckyc/<code>/api-server/ckyc-keys/` (2.2).
- Round 3: restore it onto the production host (2.6, "Round 3").

Copy Digio's kit to `/opt/ckyc/<code>/setup`. Copy **CERSAI's public certificate** there too, as
`cersai_public.cer`:
- **What it is:** CERSAI's own certificate, which DigiCKYC uses to encrypt each request so that only CERSAI can read
  it. It is public, not a secret, and the same for every fund. The setting is `ckyc-public-key`; Digio's properties
  sheet describes it as the "path to CKYCRR public certificate used to encrypt request payload / session keys".
- **Where it comes from:** the two Drive links in Digio's properties sheet. They sit in the columns headed "UAT
  or Sandbox **Example**" and "Prod **Example**", the same columns that hold sample values such as an FI code, so
  they are not confirmed as the files to use ("To ask Digio", question 8). The file itself is genuine: a CA-issued
  certificate in CERSAI's name, which no one else could have made. What isn't known is whether it is the one
  CERSAI's API currently expects. Both downloads are the **same file**: `CN=DS CERSAI`, issued by ProDigiSign Sub CA DSC 2022, valid until **24 September 2027**,
  SHA-256 fingerprint
  `79:A1:48:FA:BF:5F:69:08:22:4F:6E:A3:2D:7B:C6:05:2C:C5:3A:8A:11:EB:54:B3:F4:0F:58:F6:33:64:FD:A2`. Check it
  before use:
  `openssl x509 -in cersai_public.cer -noout -subject -enddate -fingerprint -sha256`.
- **If it is wrong:** CERSAI can't read our requests, and the first lookup on the testbed fails.
- **When it expires:** CERSAI will issue a new one before 24 September 2027. Every fund's service then needs the new
  file in `ckyc-keys/public_key.cer` and a restart. CapHive's expiry email doesn't watch this certificate, so put a
  reminder in the ops calendar for 24 August 2027.

Then run `./config-setup.sh`. Answer with:

| Question | Answer |
|---|---|
| Images | The full `repository:tag` names from 4.1 |
| Host base path, host log path | `/opt/ckyc/<service>/api-server` and `/opt/ckyc/<service>/logs`, not Digio's `/home/ubuntu/digio-ckyc`: the compose file mounts the base path into the container as `/app` |
| FI code, branch, region | The round's portal's codes: the **testbed** codes in round 1, the **live** codes in rounds 2 and 3. A wrong code is fixed by editing `fi-code`, `branch-code`, `region-code` in `api-server/ckyc-properties.yml` (and the copies in `setup/`), the institution's code (`organization_unit.code`), then restarting the service |
| `digio-env` | `UAT` in round 1, `PROD` in rounds 2 and 3 |
| CKYC keys: `generate` or `path` | **`path`**, never the default `generate`: that makes a new key, valid 5 years, which won't match the certificate the fund uploaded |
| Path to `private_key.jks`, password, alias | `ckyc-keys/private_key.jks` and the password from step 2 (from SSM). The script reads the alias itself; check it is `<code>-ckyc` |
| Path to `public_key.cer` | **CERSAI's certificate**, `cersai_public.cer` (below), not blank. Blank makes the script export the fund's own certificate instead ("To ask Digio", question 8) |
| User ID (Maker), Checker ID | The fund's maker user ID; checker blank ("To ask Digio", question 10) |
| API Auth Key | See "To ask Digio", question 9 |
| Database | The values `provision_fund.sh` printed, **not** `localhost`. Inside the container, localhost is the container. |
| Storage | The S3 values `provision_fund.sh` printed |
| CORS allowed origin | The UI address you will open through the SSH tunnel (step 5) |

Answers are saved to `.ckyc-deploy-config.json`. Re-running the script pre-fills them.

**Running it unattended (how Exponentia's round 1 was done, 9 December 2026).** Every answer is read from
`.ckyc-deploy-config.json` when the file exists, and Enter keeps the saved answer. So: write that file on the host
with `jq`, reading the secrets from SSM there (so none passes through a laptop or a terminal), then press Enter
through every question. The script also checks for `keytool` on the `PATH`, so give it a wrapper around the Java
container that can see `/opt/ckyc`:
```bash
cd /opt/ckyc/$SVC/setup
mkdir -p bin && printf '%s\n' '#!/bin/bash' \
  'exec docker run --rm -u "$(id -u):$(id -g)" -v /opt/ckyc:/opt/ckyc -w "$PWD" eclipse-temurin:17-jre keytool "$@"' > bin/keytool
chmod +x bin/keytool
# .ckyc-deploy-config.json: one key per question (the keys are the first argument of each prompt_val /
# prompt_secret in config-setup.sh), values as in the table above; secrets with
# "$(aws ssm get-parameter --with-decryption --name ... --query Parameter.Value --output text)". Then:
chmod 600 .ckyc-deploy-config.json
yes '' | PATH="$PWD/bin:$PATH" ./config-setup.sh > config-setup.log 2>&1   # exit 141 is only `yes` being cut off
chmod 600 config-setup.log
```
The log shows the first and last four characters of each secret, so it stays on the host like the JSON file. Use
the absolute path of the keystore (`/opt/ckyc/$SVC/api-server/ckyc-keys/private_key.jks`) and of
`cersai_public.cer`. The script shows what you
type, passwords included, and saves every answer, passwords included, **in plain text** in that file. So: run it
only in the fund's own folder on the host, `chmod 600 .ckyc-deploy-config.json` straight after, and never copy the
file off the host. The passwords' real home is SSM.

### 4.4 Unzip the bundle
`config-setup.sh` only **writes files**; it starts nothing. It produces two zips in `deployment-output/`, each with
a `docker-compose.yml`, `ckyc-properties.yml`, the keys, and an `init-setup.sh`. The containers start in 4.6.

Unzip `deployment-output/digio-ckyc-api-server.zip` so that its files end up in `/opt/ckyc/<code>/api-server/`.
Ignore `digio-ckyc-sftp-server.zip`: SFTP isn't used.

The script ends by printing "Next Steps". **Don't follow them**, because they are written for one fund on its own
server:
- "Upload public_key.cer to CKYC India portal": with our answers that file is CERSAI's certificate. The fund
  uploads its own certificate from 2.3.
- "Whitelist both server IPs": we have one server per round.
- "Run docker compose up -d": 4.6 starts it under the fund's own project name and port, so funds don't collide.
- "Run ./init-setup.sh": it is hard-wired to port 1423, so on our ports it waits forever. Step 5 does the same
  thing (create the institution and its admin) in Digio's UI.

### 4.5 Check what Digio warns fails silently
Before the first start:
- **Database host:** if it is `host.docker.internal`, the API service needs
  `extra_hosts: ["host.docker.internal:host-gateway"]`.
- **Storage folder:** it must exist, or the API crashes with a misleading "storage-path is not configured" error.
- **UI port:** the UI listens on port **80** inside its container, so map `<ui port>:80`, not `4200:4200`.
- **Database tables:** see "The database schema" below.
- **Time zone:** `TZ` in the compose file is `Asia/Kolkata`.
- **Keystore:** the compose file's volumes must make `api-server/ckyc-keys/` visible to the container at the path
  given to the script (Digio's sample: `/digio-ckyc/ckyc-keys/private_key.jks`).

#### The database schema

DigiCKYC keeps its own records (requests, responses, settings) in the fund's database. CapHive never reads that
database: it gets each answer from DigiCKYC's API. So the schema only has to be one this image runs with.

**The SQL for this version** is Digio's "Axon V4 Migrations" folder (the Drive link in Digio's document). We have
it in `ckyc_1_3_digio/axon_v4_migrations/`, and it was checked on 7 December 2026 on an empty PostgreSQL 16 database, the version on our hosts:

| Order | File | What it does |
|---|---|---|
| 1 | `Axon_Postgress_V1.sql` | All the main tables |
| 2-9 | `Axon_Postgress_V2.sql` to `V9.sql` | Added tables and columns. Digio's document lists only up to V8; V9 (login lockout, a per-user billing key) is in the folder, and goes in too |
| 10 | `INDEXES.sql` | Indexes |
| 11 | `Validations/pincode_mapping_V1.sql` | 18,232 pincodes |
| 12 | `Validations/Validation_V2.sql` | 244 field checks |

- **V1 is already fixed in our copy.** As Digio ships it, its 10 `ADD CONSTRAINT IF NOT EXISTS` lines are not
  valid PostgreSQL, and V1 stops with `syntax error at or near "NOT"`. Our copy has the `IF NOT EXISTS` removed
  from those 10 lines, and nothing else changed. With that, all 12 files run with no errors. The only messages are notices that some tables and indexes already exist.
- **Only on an empty database, once.** V7 and V8 create indexes, a trigger and settings rows without
  "if not exists", so a second run fails. To start again, drop the fund's database and recreate it.
- **The result:** 33 tables. `ckyc_config` holds only three probable-match settings. There is **no CERSAI address
  row** (the 2.0 kit's SQL has one), so this version presumably takes CERSAI's address from `digio-env`. Check it
  on the first test (below).

The steps to create the database with them are in 4.2, "Create the 1.0 database". The folder goes on the host as
`/opt/ckyc/digio-sql-v4.1/`, next to the 2.0 kit's `/opt/ckyc/digio-sql/`.

**Then check it works, on the testbed in round 1:**
1. Start the service and read its log: `docker compose -p ckyc-<service> logs axon-ckyc`. A missing table or
   column shows up at start or on the first request, as `relation ... does not exist` or `column ... does not
   exist`.
2. Run one search and one download with a testbed record (6.5, round 1).
3. In the log, find the CERSAI address of those calls: it must be `testbed.ckycindia.in` in round 1 and
   `www.ckycindia.in` in rounds 2 and 3.
4. If something fails: fix it, drop and recreate the fund's database, and try again. Ask Digio only if it still
   doesn't work.

### 4.6 Start it and check its health
1. Run `provision_fund.sh` again with the same arguments. It starts the service on the port.
2. `curl -s http://localhost:<port>/digio-ckyc/actuator/health` must answer `"status":"UP"`. If it doesn't, check
   `docker compose -p <project> ps` and `logs`.
3. Don't run `init-setup.sh` (see 4.4). Create the institution and admin in step 5 instead.

---

## Step 5. Create the institution, the admin and CapHive's API login (Digio's UI, each round)

**What it is for.** After step 4 the fund's DigiCKYC service runs, but its database has no institution and no
users, so nothing can call it. This step creates the institution, an admin for Digio's UI, and the API client
(id and secret) that CapHive uses on every lookup (step 6.3). It doesn't wait for CERSAI: do it while the fund's
upload (step 3) is being approved.

**Nothing here reaches CERSAI.** The institution, the admin's email, password and phone live only in this
service's own Postgres database on our host; they are the login to Digio's UI, nothing more. What CERSAI sees on a
lookup is the FI code and maker user ID (from 4.3), the signature by the fund's key, and the host's IP.

### 5.1 Open the UI through an SSH tunnel
Digio's UI listens only on the host itself (`127.0.0.1:<PORT+2800>`), and the host takes SSH only from the app
servers, over its **private** IP: `ssh` to its Elastic IP times out, even from an app server. So tunnel from the
laptop, through an app server, to the private IP. Staging, Exponentia's round 1:
```bash
ssh-add ~/.ssh/altxdev.pem     # -J only offers keys from the agent; without this the app server says "Permission denied (publickey)"
ssh -J ubuntu@52.66.163.132 -L 4232:127.0.0.1:4232 -L 1432:127.0.0.1:1432 ubuntu@10.0.1.162
```
In general: `ssh -J ubuntu@$APP -L $((PORT+2800)):127.0.0.1:$((PORT+2800)) -L $PORT:127.0.0.1:$PORT ubuntu@$CKYC`.
Both ports are needed: the page loads from the UI port, and its JavaScript calls the API on `PORT`.

Leave that terminal open (nothing needs typing in it) and open `http://localhost:<PORT+2800>/digi-ckyc/`
(Exponentia R1: `http://localhost:4232/digi-ckyc/`).

**Closing it.** Close the browser tab first, then type `exit`. If it hangs on `logout`, the browser still holds a
connection through the tunnel: close the tab, or press Enter and type `~.`, or simply close the terminal window,
or from another terminal `pkill -f "ssh -J ubuntu@$APP -L $((PORT+2800))"`. The service on the host is not
affected.

### 5.2 Set up the institution
There is **no default username or password**: Digio's SQL creates no users. On the login page, don't log in:
1. Click **Set Up Institution**.
2. Name: the fund's legal name as registered with CERSAI.
   Institution code: **the round's FI code**, the testbed one in round 1 and the live one in rounds 2 and 3.
   Click **Create Organization**.

### 5.3 Create the admin
3. The **Init Admin** form (the second tab, after Init Institution): what you enter here *becomes* the UI login.
   None of it goes to CERSAI: this user exists only in this service's database, so use CapHive's details, not the
   fund's people. As filled in on Exponentia's production service, 13 December 2026:

   | Field | What to enter |
   |---|---|
   | Full name | `Support` (a role, not a person) |
   | Email | `support@caphive.com`, a CapHive ops mailbox. The same one for every fund and round: each service has its own database |
   | Phone | An ops number, **10 digits with no space**. A space or a missing digit gives "Enter a valid phone number" |
   | Designation, Employee code | Any CapHive values, e.g. `Head`, `EMP001`. Optional |
   | Institution code | Filled in from Init Institution: check it is the round's FI code |
   | Address | Optional; can stay blank |
   | Username | **The login.** `support` |
   | Password | A new strong one, different for each service |

   Save the username and the password to SSM straight away, from line 2's terminal on the laptop (the "Saving a
   value" command near the top), as `/ckyc/<stack>/<service>/digio_admin_username` (plain: `--type String`) and
   `/ckyc/<stack>/<service>/digio_admin_password`. Then click **Create Institutional Admin**.
4. Log in with that **username** and password. Later logins: the same, both from SSM.

### 5.4 Create CapHive's API client
5. Profile icon (top right) › **Cred Management** › **Add Credential** › **Confirm**.
6. It shows three values. Save two of them to SSM at once, each with its own `read -rs` command, in a terminal
   logged in to the stack's AWS account (near the top):
   - **Client ID** → `/ckyc/<stack>/<service>/api_client_id`
   - **Client Secret** → `/ckyc/<stack>/<service>/api_client_secret`. **It is shown only once.**
   - The **ID** (`CLI…`) is only the credential's record id in Digio's UI: not needed.
   Paste them from the screen straight into the command; don't keep them in an editor tab or file.
7. Check all the service's values are there, in `ap-south-1`: `aws ssm get-parameters-by-path --region ap-south-1
   --path /ckyc/<stack>/<service>/ --query 'Parameters[].Name' --output text` lists `api_client_id`,
   `api_client_secret`, `db_password`, `digio_admin_password`, `digio_admin_username`, `digio_auth_key`, and in
   rounds 2 and 3 also `keystore_password`. If some are missing, they were probably saved in another region: see
   "The region" near the top.
8. Region and branch inside Digio's UI are not needed for search and download.

Exponentia round 1 was done on 9 December 2026, round 3 (production) on 13 December 2026.

### Rebooting the host
"System restart required" on login means Ubuntu updates are waiting (on 9 December 2026: `libc6`, `dbus`). A
reboot is safe at a quiet moment: Docker starts at boot, all containers (`ckyc-postgres` and each service's API
and UI) have `restart: unless-stopped`, and the data disk is mounted from `/etc/fstab`. On the host: `sudo reboot`,
then after a couple of minutes `curl -s http://localhost:<PORT>/digio-ckyc/actuator/health` must say `"status":"UP"`
(DigiCKYC takes about 40 seconds after its container starts).

---

## Step 6. Connect the fund in CapHive (super user, each round)

### 6.1 Stack settings (once per stack)
- `CKYC_VERSION` is **not set**. That keeps the stack on CKYC 1.0. `2` would switch it to the dark 2.0 code.
- `CKYC_ALLOWED_HOSTS` contains the CKYC host's private IP (`10.0.1.236` or `10.0.1.85`). It is already in
  `.env.staging.in` and `.env.production.in`.
- Staging only: `CKYC_ALLOW_UAT=1`, so round 1's UAT connection can be used. Production ignores this setting.

### 6.2 FI code
Admin › Entity settings › the round's entity › **FI code**: the FI code of the round's portal. CapHive sends it
with every search, OTP and download, so it must match the service's `fi-code`: the testbed code in round 1, the
live code in rounds 2 and 3. Round 2 changes it on the same staging entity. A connection can't be saved without it.

### 6.3 The connection
Rounds 1 and 3 create it (New). Round 2 **edits** round 1's connection on the same staging entity: Environment
Live, the live service's port, and the live service's API login. Changing these sets the connection back to
**Not tested**. Until the next test passes, the entity's lookups show "CKYC isn't set up for this fund yet".

1. Go to Admin › **CKYC connections** › New (or Edit in round 2). Enter:
   - **Entity:** the round's entity.
   - **Environment:** UAT in round 1, Live in rounds 2 and 3.
   - **Service URL:** `http://<CKYC host private IP>:<port>`, for example `http://10.0.1.236:1431`.
   - **API client id and secret:** from step 5.
   - **Signing certificate:** paste the fund's `.cer` (the whole text from 2.3, from `-----BEGIN CERTIFICATE-----`
     to `-----END CERTIFICATE-----`). CapHive uses it only to warn before it expires (see "Expiry alerts").
   - The **encryption** and **mTLS** certificate fields are for CKYC 2.0. Leave them empty.
2. Click **Test connection**. It runs one PAN search through the fund's service to CERSAI.
   - **Connected:** done.
   - "Waiting for CERSAI to approve…" or a signature or IP error: step 3 isn't approved by the checker yet, CERSAI
     hasn't activated it yet, or the uploaded
     `.cer` doesn't match the keystore.
   - "…not responding": the fund's service is down, or the port or IP is wrong.
   - "…login was refused": the client id or secret is wrong. Create a new one (step 5).

### 6.4 Switch CKYC on
1. Rounds 1 and 3: turn on **Enable CKYC** for the entity (in round 2 it is already on). CapHive refuses it with "CKYC needs a tested Live connection first"
   until 6.3 says **Connected** (on staging, a Connected UAT connection counts).
2. An entity that already had CKYC on before its connection was set up keeps it on. Its users see "CKYC isn't set
   up for this fund yet…" until the connection works, and can still use KRA or fill in the KYC by hand.

### 6.5 Check it end to end
1. Open an individual investor KYC with a PAN, date of birth and a **10-digit mobile**. The mobile must be the one
   **on the person's CKYC record**: it is the check for an individual (`auth_factor_type` `MOBILE_NO` in get_otp),
   and a different number is refused with "Auth Factor does not match that registered in the KYC record".
   - round 1: a testbed record. The fund sends its PAN, date of birth and the mobile on the record. CERSAI's FAQ:
     for OTP testing, use records the fund uploaded on the testbed (its MIS dashboard report lists them), or
     register a new one there, and put a mobile number on it that the tester can read. The OTP goes to that number.
   - round 2: a staff volunteer's own PAN and phone
   - round 3: one real investor who agrees to it
2. Click **Fetch CKYC / KRA data**. CapHive searches the PAN, then the registry sends an OTP to the mobile
   **on the person's CKYC record**.
3. Enter the OTP. Only 3 wrong attempts are allowed. The CKYC record appears on the compare screen.
4. Rounds 2 and 3: every download is charged. Do one or two, not a batch.
5. After round 2, delete the fetched KYC data from staging. After round 3, do the round 2 clean-up listed under
   "Three rounds per fund".

---

## Every year: renew the key

Do this 30 days before the fund's key expires. Do not wait for the date: the day it expires, every lookup fails.

1. On the production host, generate a new key pair and export the new `.cer` (2.2 to 2.4). Back it up with
   `ENV_NAME=production.in` (2.6, steps 1 to 3, run against the production host).
2. The fund uploads it on the live portal: Upload Public Key, undertaking, then maker and checker (step 3). The IP
   stays the same. If the testbed still uses this key, upload it on the testbed portal too.
3. Once it is approved, point the keystore settings at the new keystore and restart the fund's service.
4. In CapHive, paste the new `.cer` into the connection's **Signing certificate**, save, and click
   **Test connection** again.

If round 1's setup was given its own testbed-only key, renew that one separately.

## Expiry alerts

On the day a fund's key expires, CERSAI refuses every call for that fund. To get a warning first:
- **Every night** (03:00 IST), CapHive checks the certificates saved on each fund's CKYC connection.
- **30 days before** one expires, it emails CapHive support once: "CKYC signing certificate for <fund> expires on
  <date>". The email links to "Every year: renew the key" above.
- **After a renewal**, the new certificate is pasted into the connection. Its new date gets its own email a year
  later.

**For this to work, the fund's `.cer` must be in the connection's Signing certificate field** (6.3). A connection
without it gets no warning. The connection page shows how many days are left.

The email goes to the address in the stack's `SUPPORT_EMAIL_TO` setting. It runs in the India region under both
CKYC versions.

## When something breaks

| What users or ops see | Likely cause | Do this |
|---|---|---|
| "CKYC isn't set up for this fund yet" | No connection, or it isn't Connected, or it is UAT on production | 6.3 |
| Test connection: IP or signature error from CERSAI | Step 3 not approved, the wrong IP whitelisted, or the key expired or was replaced | Check step 3 on the portal with the fund; renew the key |
| "…not responding" | The fund's service is down, or the host is parked | 2.1 step 1; `docker compose -p <project> ps` / `logs` / `up -d` |
| "…login was refused" | The API credential was revoked or its secret changed | Step 5 items 3–4, update the connection, then Test |
| No OTP arrives, or "Auth Factor does not match" | The mobile typed in CapHive must match the one on the **CKYC record**; the OTP goes to that number | Use the mobile on the record; if it is old, the investor updates CKYC, or use KRA or manual entry |

## Changes made in IRM-Infra

IRM-Infra PR #5 (merged 8 December 2026) made `ckyc/provision_fund.sh` set up CKYC 1.0 by default: the 1.0 SQL,
no 2.0 CERSAI address, the `config-setup.sh` answers, `ADMIN_HOST` for HTTP access to Digio's UI, and no 2.0
closing steps. `host_setup.sh` pulls the pinned 1.0 images. Its README describes a fund's own host. IRM's
`docs/operations/ckyc_host_runbook.md` still describes 2.0 only.

## To ask Digio

**Not sent yet.** These go to Digio in one email, "DigiCKYC v4 (API doc v1.3): questions before we set up our
funds", numbered as below. Send it before the first fund's round 1. When it goes, write the date here; when Digio
answers, write each answer under its question and change the steps above to match.

*Sent:* 8 December 2026, questions 1, 2 and 5 only (numbered 1, 2 and 3 in the email). The rest are not sent yet.

1. **The certificate the fund uploads to CERSAI.** We'll use a self-signed certificate made as your Key Generation
   Guide shows (`openssl x509 -req -days 365 ... -signkey`), and test it on the testbed. But CERSAI's User Manual
   4.2.9 asks for "the public key of their digital signature" and "a valid Class II or III certificate", and your
   CKYC 2.0 feature list mentions "Class III DSC-based signing for API requests".
   - Please tell us if CERSAI is known to reject self-generated certificates. If it does: how did Digio's other
     clients that host DigiCKYC themselves get a Class 3 key onto their server, given that most come on USB
     tokens? Can DigiCKYC sign with a key held in an HSM?

   *Answer (Digio, 8 December 2026):* a self-signed certificate should work. The Class II or III certificate
   CERSAI mentions is for logging in to its portal, not for encrypting and decrypting API requests.
2. **The image version.** We plan to use the newest v4.1.3 images, `digio_ckyc_v4.1.3.014` with UI
   `amd_v1.1.7`. Your document names `v4.1.3.009` (UI `amd_v1.1.6`) and `config-setup.sh` defaults to
   `v4.1.3.004` (UI `amd_v1.1.3`). Is `v4.1.3.014` with `amd_v1.1.7` the right pair for search and download with
   OTP?

   *Answer (Digio, 8 December 2026):* yes, these are Digio's latest images for CKYC 1.3:
   `digiotech/digio-ckyc:digio_ckyc_v4.1.3.014` and `digiotech/digio-ckyc-ui:amd_v1.1.7`.
3. **Who runs the deployment.** Your Phase 6 says "The client must NOT attempt to run Docker independently.
   Digio Support requires Remote Desktop Access to initiate and verify the Docker setup." Our hosts are Linux
   servers on a private network with no desktop, and production access is tightly limited. For Test Bank on staging
   we ran the deployment ourselves with your kit. Can CapHive run step 4 for each fund, with Digio checking it on a
   shared-screen call, instead of us giving Digio access to the servers?

   *Answer:* not asked yet
4. **Several funds on one host and one IP.** Every fund on a server calls out from that host's one IP (staging
   `15.252.207.43`, production `13.205.124.121`), so each fund whitelists the same IP under its own registration.
   Is that fine with CERSAI and DigiCKYC?

   *Answer:* not asked yet
5. **The CKYC id in get_otp.** Your guide's table names the field `ckyc_no`, but its example sends `ckyc_id`.
   Which field name is right? Is its value the `ckyc_reference_id` from the search reply? Search now masks the
   14-digit CKYC number, so the reference id is all we have. We send `ckyc_id` set to the reference id.

   *Answer (Digio, 8 December 2026):* pass the search's `ckyc_reference_id` to get_otp; the download returns the
   full CKYC number. Digio didn't say which field name to use, so we keep `ckyc_id` and confirm it on the
   testbed in round 1.
6. **Renewing the key.** Each year, is replacing the keystore and restarting the fund's container enough, or must
   the setup script run again? Does CERSAI accept the old and new public keys side by side for a few days, so
   that lookups keep working between the new key's approval and our switch?

   *Answer:* not asked yet
7. **One certificate for testbed and live, from two servers.** The three rounds use one key and the fund's one FI
   code: testbed from staging, live from staging, then live from production.
   - Can the fund upload the same `.cer` on both the testbed and the live portal?
   - On live, can it whitelist both our IPs against that one certificate?
   - Does the fund's live FI code also work on the testbed, or does the testbed need its own?
   - Is there any issue with the same keystore running in two DigiCKYC services at once, one on each server?

   *Answer:* not asked yet. Decided 13 December 2026 for Exponentia: try it. The fund uploads the same `.cer` on
   both portals (testbed with the staging IP, live with the production IP). If CERSAI refuses it on one portal,
   we make a second key for the testbed only (step 2 on the staging host) and the live key stays as it is. A new
   key needs no CapHive deploy: only the host, the backup, the fund's upload and the connection's certificate.
8. **CERSAI's public certificate.** Your properties sheet says `ckyc-public-key` is the "path to CKYCRR public
   certificate used to encrypt request payload / session keys", with a testbed and a production file (Drive
   links). But `config-setup.sh` sets `ckyc-public-key: /app/ckyc-keys/public_key.cer`, and if we leave its
   "public_key.cer" question blank it writes the fund's own certificate there. We plan to give it CERSAI's
   certificate. Is that right? Note that the script's closing "Next Steps" then say to upload that same
   `public_key.cer` to the CKYC portal, which would send CERSAI its own certificate.
   - Your sheet lists the two files under "Example" columns. Are they the actual certificates to use? The two we
     downloaded are identical (`CN=DS CERSAI`, valid until 24 September 2027): is it really one certificate for
     the testbed and production, or is one link out of date? If not these, where do we get CERSAI's current ones?
   - How will we hear when CERSAI replaces it?

   *Answer:* not asked yet
9. **The API auth key.** `config-setup.sh` asks for an "API Auth Key (Basic ...)", which your properties sheet
   describes as "base64 of client_id:client_secret provided by us when your organisation was onboarded",
   different for sandbox and production. We plan to use our live Digio account's client id and secret, on the
   testbed too (your migration V9 also adds a "billing auth key" per user, which suggests it is for billing). Is
   that right, and is it the same for every fund we host?

   *Answer:* not asked yet
10. **User ID and checker ID for download only.** The script asks for both. Your properties sheet marks the
    checker as "Not Required", and the user ID is listed for register and bulk download without OTP. For search
    and download with OTP only, can both be left blank?

    *Answer:* not asked yet
11. **The database scripts.** We'll load the "Axon V4 Migrations" folder: V1 to V9, `INDEXES.sql` and the two
    validation files. Your document lists V1 to V8: is V9 meant for `v4.1.3.014` too? And V1's `ADD CONSTRAINT IF
    NOT EXISTS` lines fail on PostgreSQL; we remove the `IF NOT EXISTS`. Is that right?

    *Answer:* not asked yet
