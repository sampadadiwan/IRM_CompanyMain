# CKYC 2.0 — staging setup and test plan

How to stand up CKYC 2.0 on the staging India stack and test it end to end against Digio's and CERSAI's UAT
before it goes live. Design: `openspec/changes/ckyc-2-0-digio/design.md`. Day-to-day operations:
[ckyc_host_runbook.md](ckyc_host_runbook.md). What users see: `docs/user_guides/ckyc_user_guide.md`.

The longest wait is CERSAI approving the test fund's certificates (often several days), so ask for the
credentials in Part 1 first and build while you wait.

---

## Part 1 — Before you start

### What to ask for

| From | What | Used in |
|---|---|---|
| Digio | UAT API auth key (`Basic …`), **rotated** — the keys in `config-setup-2-0.zip` must not be used | Step 2.4 |
| Digio | The CKYC 2.0 Docker image names (API and UI) and the "DB Setup Migration Files" folder | Steps 2.3, 2.4 |
| Digio | Test PANs that exist in CKYC UAT, with their date of birth: one with a mobile/email, one with **no** mobile or email, one that returns **several** records, one that is **not** in CKYC | Part 4 |
| CERSAI (via Digio or the fund) | A UAT registration: RE ID, FI code, branch code, region code, consumer key and secret | Steps 2.2, 3.3 |
| CERSAI | Access to the UAT portal to upload certificates and whitelist an IP | Step 2.5 |

### Who does what

| Who | Does |
|---|---|
| CapHive ops / DevOps | Part 2 (host) and Part 3 (deploy, connect) |
| QA or a product person, signed in as a fund user | Part 4 (test scripts) |
| Someone with a phone or laptop camera, signed in as the investor | Test B5 (face check) |

### Test data in CapHive staging

- A fund entity, e.g. "CKYC Test Fund", with an **FI code** in its entity settings (CKYC can't be switched on
  without it).
- A fund user with KYC edit and approve rights ("the tester").
- For each test PAN: a stakeholder with an **individual** KYC whose PAN and date of birth match the UAT record.
- For registration: small scans — a photograph, a PAN card and a passport (or another proof of address), as JPG
  or PDF, **under 440 KB together**.
- One stakeholder user for the investor-side tests (face check, investor view).

---

## Part 2 — Set up the CKYC host

All of this is in IRM-Infra branch `ckyc-2-0-digio` (`ckyc_host.py`, `ckyc/provision_fund.sh`,
`ckyc/README.md`).

### 2.1 Create the host

```
cd IRM-Infra && git checkout ckyc-2-0-digio
pulumi stack select <staging India stack>
pulumi config set manage_ckyc_host true
pulumi config set ckyc_host_ami <Ubuntu 24.04 AMI id for ap-south-1>
pulumi preview      # expect only CKYC resources: host, Elastic IP + association, security group,
                    # S3 bucket (+ public-access block, encryption, versioning), IAM user + policy,
                    # IAM role + policy + instance profile. Nothing existing changes.
pulumi up
```

Note the outputs `ckyc_host_private_ip` and `ckyc_host_public_ip` (the Elastic IP CERSAI will whitelist).

Check: from a staging app server, `ssh ubuntu@<ckyc_host_private_ip>` works and `docker ps` runs.

### 2.2 Put the secrets in SSM

Never in files, tickets or chat. Replace `acme` with the test fund's short code.

```
# once per stack
aws iam create-access-key --user-name ckyc-service-staging-ap-south-1
aws ssm put-parameter --type SecureString --name /ckyc/staging/service_access_key_id     --value <AccessKeyId>
aws ssm put-parameter --type SecureString --name /ckyc/staging/service_secret_access_key --value <SecretAccessKey>
aws ssm put-parameter --type SecureString --name /ckyc/staging/postgres_password --value "$(openssl rand -hex 24)"

# per fund
for k in db_password fi_code branch_code region_code re_id consumer_key consumer_secret digio_auth_key; do
  aws ssm put-parameter --type SecureString --name /ckyc/staging/acme/$k --value '<value>'
done
```

(`db_password` can be `$(openssl rand -hex 24)`.)

### 2.3 Prepare the host

Copy `ckyc/provision_fund.sh` and Digio's "DB Setup Migration Files" folder to the host:

```
scp ckyc/provision_fund.sh ubuntu@<host>:/opt/ckyc/
scp -r "DB Setup Migration Files" ubuntu@<host>:/opt/ckyc/digio-sql
```

### 2.4 Provision the test fund

On the host, as `ubuntu`:

```
cd /opt/ckyc
STACK=staging AWS_REGION=ap-south-1 ./provision_fund.sh acme uat 1431
```

It starts the shared Postgres, creates the `ckyc_acme` database with Digio's schema, creates the SQS queue
`ckyc-staging-acme`, and prints the answers for Digio's setup script.

Then run Digio's interactive script with those answers (environment **UAT**, keys **generate**):

```
mkdir -p /opt/ckyc/acme/setup && cd /opt/ckyc/acme/setup
# copy Digio's config-setup-2-0 folder here (from Digio, with rotated keys)
./config-setup-2-0.sh
unzip deployment-output/digio-ckyc-2-0-api-server.zip -d /tmp/acme-out
# Digio's compose file must end up at /opt/ckyc/acme/api-server/docker-compose.yml:
# if the zip has its own top folder, move that folder's contents into api-server
mkdir -p /opt/ckyc/acme/api-server && cp -r /tmp/acme-out/*/. /opt/ckyc/acme/api-server/ 2>/dev/null || cp -r /tmp/acme-out/. /opt/ckyc/acme/api-server/
ls /opt/ckyc/acme/api-server/docker-compose.yml
```

Run the provisioning script again; it now starts the service as compose project `ckyc-acme` on port 1431,
with Digio's UI on localhost only:

```
cd /opt/ckyc && STACK=staging AWS_REGION=ap-south-1 ./provision_fund.sh acme uat 1431
cd /opt/ckyc/acme/api-server && ./preflight-check.sh && ./init-setup.sh
```

Then create the API client CapHive will use, in Digio's UI through an SSH tunnel:

```
ssh -L 4231:127.0.0.1:4231 ubuntu@<host>     # via an app server; then open http://localhost:4231
```

Cred Management → new API client. Keep its id and secret for step 3.3.

Check: `docker compose -p ckyc-acme ps` shows the containers up; from an app server
`curl -s -o /dev/null -w '%{http_code}' http://<host private IP>:1431/` answers (any HTTP code, not a timeout).

### 2.5 CERSAI approval

1. In the CERSAI UAT portal, IP Whitelisting → Upload/Replace Public Key: upload `portal-upload/encryption_certificate.crt`
   (Encryption), `signing_certificate.crt` (Signing) and `mtls_certificate.crt` (MTLS), with the validity dates in
   `portal-upload/README.txt`.
2. Ask CERSAI to whitelist the Elastic IP (`ckyc_host_public_ip`).
3. When they approve: `cd /opt/ckyc/acme/setup && ./config-setup-2-0.sh --verify-cersai` must print
   **SUCCESS**. (nginx 495 = MTLS certificate not approved yet.)

The private keys stay on the host. Only the three `.crt` files leave it.

---

## Part 3 — Deploy and connect the app

### 3.1 Deploy

Deploy IRM branch `ckyc-2-0-digio` to `staging_in`, then:

```
# app environment, then restart app and Sidekiq
CKYC_ALLOWED_HOSTS=<ckyc_host_private_ip>
CKYC_ALLOW_UAT=1        # staging only: lets the UAT connection be used (ignored in production)

bin/rails ckyc:import_districts              # dry run: 20,449 rows, 831 districts
EXECUTE=1 bin/rails ckyc:import_districts
```

Check: the Sidekiq cron page lists `CkycStatusPollJob` (every 5 minutes), `CkycCertificateExpiryJob` (daily) and `CkycDecisionExpiryJob` (daily).

### 3.2 Officers

Admin › Entity settings › the test fund › **CKYC officers**, one per line:

```
Neha Rao | Compliance Manager | EMP042 | 20023456789012
```

(name | designation | employee code | the officer's own CKYC number).

### 3.3 Connection

Admin › CKYC connections › **New CKYC connection**:

| Field | Value |
|---|---|
| Fund entity | the test fund |
| Environment | UAT (testing) |
| RE ID (CERSAI), Branch code, Region code | from CERSAI |
| Service URL | `http://<ckyc_host_private_ip>:1431` |
| API client ID / secret | from step 2.4 |
| Encryption / Signing / mTLS certificate (PEM) | paste the three `.crt` files |

Save, then **Test connection**.

| Expect | If not |
|---|---|
| Status **Connected**; the certificates table shows each "Valid until" date | "is not an allowed CKYC host" → `CKYC_ALLOWED_HOSTS` not set or app not restarted · Failed / login refused → wrong API client · timeout → service down or security group |

### 3.4 Switch on

On the test fund's permissions, switch on **Enable CKYC** (refused while the connection isn't Connected, or
without an FI code). With a UAT connection this needs `CKYC_ALLOW_UAT=1` from 3.1; otherwise it says "CKYC needs a
tested Live connection first".

---

## Part 4 — Test scripts

Sign in as the tester unless a test says otherwise. Each test lists what you should see. Tick the box when it
passes; note anything different (exact wording, screenshots) beside it. IDs in brackets are the business rules
in `openspec/changes/ckyc-2-0-digio/business-rules.md`.

**Status checks run every 5 minutes** for the first hour of a registration. To skip the wait, run on an app
server: `bin/rails runner 'CkycSubmission.in_progress.update_all(next_poll_at: Time.current); CkycStatusPollJob.perform_now'`
(the job only looks at submissions whose next check is due).

### A. Lookups

| # | Do | Expect |
|---|---|---|
| A1 [H4] | KYC with the PAN that has contacts → KYC Actions → **Fetch CKYC Data** | Banner "Found in the CKYC registry: [name] · KYC date dd/mm/yyyy." OTP screen lists the masked mobile and email |
| A2 [H5] | Ask Digio/the record holder for the OTP; pick Mobile or Email; enter it; **Submit** | "CKYC Data found for PAN: …"; the review page compares the KYC with the CKYC record |
| A3 [X8] | Repeat A1, enter a wrong OTP | "That OTP is not correct. Please check it with the investor and try again." |
| A4 [E17] | Click **Resend OTP** before 90 seconds, then three sends within 30 minutes | Resend disabled with a countdown; "N more OTPs can be sent in the next 30 minutes for this PAN"; the fourth is refused |
| A5 [H7] | After A2, look up the same PAN again on another KYC of that person at the fund (**Fetch CKYC Data**), or on the same KYC (**View CKYC Data** › **Re-fetch CKYC Data**) | No OTP: "Consent already on file: CKYC Data found for PAN: …" |
| A6 [E7] | PAN with several records → Fetch CKYC Data | "Choose the investor's CKYC record" with each record; no OTP sent until you pick one and click **Use this record** |
| A7 [E8] | PAN not in CKYC | "No CKYC record was found for PAN …" |
| A8 [H6] | On the review page, **Select CKYC Data** | KYC fields filled from CKYC; PAN card image added as an Upload Pan Card document |

### B. Consent without an OTP

Use the PAN with no mobile or email.

| # | Do | Expect |
|---|---|---|
| B1 [E21] | Fetch CKYC Data | Consent page: "CKYC has no mobile number or email for [name] …"; **Send consent form to investor**; no live-photo option for a fund user |
| B2 [H14] | **Send consent form to investor** | "A CKYC consent form was sent to [email] for e-signing …"; a document "CKYC consent form - [name]" (tag "CKYC Consent Form") on the KYC with the investor's name, DOB, PAN and CKYC reference |
| B3 [H15] | The investor e-signs it (staging e-sign provider) | Within a minute the tester is told "CKYC record downloaded for [name]"; the record is on the KYC |
| B4 [E22] | Instead of B2: upload a wet-signed form on the KYC with tag **CKYC Download Consent**, then Fetch CKYC Data → **Use uploaded form** | The record downloads |
| B5 [H13] | Sign in as the investor, open their own KYC, Fetch CKYC Data → **Take a live photo** (real camera) | Camera opens; after the photo, "CKYC Data found for PAN: …". A poor photo: "The photo didn't match the registry's record …" |

### C. Registration details and registering

Use a verified individual KYC whose PAN is **not** in CKYC (from A7), with the small scans attached.

| # | Do | Expect |
|---|---|---|
| C1 [H19] | Open the KYC (verified, CKYC details not filled yet) | **CKYC registry** card under Contact & Banking: "Not registered", "Complete the CKYC details, then register.", **Edit CKYC details**. **Register with CKYC** appears only once the details are complete (C5) |
| C2 [H16] | **Edit CKYC details** | Form pre-filled from KRA / the KYC; officer list shows the fund's officers |
| C3 [E24] | Set state Gujarat with a Maharashtra pincode; save | "CKYC details saved. Still needed: Pincode … is not in a Gujarat district" |
| C4 [E28] | Type a pincode | District list narrows; a pincode with one district fills state and district |
| C5 [H17] | Complete the form (photo, PAN card, proof of address picked from the KYC's documents); save | "CKYC details saved. Ready to register." |
| C6 [X16] | Pick documents over 440 KB together; **Register with CKYC** | "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration must be under 440 KB together…"; nothing sent |
| C7 [H20] | With small documents, **Register with CKYC** | "Submitted to CKYC. The registry usually answers within a few hours; you'll be notified." Card at once: "Sending to CKYC" ("CapHive is sending it to the CKYC service now…"); refresh after a minute: "Submitted · Awaiting registry", "Sent dd/mm/yyyy by [your name]" |
| C8 [E35] | Open another KYC of the same PAN and try to register | "A CKYC submission for this person is already in progress." |
| C9 [H21] | Wait for (or run) the status check until CKYC answers | Card **Registered** + "CKYC [14 digits]"; bell notification and email "CKYC registration complete for [name]: [number]"; the number shows on every KYC with that PAN |
| C10 [X15] | If CKYC rejects instead | Card **Rejected** with the registry's reason; email "CKYC registration rejected for [name]"; **Fix and resubmit** |
| C11 [E30] | A non-individual KYC | No register button; "Registering companies, trusts and other entities is not available yet" |
| C12 [H27, H23] | KYC list | **CKYC** column; **New KYC → CKYC: Not registered** lists verified KYCs not in the registry |
| C13 [X20] | Sign in as the investor during C7–C9 | Their KYC shows "Under review by [fund]", then "CKYC [number]"; no register, update or decide buttons |

### D. Possible duplicates and updates

D1–D3 need a person close to an existing UAT record (ask Digio which test data triggers a probable match).

| # | Do | Expect |
|---|---|---|
| D1 [H24] | Register the near-duplicate; run the status check | Card **Possible duplicate** + "Decide by [date]" + **Review possible duplicates**; the page lists your investor first ("Your investor") and each match with photo, name, father/spouse, age, gender, masked contacts, match % |
| D2 [H25] | **This one** on the right record | Back on the KYC: submitted again; later **Registered** with that record's CKYC number |
| D3 [E41] | Another near-duplicate: **None of these — register as new** | Later **Registered** with a new number |
| D4 [H26] | On a registered person (C9): change the permanent address, verify the KYC again → **Update CKYC record** | "Submitted …"; later card **Updated** |
| D5 [E44] | Two verified KYCs of the same PAN with different addresses → **Update CKYC record** | "These KYCs differ: Permanent address …" with both addresses side by side, the newest highlighted; **Send update from KYC #N** |
| D6 [E43] | **Update CKYC record** with nothing changed | Card "No changes to send" (record what CKYC actually answers — assumption A46) |

### E. Failures and recovery

| # | Do | Expect |
|---|---|---|
| E1 | On the host: `docker compose -p ckyc-acme stop`; Fetch CKYC Data | "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it." |
| E2 [X17] | Service still stopped: **Register with CKYC** | Card "Waiting to send"; retried on later checks (5, 10, 20, 40 min); after the 5th try **Failed** → **Resubmit**. Start the service before the 5th to see it go through |
| E3 [X5] | In Digio's UI delete the API client (or change its secret); Fetch CKYC Data | "CKYC is not available for this fund right now. Please contact support."; ops get "CKYC login refused for [fund]"; connection shows Failed. Restore: new client, edit the connection, Test |
| E4 [X3] | Admin: set Service URL to `http://169.254.169.254` | "Service URL is not an allowed CKYC host" |
| E5 [X25] | A fund user without KYC approve rights | No **Register with CKYC** / **Update CKYC record** buttons; posting to them directly is refused |
| E6 [X24] | A user of another fund opens a submission's possible-duplicates URL | "Access Denied" |

---

## Part 5 — What to record

The UAT run is where Digio's real answers replace our assumptions. For each, write what actually happened in
the "Seen in UAT" column and raise a ticket when it differs; each is a small code change.

| Assumption | What we assumed | Seen in UAT |
|---|---|---|
| A36 | Digio attaches CERSAI's undertaking template when we send none | |
| A39 | Probable matches come from Digio's matches API with photo, name, age, contacts, match % | |
| A44 | "Mobile / Email" on the OTP screen is the channel the OTP arrived on, and Digio accepts it as sent | |
| A46 | An update with nothing to change ends SUCCESS with a remark like "no changes" | |
| A2 / D5 | The app polls `/customer/{ref}` and doesn't read the SQS queue. Record the format of the messages Digio posts to `ckyc-staging-<code>` (AWS console › SQS › Poll for messages, without deleting them), and whether unsolicited record-change notices arrive | |
| S3 | Digio's file storage. Record what it writes under `ckyc/<code>/` (registration documents? downloaded images?) and whether it ever deletes them | |
| A52 | SUCCESS carries the CKYC number as `ckyc_no` (if not, the card stays "Awaiting registry" with the note "Registered by CKYC; waiting for the CKYC number") | |
| Status words | Digio's statuses match design ⑧ (INIT … SUCCESS, AWAITING_DECISION_REQUEST, CONFIRM_MATCH) | |
| Infra | Digio's compose services are `api-server` and `ui`, API on 1423 and UI on 4200 inside the container | |

Also note: how long CKYC took to answer a registration, and any message that confused the tester.

---

## Part 6 — Sign-off

- [ ] Host, connection and Test connection: Connected (Parts 2–3)
- [ ] Lookups A1–A8 pass
- [ ] Consent B1–B5 pass, including the face check on a real device
- [ ] Registration C1–C13 pass, with at least one real CKYC number issued in UAT
- [ ] Duplicates and updates D1–D6 pass, or the ones Digio's test data can't trigger are noted
- [ ] Failures E1–E6 pass
- [ ] Part 5 filled in; tickets raised for every difference
- [ ] Production steps reviewed: `post_deploy_steps/ckyc-2-0-digio.md`
