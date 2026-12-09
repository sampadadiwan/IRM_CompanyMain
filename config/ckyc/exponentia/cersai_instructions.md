# CKYC through CapHive: what we need from you on the CERSAI portal

CapHive will look up and download your investors' KYC records from the Central KYC Registry (CERSAI) on your
behalf, under your own CKYC registration. For that, CERSAI must trust our server. You do this on the CERSAI portal
in two short steps: you upload a certificate we send you, and you whitelist our server's IP address. We test on
CERSAI's testbed first, then go live.

## What we need from you first

Please send us:
1. Your **legal name** exactly as registered with CERSAI.
2. Your **FI code** (the same on the testbed and the live portal).
3. Your **region code** and **branch code**.
4. The **user ID of your maker** (the Institutional Admin who will submit the upload).
5. Confirmation that both your **Institutional Admins** (maker and checker) can log in to the **testbed** portal,
   `https://testbed.ckycindia.in`, with their Class 3 DSC, and open User Management › Upload Public Key.

If a testbed login no longer works (an admin has left, a DSC or password has changed), reset it from the testbed
login screen or contact the CKYC helpdesk. A replaced admin goes through Institution Admin Request (User
Management), which CERSAI approves.

## Step 1: the testbed (first)

We send you a certificate file, `exponentia_public_key.cer`, and our server's IP address: **`43.204.198.206`**.

1. Your **maker** logs in to `https://testbed.ckycindia.in` with their DSC.
2. Go to **User Management › Upload Public Key**.
3. Tick the **undertaking**. It must be confirmed on every day this page is used; the confirmation is emailed to
   your Nodal Officer.
4. Click **Enable** (this turns on API access).
5. Upload `exponentia_public_key.cer`.
6. Enter the IP address **`43.204.198.206`**.
7. Click **Submit**. The request goes to your checker.
8. Your **checker** logs in, opens the request and clicks **Approve**.
9. Please tell us once it is approved, and send us one or two **test records** on the testbed (CKYC number or PAN
   with date of birth) whose registered mobile number we can receive the OTP on.

CERSAI may take a few days to activate it. We test as soon as it is active.

## Step 2: the live portal (after the testbed works)

The same steps on the live portal, `https://www.ckycindia.in`, with **the same certificate file**. This time enter
**both** IP addresses we send you, **`43.204.198.206`** and **`<production IP>`**, in the same request, so a single
maker and checker approval covers both. Please tell us once it is approved.

## Good to know

- The certificate file is public: it is safe to receive and keep by email. The matching private key stays on our
  server and never leaves it.
- The certificate is valid for one year, until **`<expiry date>`**. We send you a new one before then, and you
  upload it the same way.
- Every live download is charged by CERSAI to your registration, as when you download directly. Testbed
  downloads are free.
- You do not need SFTP, the Application Integration Services form, or a second server. Those are for
  registering and bulk-downloading KYCs; CapHive only searches and downloads with the investor's OTP.

Questions: reply to this email and we will help.
