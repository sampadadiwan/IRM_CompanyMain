# CKYC 2.0 on CapHive — what Exponentia needs to do

This guide is for Exponentia's compliance officer. It lists what Exponentia does with CERSAI, what Exponentia
sends CapHive, and what CapHive sends Exponentia. CapHive does everything else.

> **Exponentia doesn't need any technical work or software.** CapHive creates everything technical, including
> the certificate files. Exponentia's part is: register with CERSAI, send CapHive the codes CERSAI gives it, and
> upload on CERSAI's website the files CapHive emails, exactly as they are.

## Why there is a set-up

Under CKYC 2.0, CERSAI's register only answers requests it can prove come from Exponentia. So before the first
CKYC lookup, three things must be true:

1. Exponentia is registered with CERSAI for CKYC 2.0.
2. CERSAI has Exponentia's **certificates**. A certificate is a small file that works like an ID card: it lets
   CERSAI check that a request really comes from Exponentia. **CapHive creates these files** and emails them to
   Exponentia; Exponentia uploads them on CERSAI's website.
3. CERSAI has approved the **IP address** (the internet address) of CapHive's CKYC server, which sends the
   requests on Exponentia's behalf. CapHive gives Exponentia this address; Exponentia asks CERSAI to approve it.

## Who does what

| Who | What they do |
|---|---|
| **Exponentia** | Registers with CERSAI for CKYC 2.0. Sends CapHive its CERSAI codes. Uploads the certificate files on CERSAI's website and asks CERSAI to approve CapHive's IP address. Names its verifying officers. |
| **CapHive** | Runs Exponentia's CKYC service on a server dedicated to CKYC. Creates the certificate files. Tests the connection and switches CKYC on in CapHive. Arranges and pays for Digio. |
| **Digio** (CapHive's software partner) | Supplies the CKYC software and Exponentia's licence for it **to CapHive**, for the test round and for Live, plus CERSAI's technical files for Live. **Exponentia has nothing to sign, pay, send or do with Digio.** If Exponentia's team gets stuck on CERSAI's website, CapHive can ask Digio to walk them through the screens. |
| **CERSAI** | Registers Exponentia for CKYC 2.0, issues its codes, and reviews and approves the certificates and the IP address. |

## Two rounds: test, then live

| Round | CERSAI register | CapHive site | Purpose |
|---|---|---|---|
| **1. Test (UAT)** | CERSAI's test register, with dummy records | CapHive's test site | Exponentia's team tries lookups and a registration without touching real investors |
| **2. Live** | CERSAI's real register | CapHive's live site | CKYC switched on for Exponentia's real KYCs |

Each round has its own CERSAI login, its own certificates and its own server IP address. Exponentia repeats
steps 1 to 5 below for each round.

## The steps

| # | Who | What | Typical time |
|---|---|---|---|
| 1 | **Exponentia** | Registers with CERSAI for CKYC 2.0 (test and live) | CERSAI's timeline |
| 2 | **Exponentia** | Sends CapHive its legal name, CERSAI codes and API login, securely (below) | Same day |
| 3 | CapHive | **Creates Exponentia's 3 certificate files** and emails them to Exponentia with CapHive's IP address | About a day after the legal name |
| 3 | CapHive and Digio | CapHive gets Exponentia's Digio licence (and, for Live, CERSAI's Live technical files) from Digio, and sets up Exponentia's CKYC service | Arranged by CapHive; nothing for Exponentia to do |
| 4 | **Exponentia** | On CERSAI's website: uploads the 3 files CapHive sent, and asks CERSAI to approve CapHive's IP address | About 15 minutes |
| 4 | CERSAI | Reviews and approves each certificate and the IP address | CERSAI's timeline, usually several days |
| 5 | **Exponentia** | Tells CapHive when CERSAI has approved all four | — |
| 6 | CapHive | Tests the connection to CERSAI and switches on CKYC for Exponentia | Same day |
| 7 | **Exponentia** | Tags its verifying officers in CapHive (below) | Minutes |
| 8 | **Exponentia** and CapHive | Test round only: try lookups and a registration with CERSAI's test records | A day or two |

## Step 1. Exponentia registers with CERSAI for CKYC 2.0

Exponentia registers with CERSAI for CKYC 2.0 API access, for the **test (UAT)** environment first and then
**live**. If Exponentia already uses CKYC 1.0 it has an FI code, but CKYC 2.0 still needs its own registration.

Please use Exponentia's **legal name** exactly as registered with CERSAI: CapHive puts it inside the certificate
files.

From CERSAI, Exponentia receives, for each environment:

- its **FI code**;
- its **RE ID** (Reporting Entity ID);
- its **branch code** and **region code**;
- its **API login**: a **consumer key** and **consumer secret**.

For the test round, Exponentia also asks CERSAI for a few **test PANs** that CapHive can look up in CERSAI's test
register.

## Step 2. Exponentia sends CapHive its codes and API login

Exponentia sends CapHive its legal name and the items from step 1 **through the secure channel agreed with CapHive. The consumer
key and secret must not be sent by email or chat.** The FI code, RE ID, branch and region codes are not secret,
but it's simplest to send everything together.

CapHive never needs Exponentia's **CERSAI website** username or password. Those stay with Exponentia.

## Step 3. What CapHive sends Exponentia (CapHive creates these)

For each round, **CapHive creates Exponentia's certificate files** on its CKYC server and emails Exponentia. CapHive
only needs Exponentia's legal name for this, so the files can go out before the other codes arrive:

| What | Details |
|---|---|
| **3 certificate files** | `encryption_certificate.crt`, `signing_certificate.crt`, `mtls_certificate.crt` |
| **README.txt** | A short note saying which type to choose for each file on CERSAI's website, and the dates to enter |
| **CapHive's server IP address** | The address Exponentia asks CERSAI to approve. Test round: `15.252.207.43`. Live round: `13.205.124.121` |

Exponentia doesn't need to create, open or change these files. Save the email's attachments and upload them in
step 4 **exactly as they are**.

These files are safe to email: they contain nothing secret. The secret part that goes with them stays on
CapHive's server and is never sent to anyone, including Exponentia.

## Step 4. On CERSAI's website

Exponentia's compliance officer logs in to CERSAI's CKYC website with Exponentia's own login, for the round's
environment (test or live). Only Exponentia can do this step: it is Exponentia's CERSAI account, and CapHive
never asks for its password. Then:

1. Open **IP Whitelisting → Upload/Replace Public Key**.
2. Upload each of the 3 files CapHive sent, one at a time, choosing this **Public Key Type** for each:

   | File | Public Key Type |
   |---|---|
   | `encryption_certificate.crt` | Encryption |
   | `signing_certificate.crt` | Signing |
   | `mtls_certificate.crt` | MTLS |

   When the website asks for a **Validity Period From / To**, use the dates for that file in `README.txt`.
3. Ask CERSAI to approve ("whitelist") **CapHive's server IP address** for Exponentia's RE ID. Use the address
   from CapHive's email.

**Each certificate needs its own upload and its own approval, and so does the IP address.** CKYC won't work
until all four are approved. If CERSAI asks which certificate is loaded for Exponentia's RE ID, the fingerprints
are in `README.txt`.

## Step 5. Exponentia tells CapHive when it's approved

Exponentia emails CapHive when CERSAI confirms. CapHive then tests the connection. If something is still missing
(for example one certificate not yet approved), CapHive tells Exponentia exactly which.

## Step 6. CapHive switches CKYC on

CapHive tests the connection from its CKYC server to CERSAI, then switches CKYC on for Exponentia in CapHive: first
on CapHive's test site, then, after the Live round, on the live site.

## Step 7. Exponentia's verifying officers

Every CKYC registration must name the person at Exponentia who verified the investor's documents, with their
**designation**, **employee code** and **their own 14-digit CKYC number**. On CapHive:

1. Each verifying officer needs a CapHive user at Exponentia.
2. Exponentia's **company admin** opens the officer's user page, adds the tag **CkycOfficer**, and fills in the
   three CKYC fields shown (designation, employee code, CKYC number).
3. When Exponentia's team prepares a KYC for CKYC registration, they pick the officer from that list.

When an officer leaves, Exponentia's company admin deactivates their CapHive user (or removes the tag), and they
stop being offered. Only a company admin can make someone an officer.

## Exponentia's checklist

**Test round**

- [ ] Exponentia registered with CERSAI for CKYC 2.0 (test)
- [ ] Sent CapHive: legal name, FI code, RE ID, branch code, region code, consumer key and secret (securely)
- [ ] Asked CERSAI for a few test PANs
- [ ] Received CapHive's email with the 3 certificate files, `README.txt` and the IP address (CapHive creates these)
- [ ] Uploaded the 3 files on CERSAI's test website, choosing the type and dates for each from `README.txt`
- [ ] Asked CERSAI to approve CapHive's IP address
- [ ] CERSAI approved all four; told CapHive
- [ ] Verifying officers tagged **CkycOfficer** in CapHive by Exponentia's company admin
- [ ] Tried lookups and a registration with Exponentia's team

**Live round:** the same steps with CERSAI's live registration and login, and the live certificate files and IP
address CapHive sends.

**Every year:** the certificates are valid for one year. About a month before they expire, CapHive creates new
ones and emails them to Exponentia; Exponentia uploads them the same way as step 4.

## Questions

Exponentia's team can write to **support@caphive.com**.
