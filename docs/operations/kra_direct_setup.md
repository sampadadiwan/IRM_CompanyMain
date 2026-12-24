# KRA direct to CVL: setup

How to get KRA lookups going straight to CVL (CDSL Ventures) for a fund. The design is in
[openspec/changes/archive/2026-12-24-kra-direct-cvl/](../../openspec/changes/archive/2026-12-24-kra-direct-cvl/); direct CKYC has its own doc,
[ckyc_direct_infra_setup.md](ckyc_direct_infra_setup.md), and both use the same CKYC host and the same proxy.

**Status (16 Dec 2026):** built and tested against a fake CVL. Not deployed, and **no real call to CVL has been made yet**.
The first real Test connection and the first real lookup still have to confirm:

- CVL takes the encrypted request as a JSON string in the body, and the AES key as the base64 value CVL issues
- CVL takes the date of birth as `16/08/1985` (their sample request shows dashes)

State and country come back as numeric codes. Their names are in `config/kra/cvl_codes.yml`, from CVL's KYC file
structure document V3.1 (June 2021). A code that isn't in the file is shown as the number.

Keep this file up to date as we test.

## How it works

```
app server  --TLS 1.2+-->  tinyproxy on the CKYC host  -->  api.kracvl.com
                          (leaves from the CKYC host's Elastic IP)
```

CVL answers only the IPs whitelisted on the fund's API user. We use the CKYC host's IP, so there is one address to
whitelist and it doesn't change when app servers do. TLS runs from the app to CVL: the proxy sees only the host name.

## IPs

| Environment | IP to whitelist at CVL | Host |
|---|---|---|
| Production (IN) | `13.207.139.133` | Production CKYC host |
| Staging (IN) | `43.204.198.206` | Staging CKYC host |

## What the fund needs

- A POS code at CVL
- An **API user** under that POS code, with its password
- The **API key** and the **AES encryption key** CVL issued for that user (JSON API, KRA PAN Check V2.6)

These are secrets. They go into Admin › KRA connections and nowhere else: not chat, a ticket, email or this repo.

## Step 1. Whitelist our IP on the fund's CVL user

The fund's CVL admin does this themselves, no ticket to CVL needed:

1. Log in to CVL's website as the admin.
2. Edit the API user.
3. Add the IP from the table above (production, and staging too if we'll test from staging). Save.

Leave any IPs that are already on the user.

## Step 2. Let the proxy reach CVL

tinyproxy allows only named hosts. CVL's two hosts are in `config/ckyc/tinyproxy_setup.sh`. On a CKYC host
that already exists, run that script again, as in [the CKYC doc's step 2](ckyc_direct_infra_setup.md).

Check from the host:

```sh
curl -s -o /dev/null -w "%{http_code}\n" -x http://127.0.0.1:8888 https://api.kracvl.com/int/api/
# 404 is good: we reached CVL. 403 or 000: the proxy isn't letting it through.
```

## Step 3. App env

None. KRA calls leave through the fund's own CKYC host, named by the **Server IP** on the fund's KRA connection.

## Step 4. Add the fund's connection and test it

1. Admin › KRA connections › New. Pick the fund, environment **Live**, enter the Server IP (the private IP of the fund's
   CKYC host, the same as on its CKYC connection), paste username, POS code, password, API key, encryption key. Save.
2. Click **Test connection**. It logs in to CVL and fetches nobody's record.
3. **Connected** switches that fund's KRA lookups on. Until then, and again whenever the connection is not Connected
   (a failed test after a CVL password change, say), the fund has no KRA lookups: staff see "KRA isn't set up for this
   fund yet". There is no fallback.
4. Run one real lookup: PAN + date of birth of someone who has agreed to it.

## Test from your laptop

Same as CKYC: the app runs locally and calls leave from a CKYC host over SSH. Needs steps 1 (for that host's IP) and 2.
These steps follow the CKYC ones and have not been run against CVL yet.

1. Open the tunnel and leave it running:
   ```sh
   ssh -N -L 8888:127.0.0.1:8888 ckyc-dev
   ```
2. In another terminal, in the IRM folder, start the app through it:
   ```sh
   bin/dev
   ```
   Add `KRA_ALLOW_UAT=1` only if the connection is a UAT one. `AWS_REGION` must be `ap-south-1`.
3. Admin > KRA connections > New with Server IP `127.0.0.1`, the laptop end of the tunnel, then **Test connection** (step 4).
4. Watch the requests and CVL's answers, decrypted and with secrets masked:
   ```sh
   tail -f log/development.log | grep kra_direct
   ```
   `KRA_LOG_EXCHANGES=false` turns this logging off.

## When something breaks

| CVL says | Meaning | Do |
|---|---|---|
| `WEBERR-029` Invalid IP address | Our IP isn't on the user | Step 1. If it is, check the call really left through the proxy |
| `WEBERR-001` | Wrong username, POS code or password, password expired, or privilege not set | Re-check the values; reset the password at CVL |
| `WEBERR-026` Invalid API Key | API key is wrong | Re-enter it on the connection |
| `WEBERR-023` Invalid encrypted data | Encryption key is wrong | Re-enter it on the connection |
| `WEBERR-013` Not allowed to fetch | The user lacks the fetch privilege | The fund's CVL admin enables it on the user |
| `WEBERR-015` Access limit exceeded | CVL's call limit for the user is used up | Ask CVL to raise it |
| `WEBERR-012` Invalid DOB | The date doesn't match the PAN | Nothing to fix on our side |
