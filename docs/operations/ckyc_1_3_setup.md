# CKYC 1.0: setting up a fund

CKYC 1.0 is the CKYC lookup that is live in CapHive: search by PAN, send an OTP to the mobile on the investor's CKYC
record, download the record. CapHive calls CERSAI (the CKYC registry) **directly**, in the fund's name, signed with
the fund's key. There is no Digio service in the path.

```
 app server --signs with the fund's key--> fund's CKYC host (tinyproxy) --> CERSAI
 own IP, not whitelisted                   fund's Elastic IP, whitelisted    sees the whitelisted IP
```

- **App server:** builds the request, signs it with the fund's private key (kept encrypted on the fund's CKYC
  connection in CapHive), encrypts it to CERSAI's certificate (`config/ckyc/cersai_live.cer`, `cersai_uat.cer`), and
  reads the answer. TLS runs from the app to CERSAI.
- **CKYC host:** one small server per fund. It only owns the Elastic IP the fund whitelists and runs tinyproxy. It
  holds nothing the app needs.
- **tinyproxy:** forwards the app's connection to CERSAI (and CVL for KRA), so CERSAI sees the whitelisted IP. It can't
  read or change a request, and it holds no keys or investor data.

Infrastructure (host, tinyproxy, the key's copy and backup, testing from a laptop):
[CKYC direct infrastructure setup](ckyc_direct_infra_setup.md). KRA uses the same host:
[KRA direct setup](kra_direct_setup.md).

| Who | Does |
|---|---|
| **Fund** (its two CKYC Institutional Admins, maker and checker) | Registers with CERSAI, creates region and branch, uploads our certificate and IP on the CKYC portal |
| **CapHive ops** | Launches the fund's host, makes its key and certificate, sends the certificate and IP to the fund, adds the connection in CapHive |

## Order of work

| # | What | Where |
|---|---|---|
| 1 | The fund registers with CERSAI. Takes weeks | Step 1 below |
| 2 | Launch the fund's CKYC host | [Launching a new host](ckyc_direct_infra_setup.md#launching-a-new-host) |
| 3 | Make the fund's key and certificate, back them up | [Put the key and certificate on the fund's server](ckyc_direct_infra_setup.md#put-the-key-and-certificate-on-the-funds-server) |
| 4 | Send the `.cer` and the host's Elastic IP to the fund; the fund uploads them | Step 2 below |
| 5 | Add the connection, test it, switch CKYC on | Step 3 below |

## Testbed and live

CERSAI runs two separate environments, and the fund is registered on each separately.

| | Testbed (UAT) | Live |
|---|---|---|
| What it is | CERSAI's test copy of the registry | The real CKYC registry |
| Registration | Separate, quick, no documents; uses the live registration's 6-digit reference | The full FI registration with documents |
| Portal logins | Testbed logins | Live logins |
| FI code, region, branch | The fund's **testbed** codes: a separate registration | The fund's live codes |
| Records | Test records the fund uploaded on the testbed | Real investors' records |
| Cost | Free | Every download is charged |
| Certificate and IP | Uploaded on the **testbed** portal | Uploaded on the **live** portal, separately (the same certificate) |
| CapHive connection environment | UAT (staging only, `CKYC_ALLOW_UAT=1`) | Live |

One key serves both portals. The fund uploads the same `.cer` on each.

## Step 1. The fund registers with CERSAI (once; takes weeks)

Most funds that already "do CKYC themselves" have done this. Ask which parts are done and skip those.

**Ask the fund for** (kept out of git: store them with CapHive ops, never in this repo):
- its **legal name** as registered with CERSAI (it goes into the certificate)
- its **FI code** on live and on the testbed: they differ, each is its own registration
- whether it has a **working testbed login**
- the **region and branch codes**, on live and on the testbed. Any one pair under the FI code works, and it must
  match what is set on that portal
- its two **Institutional Admins**, and whether each has a **Class 3 DSC** in their own name. They can't log in to the
  portal or approve the certificate upload without one. The DSC must match the admin's CKYC username.

**Does the fund have a testbed login?** CERSAI gives live logins only after the testbed, so a fund with live access
has been through it. Its testbed account may still be stale (an admin who left, a changed DSC, an expired password).
To be sure, ask an admin to log in at `https://testbed.ckycindia.in` and open User Management › Upload Public Key. If
that works, testbed testing can go ahead. If it doesn't: the admin resets the password or changes the DSC from the
login screen, or the fund contacts the CKYC helpdesk. A replaced admin goes through "Institution Admin Request" (User
Management), which CERSAI approves. A fund that never registered on the testbed starts at 1.1.

### 1.1 FI registration
1. The Nodal Officer fills in the FI registration form on the live portal
   (`https://www.ckycindia.in/admin/FIRegistrationStart.jsp`). CERSAI emails a PDF with a 6-digit reference.
2. The fund posts the signed form and its documents to CERSAI: the regulator licence, the entity's PAN and CIN, an
   authorisation letter for its two admin users, and certified ID proof of those users.
3. CERSAI approves the registration, rejects it, or puts it on hold for corrections.
4. The fund registers on the **testbed** with that 6-digit reference. Testbed logins come by email.
5. The fund does the testbed testing and submits the checklist (Administration tab). CERSAI then sends sign-off and
   the **live** logins.

### 1.2 Maker and checker logins
- Each admin sets a password from the activation email and needs their registered 10-digit mobile for the OTP.
- Each admin logs in with a **Class 3 DSC** that matches their CKYC username. It is checked on every login.
- Every change on the portal is **maker then checker**. Two people are needed at step 2.

### 1.3 Region and branch (as Institutional Admin, on each portal)
1. User Management → Region Master. Enter the Region Name and Region Code, then Save.
2. User Management → Branch Master. Pick the region, enter the Branch Name and Branch Code, then Save.

SFTP and the "Application Integration Services" form are **not** needed. They are for registering and bulk
downloading KYCs. CapHive only searches and downloads with OTP.

## Step 2. The fund uploads the certificate and whitelists our IP

Do this on the testbed portal for UAT and on the live portal for live, with the same `.cer`. Send the fund **only**
the `<code>_public_key.cer` and the host's Elastic IP (`public_ip` in `config/ckyc/<code>/hosts.yml`). Neither is a
secret, so email is fine.

1. Log in as an Institutional Admin (the maker).
2. User Management → **Upload Public Key**.
3. Tick the **undertaking** and confirm it. CERSAI forwards it to the nodal officer and Institutional Admins
   ([CERSAI manual 4.2.9](cersai_user_manual_4.2.9_upload_public_key.pdf)).
4. Click **Enable** (opt in to API access).
5. Upload the **`.cer`**.
6. Enter the **public IP** CapHive sent. The portal accepts up to 20 static Indian IPs.
7. **Submit.** The request goes to the checker.
8. The **checker** logs in, opens the request and clicks **Approve**.
9. The fund tells CapHive it is approved. Until then CERSAI refuses every call with an IP or signature error.

CERSAI's manual says the checker's approval completes it, though CERSAI might still have to activate it on its side,
which can take a few days. **Test connection** (step 3) shows when it works.

## Step 3. Connect the fund in CapHive (super user)

**Stack settings** (once per stack): `CKYC_VERSION` is **not set**, which keeps the stack on CKYC 1.0 (`2` would switch
on the dark 2.0 code). Staging only: `CKYC_ALLOW_UAT=1`, so UAT connections can be used. Production ignores it.

1. **FI code.** Admin › Entity settings › the entity › **FI code**: the code of the portal the connection uses, the
   testbed code for UAT and the live code for live. CapHive sends it with every request.
2. **Connection.** Admin › CKYC connections › New (or the fund's existing one):
   - **Environment:** UAT or Live
   - **Server IP:** the fund's CKYC host's **private** IP (`private_ip` in `hosts.yml`), not the Elastic IP
   - **Signing key** and **Signing certificate:** the fund's key and certificate as PEM
     ([how to get them](ckyc_direct_infra_setup.md#the-key-and-certificate-as-pem)). Saving checks that the two belong
     together.
3. **Test connection.** It runs one PAN search through the fund's host to CERSAI.
   - **Connected:** done.
   - IP or signature error: step 2 isn't approved yet, CERSAI hasn't activated it, the wrong IP was whitelisted, or the
     certificate on the portal isn't the one on the connection.
   - "not reached": the host or tinyproxy is down, or the Server IP is wrong
     ([troubleshooting](ckyc_direct_infra_setup.md#when-something-breaks)).
4. **Enable CKYC** for the entity. CapHive refuses it until the connection says Connected. An entity that already had
   CKYC on keeps it, and its users see "CKYC isn't set up for this fund yet" until the connection works. They can
   still use KRA or fill in the KYC by hand.
5. **One real lookup:** an individual KYC with a PAN, date of birth and a **10-digit mobile**. The mobile must be the
   one **on the person's CKYC record**; a different number is refused with "Auth Factor does not match that registered
   in the KYC record". Click **Fetch CKYC / KRA data**, enter the OTP (3 wrong attempts are allowed), and the record
   appears on the compare screen.
   - UAT: a testbed record the fund uploaded (its MIS dashboard report lists them) with a mobile the tester can read.
   - Live: a staff volunteer or one investor who agrees. Every live download is charged, so do one or two.
   - On staging, delete the fetched KYC data afterwards.

## Every year: renew the key

Do this 30 days before the fund's key expires. On the day it expires, CERSAI refuses every lookup.

1. Make the new key and certificate as in
   [Put the key and certificate on the fund's server](ckyc_direct_infra_setup.md#put-the-key-and-certificate-on-the-funds-server),
   and back them up (`bin/rails ckyc:keys:backup`, then commit the backup and the new `.cer`).
2. The fund uploads the new `.cer` on the live portal (and the testbed, if used): Upload Public Key, undertaking, maker,
   checker. The IP stays the same.
3. **The day it is approved**, paste the new key and certificate into the connection's **Signing key** and **Signing
   certificate**, save, and click **Test connection**. Do it the same day: whether CERSAI accepts the old and new keys
   side by side has not been confirmed, so lookups may fail between the approval and the switch.

## Expiry alerts

- **Every night** (03:00 IST), CapHive checks the signing certificate saved on each fund's CKYC connection.
- **30 days before** one expires, it emails CapHive support once ("CKYC signing certificate for <fund> expires on
  <date>"), pointing here.
- After a renewal the new certificate carries its own date, which alerts a year later.

A connection without a signing certificate gets no warning. The email goes to the stack's `SUPPORT_EMAIL_TO`.

## If CERSAI refuses a self-made certificate

We make each fund's certificate ourselves (self-signed, RSA 2048, 365 days). CERSAI's manual (4.2.9) says "a valid
Class II or III certificate must be uploaded", which Digio read as being about portal logins, not API signing. In
practice CERSAI accepted it for the first fund on live (its Test connection is Connected). If CERSAI ever refuses one
(at upload, at activation, or on the first lookup):

- The fund needs a Class 3 certificate in its own name issued as a **file** (`.pfx` or `.p12`), not on a USB token: the
  app signs unattended. CAs sell these as "document signer" certificates.
- Whoever holds the key can sign as the fund, so the fund should not reuse one it uses for filings.
- Convert the `.pfx` to PEM with `openssl pkcs12` (as in the PEM section of the infrastructure doc) and paste it into
  the connection. Nothing else changes.
- A key that can only live in a hardware module (HSM) can't be used: the app signs in Ruby with the PEM stored on the
  connection.

## When something breaks

| What users or ops see | Likely cause | Do |
|---|---|---|
| "CKYC isn't set up for this fund yet" | No connection, not Connected, or a UAT connection on production | Step 3 |
| Test connection: IP or signature error from CERSAI | Step 2 not approved or activated, wrong IP whitelisted, key expired or replaced | Check the portal with the fund; renew the key |
| "not reached" | Host or tinyproxy down, or wrong Server IP | [Infrastructure doc](ckyc_direct_infra_setup.md#when-something-breaks) |
| No OTP arrives, or "Auth Factor does not match" | The mobile typed in CapHive isn't the one on the CKYC record | Use the mobile on the record. If it is old, the investor updates their CKYC, or use KRA or manual entry |

To debug a lookup, grep `ckyc_direct.` in the Rails log: each request and CERSAI's answer are logged, including
investor data (OTP masked). `CKYC_LOG_EXCHANGES=false` turns this off.
