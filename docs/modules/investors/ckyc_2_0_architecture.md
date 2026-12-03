# CKYC 2.0 — architecture: where it runs and how a request flows

> **Audience:** engineers and ops who need the runtime picture.
> **Related:** design and class-level detail in `openspec/changes/ckyc-2-0-digio/design.md`; business view in
> [ckyc_2_0_how_it_works.md](ckyc_2_0_how_it_works.md); operations in
> [ckyc_host_runbook.md](../../operations/ckyc_host_runbook.md); staging tests in
> [ckyc_staging_test_plan.md](../../operations/ckyc_staging_test_plan.md).

**In short:**
- CapHive never talks to CERSAI directly.
- Each fund gets its own copy of **Digio's CKYC 2.0 service**, running in Docker on a **CKYC host** that CapHive
  runs in the same India AWS stack. That copy holds the fund's CERSAI keys and does the CERSAI calls.
- The Rails app and Sidekiq call that copy over the private network with a per-fund API login.
- Lookups (search, OTP, download) are **synchronous**: the user waits on the page.
- Registrations are **asynchronous**. A job sends the registration, CERSAI takes hours, and a poll job reads the
  status every 5 minutes, backing off as the submission ages.

---

## 1. Deployment

```mermaid
flowchart LR
    classDef ours fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef digio fill:#fff3cd,stroke:#b8860b,color:#000
    classDef aws fill:#eceff1,stroke:#607d8b,color:#000
    classDef ext fill:#fde2e1,stroke:#c62828,color:#000

    U["Fund users and investors<br/>(browser)"]
    OPS["CapHive ops<br/>(SSH)"]

    subgraph AWS["AWS India stack (ap-south-1), one VPC"]
        ALB["ALB<br/>HTTPS"]:::aws
        subgraph APP["App servers (web_sg)"]
            WEB["Rails web<br/>controllers, Ckyc::Lookup, Ckyc::Client"]:::ours
            SQ["Sidekiq<br/>CkycSubmitJob, CkycStatusPollJob,<br/>CkycConsentDownloadJob, expiry jobs"]:::ours
        end
        DB[("MySQL (RDS)<br/>investor_kycs, kyc_datas,<br/>ckyc_connections, ckyc_identities,<br/>ckyc_submissions, ckyc_districts")]:::aws
        RD[("Redis<br/>Sidekiq queues + cron")]:::aws

        subgraph HOST["CKYC host: EC2, public subnet, Elastic IP (ckyc_host.py)"]
            subgraph F1["compose project ckyc-acme"]
                API1["Digio api-server<br/>container :1423 → host :1431"]:::digio
                UI1["Digio UI<br/>127.0.0.1:4231 only"]:::digio
            end
            subgraph F2["compose project ckyc-beta"]
                API2["Digio api-server<br/>host :1432"]:::digio
            end
            PG[("ckyc-postgres container<br/>DB per fund: ckyc_acme, ckyc_beta")]:::digio
            KEYS["/opt/ckyc/&lt;code&gt;/<br/>ckyc-properties.yml + private keys<br/>(encrypted data volume)"]:::digio
        end

        S3[("S3 caphive-ckyc-&lt;stack&gt;-&lt;region&gt;<br/>prefix ckyc/&lt;code&gt;/: Digio's file storage")]:::aws
        SQS[("SQS ckyc-&lt;stack&gt;-&lt;code&gt;<br/>Digio's outcome notifications<br/>(not read by the app yet)")]:::aws
        SSM[("SSM /ckyc/&lt;stack&gt;/...<br/>secrets used at provisioning")]:::aws
    end

    CERSAI["CERSAI CKYC 2.0<br/>registry (UAT or Live)"]:::ext
    ESIGN["E-sign provider<br/>(the fund's usual one)"]:::ext
    MAIL["Email (SES)"]:::ext

    U --> ALB --> WEB
    WEB --- DB
    SQ --- DB
    WEB --> RD --> SQ
    WEB -- "HTTP JSON, Basic auth<br/>private IP :1431-1499" --> API1
    SQ -- "HTTP JSON / multipart" --> API1
    SQ --> API2
    API1 --- PG
    API2 --- PG
    API1 --- KEYS
    API1 -- "IAM user ckyc-service" --> S3
    API1 -- "posts outcomes" --> SQS
    API1 -- "HTTPS + mTLS, signed and encrypted<br/>from the whitelisted Elastic IP" --> CERSAI
    API2 --> CERSAI
    WEB -- "consent form for signing" --> ESIGN
    ESIGN -- "signed callback" --> WEB
    SQ --> MAIL
    OPS -- "SSH tunnel via an app server" --> UI1
    SSM -. "provision_fund.sh reads" .-> HOST
```

**One host per stack.** Staging's host talks to CERSAI's **UAT** register (the app allows UAT connections there
through `CKYC_ALLOW_UAT=1`, A53). Production's host talks to **Live** only: production ignores that setting, so a UAT
connection there can be tested but never used (A54). The host exists only in ap-south-1. A DR failover to
ap-south-2 has no CKYC host and no CERSAI-approved address (open item).

Blue = CapHive code, amber = Digio's containers (we run them, we don't write them), grey = AWS services,
red = outside parties.

### Who talks to whom

| From → to | How | Auth | Notes |
|---|---|---|---|
| Browser → Rails | HTTPS via ALB | CapHive session | Unchanged |
| Rails web / Sidekiq → Digio api-server | HTTP, private IP, port per fund (1431–1499) | `Basic` API client id/secret from Admin › CKYC connections | Security group allows only `web_sg`. Address must be in `CKYC_ALLOWED_HOSTS` |
| Digio api-server → CERSAI | HTTPS over the internet | mTLS certificate plus signing and encryption certificates; CERSAI consumer key/secret | CERSAI whitelists the Elastic IP; the fund uploads the three `.crt` files on CERSAI's portal |
| Digio api-server → Postgres | Docker bridge (172.17.0.1) | Per-fund DB user | One database per fund |
| Digio api-server → S3 / SQS | AWS API | IAM user `ckyc-service-<stack>-<region>`, limited to `ckyc/*` and `ckyc-<stack>-*` | S3 is Digio's file storage. SQS is Digio's notification channel: it posts each outcome (approved, rejected, probable match, completed) and unsolicited record-change notices there. The app doesn't read either; see below |
| Ops → Digio UI | SSH tunnel to `127.0.0.1:<port+2800>` | Digio UI login | Only to create the API client and inspect |
| E-sign provider → Rails | Existing e-sign callback | Existing | A signed "CKYC Consent Form" triggers the download |

### S3 and SQS: Digio's, not the app's

Digio's setup requires both (AWS S3 + SQS, or Azure Blob + Service Bus). IRM-Infra creates them, and only Digio's
service user can reach them. **The app needs no access to either today.**

- **S3 (`caphive-ckyc-<stack>-<region>`, prefix `ckyc/<code>/`):** Digio's file storage. The app sends registration
  documents inside the multipart request and gets the record's images back in the download answer. It never reads
  or writes the bucket. Exactly what Digio keeps there (registration documents, downloaded images) is to be confirmed
  in the UAT run.
- **SQS (`ckyc-<stack>-<code>`):** the "webhook" in Digio's guide (§ 7.3–7.4). Digio posts each registration outcome
  there, and also **unsolicited notifications** when a person's record changes at the registry without the fund
  asking.
  - The app gets outcomes by calling `/customer/{ref}` every 5 minutes instead (design D5, assumption A2), so it
    doesn't read the queue. Unread messages expire after the queue's retention period (4 days by default). That's
    harmless.
  - **What we miss:** the unsolicited record-change notices. Polling can't see them. Reading them later means a
    consumer in the app (a Sidekiq cron job doing `ReceiveMessage` on the fund's queue), plus IAM permission for the
    app's role on `ckyc-<stack>-*`. That's the "SQS consumer, later" in D5.
  - The message format isn't documented. Look at real messages during the UAT run (staging test plan, Part 5).

### Where things are kept

| Thing | Where | Never |
|---|---|---|
| CERSAI private keys, consumer secret | On the CKYC host, `/opt/ckyc/<code>/` (encrypted volume). The keys are made there and exist nowhere else; the consumer secret is also kept in SSM | In the app DB, git, email |
| API client secret (app → Digio) | `ckyc_connections.api_client_secret` (encrypted column) | Shown back in Admin |
| Public certificates (`.crt`) | `ckyc_connections` (for the expiry check) and CERSAI's portal | — |
| Downloaded CKYC record | `kyc_datas.response` (api_version 2); calls logged with PAN and OTP masked | Photos in logs |
| Registration status, CKYC number | `ckyc_submissions`, mirrored on `ckyc_identities` | — |

---

## 2. Lookup with an OTP (synchronous)

The fund user clicks **KYC Actions → Fetch CKYC Data**. Everything happens inside the user's request.

```mermaid
sequenceDiagram
    autonumber
    actor M as Fund user
    participant IK as InvestorKycsController<br/>#fetch_ckyc_data
    participant SVC as CkycKraService
    participant LK as Ckyc::Lookup
    participant ID as CkycIdentity<br/>(fund + PAN)
    participant CL as Ckyc::Client
    participant DG as Digio api-server<br/>(fund's container)
    participant CR as CERSAI

    M->>IK: GET fetch_ckyc_data
    IK->>SVC: fetch_ckyc_data(kyc, create: true)
    Note over SVC: finds or creates the KycData row (api_version 2)
    IK->>SVC: search_ckyc_data_and_send_otp(row)
    SVC->>LK: start
    LK->>ID: fresh_reference_id (search from last 15 days?)
    alt no recent search
        LK->>CL: search(customer_ref, PAN)
        CL->>DG: POST .../ckyc/search
        DG->>CR: search by PAN
        CR-->>DG: matching records
        DG-->>CL: search_results
        Note over LK: several records → "choose a record" page, stop here
        LK->>ID: record_search!(reference_id)
    end
    alt consent already on file for this fund + PAN
        LK->>CL: initiate + download
        CL->>DG: POST .../download/initiate, then .../download
        DG->>CR: download (no OTP needed)
        DG-->>CL: full record
        LK-->>IK: downloaded → compare page
    else
        LK->>CL: initiate(reference_id)
        CL->>DG: POST .../ckyc/download/initiate
        DG->>CR: initiate download
        CR-->>M: OTP by SMS / email to the record's contacts
        DG-->>CL: mode OTP, request_id, masked contacts
        LK->>ID: record_otp_sent! (3 per 30 min, 90 s apart)
        IK-->>M: OTP screen
        M->>IK: PUT download_ckyc_with_otp (OTP, channel)
        Note over IK: KycDatasController → CkycKraService#get_ckyc_data → Lookup#download_with_otp
        LK->>CL: download(request_id, otp, channel)
        CL->>DG: POST .../ckyc/download
        DG->>CR: download with OTP
        CR-->>DG: record (details, addresses, images)
        DG-->>CL: record
        LK->>ID: record_download! (consent on file, CKYC number)
        IK-->>M: compare page → "Select CKYC Data" fills the KYC
    end
```

On failure:
- **Registry down** (timeout, 5xx, not JSON): the user sees "The CKYC registry isn't responding…" and the row is
  marked Unavailable.
- **Login refused** (401/403): the user sees "CKYC is not available for this fund…", ops get an email, and the
  connection is marked Failed.
- **Connection not usable:** no call is made at all.

## 3. Lookup without an OTP: the signed consent form (asynchronous)

When the record has no mobile number or email, Digio's initiate answers with no mode. CapHive then shows the
consent page.

```mermaid
sequenceDiagram
    autonumber
    actor M as Fund user
    actor S as Investor
    participant KD as KycDatasController
    participant LK as Ckyc::Lookup
    participant CD as Ckyc::ConsentDocuments
    participant ES as E-sign provider
    participant DOC as Document e-sign flow<br/>(WithESignatures)
    participant J as CkycConsentDownloadJob (Sidekiq)
    participant DG as Digio api-server
    participant CR as CERSAI

    M->>KD: POST send_ckyc_consent_form
    KD->>LK: open_consent("PHYSICAL") with the investor's DOB
    LK->>DG: POST .../download/initiate (consent_type PHYSICAL)
    DG-->>LK: request_id (kept in the call log)
    KD->>CD: create_and_send! (PDF in CERSAI's layout)
    CD->>ES: send for e-signing
    ES-->>S: email: sign the form
    S->>ES: signs
    ES-->>DOC: signed copy (existing callback)
    DOC->>CD: signature_completed → ConsentDocuments.signed
    CD->>J: perform_later(signed copy)
    J->>LK: download_with_form(base64 PDF)
    LK->>DG: POST .../ckyc/download (base64_file)
    DG->>CR: download with signed consent
    CR-->>DG: record
    DG-->>LK: record
    J-->>M: notification "CKYC record downloaded"
```

There are two other ways to give consent:
- **Uploaded form:** the fund uploads a wet-signed form tagged "CKYC Download Consent" and clicks **Use uploaded
  form**. This runs the same download straight away.
- **Face check:** the investor takes a live photo on their own KYC page. `consent_type FACEAUTH`, with the photo
  as `b64_photo`.

## 4. Registration, status and possible duplicates (asynchronous)

```mermaid
sequenceDiagram
    autonumber
    actor M as Fund user
    participant IK as InvestorKycsController<br/>#ckyc_register
    participant SB as Ckyc::Submit
    participant SUB as CkycSubmission
    participant SJ as CkycSubmitJob
    participant PJ as CkycStatusPollJob<br/>(cron, every 5 min)
    participant CL as Ckyc::Client
    participant DG as Digio api-server
    participant CR as CERSAI

    M->>IK: Register with CKYC
    IK->>SB: call
    Note over SB: checks: verified, individual, details ready,<br/>docs ≤ 440 KB, nothing in progress for this PAN
    SB->>SUB: create (waiting_to_send, next_poll_at +5 min)
    SB->>SJ: perform_later
    IK-->>M: "Submitted to CKYC…" (card: Sending to CKYC)
    SJ->>CL: search (only if none in last 15 days)
    SJ->>CL: register(payload, files) multipart
    CL->>DG: POST .../ckyc/register
    DG-->>CL: accepted (reference id)
    SJ->>SUB: mark_submitted!
    Note over DG,CR: Digio uploads to CERSAI and polls CERSAI itself (minutes to hours),<br/>and posts each outcome to SQS, which the app doesn't read (D5)
    DG->>CR: upload record + documents
    loop every 5 min (30 min after an hour, 2 h after a day)
        PJ->>CL: customer_status(customer_ref)
        CL->>DG: POST .../ckyc/customer/{ref}
        DG-->>CL: status
        PJ->>SUB: apply_digio_status!
    end
    alt SUCCESS with ckyc_no
        SUB->>SUB: registered → identity gets the CKYC number
        SUB-->>M: bell + email "CKYC registration complete"
    else REJECTED / VALIDATION_ERROR
        SUB-->>M: "Rejected" with the registry's reason → Fix and resubmit (new row)
    else AWAITING_DECISION_REQUEST
        PJ->>CL: probable_matches(ref)
        SUB-->>M: "Possible duplicate · decide by the deadline"
        M->>CL: This one / None of these (Ckyc::DecideMatch → decide)
        CL->>DG: POST .../probable_match/submit_decision
        Note over SUB: back to submitted, polling continues to SUCCESS
    end
```

How failures are handled:
- **Service unreachable when sending:** the submission stays "Waiting to send". The poll job resends it after 5,
  10, 20 and 40 minutes. After the 5th try it is **Failed**, and the user sees **Resubmit**.
- **Connection no longer usable while polling:** nothing is called, and the next check is scheduled later.
- **No decision within 15 days:** `CkycDecisionExpiryJob` marks the submission Failed.

An **update** follows the same path with `is_update_operation` and the CKYC number. It starts from **Update CKYC
record** on a registered person.

---

## 5. Scheduled jobs (India stacks only)

| Job | When | Does |
|---|---|---|
| `CkycStatusPollJob` | every 5 min | Resends waiting submissions and reads the status of submitted ones (each on its own back-off) |
| `CkycDecisionExpiryJob` | daily 03:15 IST | Fails possible-duplicate decisions past their deadline |
| `CkycCertificateExpiryJob` | daily 03:00 IST | Warns ops when a connection's certificate expires within 30 days |

They are scheduled only when `AWS_REGION` starts with `ap-south` (`config/initializers/sidekiq.rb`).
