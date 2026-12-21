# CKYC direct to CERSAI: setting up the infrastructure, step by step

CKYC lookups call CERSAI (the CKYC registry) directly, signed with the fund's key. CERSAI answers only calls that come
from the IP the fund whitelisted. That IP belongs to the fund's **CKYC host** (each fund has its own), and our app runs
on other servers. So the CKYC host runs **tinyproxy**: the app sends that fund's CERSAI calls to it, and it passes them
on. Which host a fund's calls go through is the **Server IP** on the fund's CKYC connection. Its KRA calls use the same
host.

```
 app server  --port 8888-->  CKYC host (tinyproxy)  --443-->  CERSAI
 own IP, not whitelisted     whitelisted Elastic IP           sees the whitelisted IP

 your laptop --ssh tunnel--> the same tinyproxy                (for testing locally)
```

tinyproxy only forwards. TLS runs from the app to CERSAI, so it can't read or change a request or an answer, and it
holds no keys and no investor data.

This page is the infrastructure only. Registering a fund with CERSAI, uploading its certificate, whitelisting the IP and
connecting it in CapHive are in [CKYC 1.0 setup](ckyc_1_3_setup.md). There is no Digio service on these hosts: nothing
runs on them but tinyproxy.

## At a glance

| Step | What | Where | How often |
|---|---|---|---|
| 1 | Reach the CKYC host over SSH | Laptop | Once per laptop |
| 2 | Install and configure tinyproxy | Laptop, one command | Once per host, and when app servers change |
| 3 | Open port 8888 to the app servers | AWS | Once per host |
| 4 | Copy the fund's key and certificate onto its server and back them up, then add its connection | Laptop, CapHive Admin | Once per fund, no deploy |
| 5 | Check from each app server | App server | After 2, 3, 4 |
| 6 | Test and run one lookup | CapHive Admin | Once per fund |

**A host launched from now on already has steps 2 and 3 done** (see [Launching a new host](#launching-a-new-host)),
so for it start at step 4. Steps 2 and 3 are for hosts that existed before.

To **test from a laptop** you only need steps 1 and 2: see [Test from your laptop](#test-from-your-laptop).

## Where this is done

Exponentia's two hosts existed before tinyproxy, so steps 2 to 6 were done by hand on each. Checked on the hosts
(read-only) on 21 December 2026:

| Step | Staging (`43.204.198.206`, private `10.0.1.162`) | Production (`13.207.139.133`, private `10.0.1.111`) |
|---|---|---|
| 2. tinyproxy installed | Running and enabled (1.11.1). Allows the one app server, `10.0.1.26` | Running and enabled (1.11.1). Allows `10.0.2.137` and `10.0.1.56` |
| 3. Port 8888 open | Open to the app server: `ckyc-exponentia-staging-sg` from `web-sg-ap-south-1-staging-ef6306d` (rule `sgr-072430a2b84d2270e`) | Open to both app servers: `ckyc-exponentia-production-sg` from `web-sg-ap-south-1-production-35cf981` (rule `sgr-027fec00e1a94c012`) |
| 4. Server IP on the connections | CKYC and KRA connections both `10.0.1.162` | CKYC and KRA connections both `10.0.1.111` |
| 5. Check from the app servers | `curl` through the proxy reaches CERSAI's testbed and live hosts and CVL (HTTP 200 on the tunnel) | Same, from both app servers (CERSAI live and CVL) |
| 6. Test connection from the app | Both **Connected**; last tested 19 December | CKYC **Connected** (tested 16 December), KRA **Connected** (17 December) |
| Outbound IP of the host | `43.204.198.206`, as in `hosts.yml` | `13.207.139.133`, as in `hosts.yml` |

A laptop test skips the security group, so it can pass while the app servers can't reach the proxy at all. That was the
case on staging until the rule in step 3 was added.

What a host needs is tinyproxy and, optionally, the key and certificate copy (below). Anything else on an older host is
a leftover: see [Cleaning up an older host](#cleaning-up-an-older-host).

## What you need first

- A running CKYC host with an Elastic IP. Each fund's host is in `config/ckyc/<code>/hosts.yml`: `private_ip` is what
  the app connects to, `public_ip` is what CERSAI whitelists.
- That Elastic IP approved for the fund on CERSAI's portal (testbed and live are approved separately).
- The SSH key for the stack: `~/.ssh/altxdev.pem` for staging, `~/.ssh/caphive2.pem` for production.
- Production steps are run by someone with production access.

## Step 1. Reach the CKYC host

The CKYC host takes SSH only from the stack's app server, so we jump through it. Add this to `~/.ssh/config`, with the
host's `private_ip` from `hosts.yml`:

```
Host ckyc-dev
  HostName <CKYC host private_ip on staging>
  User ubuntu
  IdentityFile ~/.ssh/altxdev.pem
  ProxyCommand ssh -i ~/.ssh/altxdev.pem -W %h:%p ubuntu@<staging app server public IP>
```

The app server's IP is in `config/deploy/staging_in.rb`. For production, add a second entry `ckyc-prod` with
`caphive2.pem`, the production host and an app server from `config/deploy/production_in.rb`.

Check: `ssh ckyc-dev hostname` prints a hostname.

## Step 2. Install and configure tinyproxy

One command, from the IRM folder on your laptop. Give the **private IP of every app server** of the stack that will
call CERSAI (run `hostname -I` on each; the first address).

```sh
# staging (one app server)
ssh ckyc-dev 'sudo bash -s -- <app-private-ip>' < config/ckyc/tinyproxy_setup.sh

# production (one argument per app server; they can be in different subnets)
ssh ckyc-prod 'sudo bash -s -- <app1-private-ip> <app2-private-ip>' < config/ckyc/tinyproxy_setup.sh
```

[The script](../../config/ckyc/tinyproxy_setup.sh) is safe to run again. It:

1. installs tinyproxy from Ubuntu's packages, if it isn't there
2. writes `/etc/tinyproxy/tinyproxy.conf` (the original is kept as `tinyproxy.conf.orig`):
   - listens on `127.0.0.1:8888` and `<host private IP>:8888`
   - accepts connections only from the host itself and the app server IPs you gave
   - forwards only to port 443
3. writes `/etc/tinyproxy/filter`: the only sites it will connect to are `testbed.ckycindia.in` and `www.ckycindia.in`
4. makes it start on boot and restart if it crashes
5. restarts it and checks itself

It must end like this. Any `FAIL` line means stop and fix that first.

```
  OK    running
  OK    starts on boot
  OK    reaches testbed.ckycindia.in
  OK    reaches www.ckycindia.in
  OK    refuses any other site (example.com)
This host goes out as <IP>: that is the IP CERSAI must have whitelisted.
```

Check that the IP in the last line is the fund's whitelisted Elastic IP.

## Step 3. Open port 8888 to the app servers

In the CKYC host's security group, allow inbound TCP 8888 **from the app servers' security group and nothing else**.
`security_group_id` of the host is in `hosts.yml`; the app servers' group is on their EC2 instance page.

```sh
aws ec2 authorize-security-group-ingress --region ap-south-1 \
  --group-id <CKYC host security group> \
  --ip-permissions 'IpProtocol=tcp,FromPort=8888,ToPort=8888,UserIdGroupPairs=[{GroupId=<app servers security group>,Description=tinyproxy for CKYC}]'
```

Never add a rule for 8888 from `0.0.0.0/0`: anyone could then send traffic from our whitelisted IP.

Check, from an app server. It must print `200`, which means the proxy opened the connection to CERSAI (CERSAI's
homepage itself never answers, so don't wait for a page):

```sh
curl -s -o /dev/null --max-time 10 -w '%{http_connect}\n' -x http://<host private_ip>:8888 https://testbed.ckycindia.in
```

## Step 4. Add the fund's connection

1. **First:** the fund's key and certificate must be on its server and backed up. See
   [Put the key and certificate on the fund's server](#put-the-key-and-certificate-on-the-funds-server).
   Then get them as PEM: [the key and certificate as PEM](#the-key-and-certificate-as-pem).
2. In CapHive: Admin › CKYC connections › the fund. Environment **UAT** for testbed or **Live**.
   - **Server IP**: the fund's CKYC host's `private_ip` from `hosts.yml`, like `10.0.1.111`. Not the Elastic IP.
   - **Signing key** and **Signing certificate**: the two PEMs from 1.
3. Save. A server that is already on another fund's connection is refused.

The fund's KRA connection takes the same Server IP. Changing it on either connection moves both, and both need
**Test connection** again.

On staging, a UAT (testbed) connection also needs `CKYC_ALLOW_UAT=1` in `.env.staging.in`.

## Step 5. Check from each app server

```sh
cd ~/IRM/current
RAILS_ENV=<staging|production> bundle exec rails ckyc:proxy:check
# Exponentia  10.0.1.111  OK
```

One line per server, and every one must end in `OK`. Check from all app servers: tinyproxy allows each of them by IP, so
one can work while the other doesn't.

Sidekiq runs the same check every 5 minutes and emails `SUPPORT_EMAIL_TO`, naming the fund and the server, after two
failures in a row.

## Step 6. Test and run one lookup

1. On the connection, click **Test connection**. A failure says what to fix: IP, signature, FI code or clock.
2. Run one lookup.

## Put the key and certificate on the fund's server

For **every** fund, before its certificate is sent to the fund for CERSAI, and before its connection is added. At the
end there are two copies: one on the fund's server, one encrypted in this repo. Next to them goes CERSAI's own
certificate, `cersai_public.cer` (the same one for every fund, testbed and live).

On the server they live in `/opt/ckyc-keys/<code>/ckyc-keys/`, **on the root disk**. The app never reads them from
there: it uses the key and certificate saved on the fund's connection, and CERSAI's certificate from this repo
(`config/ckyc/cersai_live.cer`, `cersai_uat.cer`). The server's copy is where the key was made and a source for the
PEMs and the backup.

**The backup is not optional.** The key exists as the connection's encrypted column, the server's copy, and the
encrypted backup in this repo. A new server has one disk, and AWS deletes it when the instance is terminated. If the
connection and the server's copy were both lost with no backup, the fund would have to get a new certificate approved
by CERSAI. The key can come off the server only once the connection holds it and `ckyc:keys:show` matches the server's
hashes.

From the IRM folder on your laptop, with Java (`keytool`) and the stack's credentials key. For production: `ckyc-prod`,
`STACK=production`, and someone with production access.

1. Set the fund, the stack and how to reach its server (`ckyc-dev` is the SSH entry from step 1):
   ```sh
   CODE=<code>; STACK=staging
   on_server() { ssh -o HostName=<server private_ip> ckyc-dev "$@"; }
   on_server hostname    # must print the new server's hostname
   ```
2. Make the keystore password, straight into SSM:
   ```sh
   aws ssm put-parameter --region ap-south-1 --type SecureString --name /ckyc/$STACK/$CODE/keystore_password \
     --value "$(openssl rand -base64 36 | tr -d '/+=\n' | cut -c1-40)"
   ```
3. Make the key and certificate, in memory. The name in the certificate is the fund's legal name as registered with
   CERSAI.
   ```sh
   mkdir -m 700 /dev/shm/ckyc-new /dev/shm/ckyc-new/ckyc-keys
   export KS_PASS=$(aws ssm get-parameter --region ap-south-1 --with-decryption \
     --name /ckyc/$STACK/$CODE/keystore_password --query Parameter.Value --output text)
   ( cd /dev/shm/ckyc-new
     keytool -genkeypair -alias $CODE-ckyc -keyalg RSA -keysize 2048 -sigalg SHA256withRSA -validity 365 \
       -storetype JKS -keystore ckyc-keys/private_key.jks -storepass:env KS_PASS -keypass:env KS_PASS \
       -dname "CN=<fund legal name>, O=<fund legal name>, C=IN"
     keytool -exportcert -rfc -alias $CODE-ckyc -keystore ckyc-keys/private_key.jks -storepass:env KS_PASS \
       -file ckyc-keys/${CODE}_public_key.cer
     chmod 600 ckyc-keys/* )
   unset KS_PASS
   ```
   If the fund **already has** a keystore and certificate, don't make new ones: put its `private_key.jks` and `.cer` in
   `/dev/shm/ckyc-new/ckyc-keys/`, and put its existing password in SSM in step 2.
4. Copy them onto the server, with CERSAI's certificate:
   ```sh
   cp config/ckyc/cersai_live.cer /dev/shm/ckyc-new/ckyc-keys/cersai_public.cer
   on_server "sudo install -d -m 700 -o ubuntu -g ubuntu /opt/ckyc-keys /opt/ckyc-keys/$CODE"
   tar -C /dev/shm/ckyc-new -cf - ckyc-keys | on_server "tar -C /opt/ckyc-keys/$CODE -xpf -"
   ```
5. Back them up, reading them back **from the server**:
   ```sh
   on_server "tar -C /opt/ckyc-keys/$CODE -cf - ckyc-keys" \
     | SOURCE="/opt/ckyc-keys/$CODE" ENV_NAME=$STACK.in FUND=$CODE bin/rails ckyc:keys:backup
   ```
6. Check. The two lists must show the same hash for each file:
   ```sh
   on_server "cd /opt/ckyc-keys/$CODE && sha256sum ckyc-keys/* | cut -c1-16"
   ENV_NAME=$STACK.in FUND=$CODE bin/rails ckyc:keys:show
   ```
7. Commit the backup and the certificate (the certificate is public):
   ```sh
   mkdir -p config/ckyc/$CODE && cp /dev/shm/ckyc-new/ckyc-keys/${CODE}_public_key.cer config/ckyc/$CODE/
   git add config/ckyc_keys/$STACK.in/$CODE.yml.enc config/ckyc/$CODE/
   git commit -m "CKYC key backup: $STACK $CODE"
   ```
8. Delete the laptop's copy: `rm -r /dev/shm/ckyc-new`

Only now send the fund's certificate, `<code>_public_key.cer`, and the server's Elastic IP to the fund.

**A server is being replaced:** don't make a new key. Put the backed-up one on the new server, then run step 6:

```sh
ENV_NAME=$STACK.in FUND=$CODE bin/rails ckyc:keys:restore | on_server "tar -C /opt/ckyc-keys/$CODE -xpf -"
```

## The key and certificate as PEM

The fund's key is in a keystore on its CKYC host, `/opt/ckyc-keys/<code>/ckyc-keys/private_key.jks`. The keystore's password is in SSM. The certificate is the
public half and is also in this repo, at `config/ckyc/<code>/<code>_public_key.cer`.

A fund uses one key for testbed and live, so treat it as the live key: never in chat, a ticket, email or this repo.
That includes selecting its text in an editor with an AI assistant connected, which sends the selection to the assistant.

The commands are for staging, from a laptop. `/dev/shm` is memory, so the key doesn't land on the disk.

1. Download the keystore:
   ```sh
   mkdir -m 700 /dev/shm/ckyc && cd /dev/shm/ckyc
   ssh ckyc-dev 'cat /opt/ckyc-keys/<code>/ckyc-keys/private_key.jks' > private_key.jks
   ```
2. Get its password. It is read through the CKYC host, which has access to the parameter:
   ```sh
   ssh ckyc-dev 'PATH=$PATH:/snap/bin; aws ssm get-parameter --region ap-south-1 --with-decryption \
     --name /ckyc/staging/<code>/keystore_password --query Parameter.Value --output text'
   ```
3. Convert to PEM. Give the password from step 2 at every prompt:
   ```sh
   keytool -importkeystore -srckeystore private_key.jks -destkeystore k.p12 -deststoretype PKCS12
   openssl pkcs12 -in k.p12 -nocerts -nodes -out k.pem      # -> Signing key
   openssl pkcs12 -in k.p12 -nokeys -clcerts -out cert.pem  # -> Signing certificate
   ```
4. Paste `k.pem` into **Signing key** and `cert.pem` into **Signing certificate**, with the `-----BEGIN` and `-----END`
   lines. Saving checks that the two belong together.
5. Delete the files:
   ```sh
   cd ~ && rm -r /dev/shm/ckyc
   ```

## Test from your laptop

Needs steps 1 and 2 only. No security group change, no deploy.

1. Open the tunnel and leave it running:
   ```sh
   ssh -N -L 8888:127.0.0.1:8888 ckyc-dev
   ```
2. In another terminal, in the IRM folder, start the app with testbed connections allowed:
   ```sh
   CKYC_ALLOW_UAT=1 bin/dev
   ```
3. On a local entity, set the FI code to the fund's **testbed** FI code. Add its CKYC connection as in step 4
   (environment UAT) with Server IP `127.0.0.1`, the laptop end of the tunnel. Click **Test connection**, enable CKYC
   for the entity, and run a lookup with a testbed record.
4. Watch the requests and CERSAI's answers:
   ```sh
   tail -f log/development.log | grep ckyc_direct
   ```

## When something breaks

| You see | Likely cause | Do |
|---|---|---|
| `Connection refused` on 8888 | tinyproxy is not running, or the tunnel is closed | `ssh ckyc-dev systemctl status tinyproxy`; reopen the tunnel |
| Times out on 8888 from an app server | Security group | Step 3 |
| `403` from the proxy, one app server only | That server's IP is not allowed (only if step 2 was given IPs) | Step 2 again, with all app server IPs |
| `403` from the proxy, every server | The host asked for is not in the filter | `/etc/tinyproxy/filter` on the host; step 2 again |
| CERSAI says the IP does not match | The call left from another IP | Check the Server IP on the fund's connection, then compare that host's Elastic IP with the IP on CERSAI's portal |
| CERSAI says the signature cannot be verified | Wrong key or certificate on the connection | Step 6; the certificate must be the one approved on CERSAI's portal |
| "CKYC isn't set up for this fund yet" | No key or no Server IP on the connection, or it isn't Connected | Steps 4 and 6 |
| Email "CKYC and KRA are unreachable for <fund>" | That fund's host down, tinyproxy down, or CERSAI down | Step 5 on an app server, then the host named in the email |

tinyproxy's own log, one line per connection: `/var/log/tinyproxy/tinyproxy.log` on the host.

## Changes later

- **An app server is added or replaced:** run step 2 again with the new list of private IPs. Nothing to do on a host
  that installed tinyproxy at launch: it allows the whole VPC, and the security group lets in only the app servers.
- **The CKYC host is replaced:** keep the same Elastic IP (a new one means the fund re-whitelists with CERSAI), then
  steps 2 and 3, and [restore the fund's key onto it](#put-the-key-and-certificate-on-the-funds-server). If the private IP changed, change the Server IP on the fund's connection and click Test connection.
- **Another fund:** launch its own host ([below](#launching-a-new-host)), then steps 4 to 6. No env change and no
  deploy. `CKYC_EGRESS_PROXY` is gone: the app reads the host from each connection's Server IP.

## Launching a new host

Both ways of making a CKYC host install tinyproxy on first boot (the same script, with no arguments, so it allows the
host's VPC), open 8888 to the app servers only, and **reuse the whitelisted Elastic IP if it exists**.

**A fund's own host** is a t3.small with one 10 GB disk and a 1 GB swap file (`config/ckyc/swap_setup.sh`), running
only tinyproxy (about ₹1,925 a month with its Elastic
IP, before GST). From the IRM folder. Without `EXECUTE=1` it is a dry run and changes nothing:

```sh
bin/rails ckyc:host:create CLIENT=<code> ENV_NAME=staging.in              # dry run: read it
bin/rails ckyc:host:create CLIENT=<code> ENV_NAME=staging.in EXECUTE=1
```

What the dry run says about the IP:

- `elastic ip <IP> exists and is reused: nothing to re-whitelist`: go ahead. On a host that already exists, the only
  change should be opening 8888.
- `No Elastic IP is tagged for CLIENT=<code>`: it stops, and lists the CKYC IPs that do exist. Usually `CLIENT` is
  mistyped. Only for a fund that has never had a host, add `NEW_IP=1`; the fund then whitelists the new IP with CERSAI.

On a host that already exists, `EXECUTE=1` opens the port but does not install tinyproxy: run step 2 once.

Next for a new host: [put the fund's key and certificate on it](#put-the-key-and-certificate-on-the-funds-server).

**The stack's shared hosts** (staging `10.0.1.236`, production `10.0.1.85`, Pulumi's, in the IRM-Infra repo) were made
for the Digio service, which is gone. No fund's connection points at them. On 21 December 2026 no app server could
reach tinyproxy on either, and production's did not answer SSH. Their Elastic IPs (production `13.205.124.121`) may
still be whitelisted by a fund, so don't release them until that is ruled out. Use the targeted commands in
IRM-Infra's `ckyc/README.md` if you must change them, never a bare `pulumi up`.

## Cleaning up an older host

Hosts made before 17 December 2026 were set up for the Digio service. Found on 21 December 2026:

| Where | Leftover | Effect |
|---|---|---|
| Staging `10.0.1.162` | `/etc/cron.d/ckyc` ran the deleted `/opt/ckyc/health_report.sh` every 15 minutes | Done 21 December 2026: line removed, old file saved as `/var/backups/cron.d-ckyc.2026-12-21` |
| Staging `10.0.1.162` | Docker and containerd were installed and running, with no containers | Done 21 December 2026: Docker, containerd, runc, compose and their dependencies removed; tinyproxy checked afterwards. `/opt/ckyc` is an empty folder |
| Production `10.0.1.111` | `/etc/cron.d/ckyc` holds only retired (commented) lines. No Docker | Nothing |
| Hosts made before this change | Security group rule opening ports 1431-1499 to the app servers (Digio's service ports) | Nothing listens there. New hosts no longer get it; remove it from the older security groups |

Staging is clean. What is left is the 1431-1499 rule on older hosts' security groups.
This changes the hosts, so a person does it, not these notes.
