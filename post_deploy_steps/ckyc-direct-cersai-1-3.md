# Post-deploy steps — ckyc-direct-cersai-1-3

CKYC lookups now go straight to CERSAI, signed with each fund's own key, instead of through a Digio service. CERSAI
answers only the IP a fund registered, so the calls leave through a small proxy on the CKYC host.

A fund's CKYC lookups show "CKYC isn't set up for this fund yet." from the deploy until its key has been added and
tested (the last step below). Design: `openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/design.md`.

## production_in

### cersai-approved — Check CERSAI is ready for this fund on live
Do this first, days before the deploy: the approvals are CERSAI's and can take a while. On CERSAI's **live** portal,
for each fund that will use CKYC:
- the production CKYC host's Elastic IP (`config/ckyc/<code>/hosts.yml`, `public_ip`) is whitelisted. Testbed and live
  are approved separately, and so is staging's IP
- the fund's signing certificate is uploaded and approved
- you know the fund's live FI code

Done when all three are true, or the funds still waiting are listed in your answer.

### proxy-install — Install the CERSAI proxy on the CKYC host
From the IRM folder, with one argument per app server (their private IPs; they can be in different subnets):
```
ssh <ckyc-host> 'sudo bash -s -- <app1-private-ip> <app2-private-ip>' < config/ckyc/tinyproxy_setup.sh
```
It installs, configures and checks tinyproxy, and is safe to run again. Done when all five lines say `OK` and the IP in
the last line is the one CERSAI has whitelisted. Full steps: `docs/operations/ckyc_direct_infra_setup.md`.

### proxy-sg — Open the proxy port to the app servers only
In the CKYC host's security group, allow inbound TCP 8888 from the app servers' security group and from nothing else.
Done when the rule is there and there is no `0.0.0.0/0` rule for 8888.

### proxy-check — Check the proxy reaches CERSAI and nothing else
From an app server:
```
curl -s -o /dev/null --max-time 10 -w '%{http_connect}\n' -x http://<private-ip>:8888 https://testbed.ckycindia.in
curl -s -o /dev/null --max-time 10 -w '%{http_connect}\n' -x http://<private-ip>:8888 https://example.com
```
Done when the first prints `200` (connected to CERSAI; its homepage itself never answers) and the second prints `403`.

### egress-env — Point the app at the proxy
Superseded: the app no longer reads `CKYC_EGRESS_PROXY`, and the env files no longer set it. Each fund's CKYC and KRA
connections name their proxy in **Server IP** (`post_deploy_steps/ckyc-server-per-client.md`). Answer
`skip superseded by Server IP`.

### proxy-monitor — Check the app's own proxy check
After the deploy and the step above, on **each** app server:
```
bin/rails ckyc:proxy:check
```
Done when on both, every server's line ends in `OK`. From then on Sidekiq runs the same check every 5
minutes and emails `SUPPORT_EMAIL_TO` after two failures in a row.

### clock-tls — Check the clock and TLS 1.3 on each app server
CERSAI refuses a request whose time is off by 5 minutes, and accepts only TLS 1.3. On each app server:
```
chronyc tracking
openssl s_client -connect testbed.ckycindia.in:443 -proxy <private-ip>:8888 -tls1_3 </dev/null
```
Done when the clock offset is under 1 second and the TLS handshake succeeds.

### connect-fund — Add each fund's signing key and test it
For **every** fund that has a CKYC connection (Admin › CKYC connections):
1. Get the fund's key and certificate as PEM, **on your laptop** (the CKYC host has no `keytool`). Set the first two
   lines; `CKYC_HOST` is your ssh name for the production CKYC host. `/dev/shm` is memory, so nothing lands on a disk:
   ```
   CODE=the_funds_code
   CKYC_HOST=ckyc-prod
   mkdir -p /dev/shm/ckyc && chmod 700 /dev/shm/ckyc && cd /dev/shm/ckyc
   export P=$(ssh $CKYC_HOST "PATH=\$PATH:/snap/bin aws ssm get-parameter --region ap-south-1 --name /ckyc/production/$CODE/keystore_password --with-decryption --query Parameter.Value --output text")
   ssh $CKYC_HOST "sudo cat /opt/ckyc/$CODE/api-server/ckyc-keys/private_key.jks" > private_key.jks
   keytool -importkeystore -noprompt -srckeystore private_key.jks -srcstorepass:env P -destkeystore k.p12 -deststoretype PKCS12 -deststorepass:env P
   openssl pkcs12 -in k.p12 -passin env:P -nocerts -nodes -out k.pem
   openssl pkcs12 -in k.p12 -passin env:P -nokeys -clcerts -out cert.pem
   ```
2. Edit the fund's connection: environment **Live**, paste `k.pem` into **Signing key** and `cert.pem` into
   **Signing certificate**, save. The Digio fields stay empty. Check the fund's entity has its live FI code.
3. Remove the temporary files: `cd ~ && rm -r /dev/shm/ckyc && unset P`
4. Click **Test connection**. A failure names what to fix (IP, signature, FI code or clock).
5. Run one real lookup: search, OTP, download.

Never paste a key into chat, a ticket or email. Done when every such connection is Connected on Live and one lookup
has downloaded a record, or the funds still waiting for CERSAI are listed in your answer.

## staging_in

### staging-proxy — Set up the same path on staging
If staging's CKYC host has an IP approved on CERSAI's testbed, repeat the production_in steps from `proxy-install` to
`connect-fund` there, with a test fund on UAT and `CKYC_ALLOW_UAT=1`. If it has none, answer
`skip staging CKYC not available`.

## production_us

### us-none — Nothing to do
CKYC is for India only.

## all

### cersai-cert-date — Note when CERSAI's certificate runs out
Nothing to do today. CERSAI's certificate in `config/ckyc/` expires on 24 Sep 2027; the nightly job emails ops 30 days
before, with what to replace. Done when you have read this.
