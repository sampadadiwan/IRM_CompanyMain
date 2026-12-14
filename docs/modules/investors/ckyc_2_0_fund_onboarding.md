# CKYC 2.0 on CapHive — what your team needs to do

<!-- General template. Per-client copies: ckyc_2_0_onboarding_exponentia.md -->

This guide is for the compliance officer at a fund that is starting CKYC 2.0 on CapHive. It lists what you do
with CERSAI, what you send us, and what we send you. CapHive does the rest.

> **You don't need any technical work or software.** CapHive creates everything technical for you, including
> the certificate files. Your part is: register with CERSAI, send us the codes CERSAI gives you, and upload on
> CERSAI's website the files we email you, exactly as they are.

## Why there is a set-up

Under CKYC 2.0, CERSAI's register only answers requests it can prove come from your institution. So before the
first CKYC lookup, three things must be true:

1. Your institution is registered with CERSAI for CKYC 2.0.
2. CERSAI has your institution's **certificates**. A certificate is a small file that works like an ID card: it
   lets CERSAI check that a request really comes from your institution. **CapHive creates these files for
   you** and emails them to you; you upload them on CERSAI's website.
3. CERSAI has approved the **IP address** (the internet address) of CapHive's CKYC server, which sends the
   requests on your behalf. CapHive gives you this address; you ask CERSAI to approve it.

CapHive runs the CKYC software for you, provided by our partner Digio, on a server dedicated to CKYC. CapHive
arranges and pays for the Digio software; you don't need a contract with Digio.

## Two rounds: test, then live

| Round | CERSAI register | CapHive site | Purpose |
|---|---|---|---|
| **1. Test (UAT)** | CERSAI's test register, with dummy records | CapHive's test site | Your team tries lookups and a registration without touching real investors |
| **2. Live** | CERSAI's real register | CapHive's live site | CKYC switched on for your real KYCs |

Each round has its own CERSAI login, its own certificates and its own server IP address. You repeat steps 1 to 5
below for each round.

## The steps

| # | Who | What | Typical time |
|---|---|---|---|
| 1 | **You** | Register your institution with CERSAI for CKYC 2.0 (test and live) | CERSAI's timeline |
| 2 | **You** | Send us your CERSAI codes and API login, securely (below) | Same day |
| 3 | CapHive | Sets up your CKYC service, **creates your 3 certificate files**, and emails them to you with our IP address | About a day |
| 4 | **You** | On CERSAI's website: upload the 3 files we sent, and ask CERSAI to approve our IP address | About 15 minutes, then CERSAI's review: usually several days |
| 5 | **You** | Tell us when CERSAI has approved both | — |
| 6 | CapHive | Test the connection to CERSAI and switch on CKYC for your fund | Same day |
| 7 | **You** | Tag your verifying officers in CapHive (below) | Minutes |
| 8 | **You** and CapHive | Test round only: try lookups and a registration with CERSAI's test records | A day or two |

## Step 1. Register with CERSAI for CKYC 2.0

Register your institution with CERSAI for CKYC 2.0 API access, for the **test (UAT)** environment first and then
**live**. If you already use CKYC 1.0 you have an FI code, but CKYC 2.0 still needs its own registration.

From CERSAI you receive, for each environment:

- your **FI code**;
- your **RE ID** (Reporting Entity ID);
- your **branch code** and **region code**;
- your **API login**: a **consumer key** and **consumer secret**.

For the test round, please also ask CERSAI for a few **test PANs** we can look up in their test register.

## Step 2. Send us your codes and API login

Send us the items from step 1 **through the secure channel we agree with you. Please don't send the consumer
key or secret by email or chat.** The FI code, RE ID, branch and region codes are not secret, but it's simplest to
send everything together.

We never need your **CERSAI portal** username or password. Those stay with you.

## Step 3. What we send you (CapHive creates these)

For each round, once we have your codes, **CapHive creates your certificate files** on our CKYC server and emails
you:

| What | Details |
|---|---|
| **3 certificate files** | `encryption_certificate.crt`, `signing_certificate.crt`, `mtls_certificate.crt` |
| **README.txt** | A short note saying which type to choose for each file on CERSAI's website, and the dates to enter |
| **Our server's IP address** | The address you ask CERSAI to approve, for example `15.252.207.43` |

You don't need to create, open or change these files. Save the email's attachments and upload them in step 4
**exactly as they are**.

These files are safe to email: they contain nothing secret. The secret part that goes with them stays on
CapHive's server and is never sent to anyone, including you.

## Step 4. On CERSAI's portal

Log in to CERSAI's CKYC website with your institution's own login, for the round's environment (test or live).
Only your institution can do this step: it is your CERSAI account, and we never ask for its password. Then:

1. Open **IP Whitelisting → Upload/Replace Public Key**.
2. Upload each of the 3 files we sent, one at a time, choosing this **Public Key Type** for each:

   | File | Public Key Type |
   |---|---|
   | `encryption_certificate.crt` | Encryption |
   | `signing_certificate.crt` | Signing |
   | `mtls_certificate.crt` | MTLS |

   When the portal asks for a **Validity Period From / To**, use the dates for that file in `README.txt`.
3. Ask CERSAI to approve ("whitelist") **our server's IP address** for your RE ID. Use the address from our email.

**Each certificate needs its own upload and its own approval, and so does the IP address.** CKYC won't work
until all four are approved. If CERSAI asks which certificate is loaded for your RE ID, the fingerprints are in
`README.txt`.

## Step 5. Tell us when it's approved

Email us when CERSAI confirms. We then test the connection from our side. If something is still missing (for
example one certificate not yet approved), we'll tell you exactly which.

## Step 7. Your verifying officers

Every CKYC registration must name the person at your fund who verified the investor's documents, with their
**designation**, **employee code** and **their own 14-digit CKYC number**. On CapHive:

1. Each verifying officer needs a CapHive user at your fund.
2. Your **company admin** opens the officer's user page, adds the tag **CkycOfficer**, and fills in the three CKYC
   fields shown (designation, employee code, CKYC number).
3. When your team prepares a KYC for CKYC registration, they pick the officer from that list.

When an officer leaves, deactivate their CapHive user (or remove the tag) and they stop being offered. Only a
company admin can make someone an officer.

## Your checklist

**Test round**

- [ ] Registered with CERSAI for CKYC 2.0 (test)
- [ ] Sent us: FI code, RE ID, branch code, region code, consumer key and secret (securely)
- [ ] Asked CERSAI for a few test PANs
- [ ] Received our email with the 3 certificate files, `README.txt` and our IP address (CapHive creates these)
- [ ] Uploaded the 3 files on CERSAI's test website, choosing the type and dates for each from `README.txt`
- [ ] Requested whitelisting of our IP address
- [ ] CERSAI approved all four; told us
- [ ] Verifying officers tagged **CkycOfficer** in CapHive by your company admin
- [ ] Tried lookups and a registration with your team

**Live round:** the same steps with CERSAI's live registration and login, and the certificates and IP address we
send you for the live site.

**Every year:** the certificates are valid for one year. About a month before they expire, CapHive creates new
ones and emails them to you; you upload them the same way as step 4.

## Questions

Write to **support@caphive.com**.
