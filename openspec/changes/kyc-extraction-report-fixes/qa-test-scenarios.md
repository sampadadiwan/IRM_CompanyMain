# KYC Extraction Report — QA Test Scenarios

**Branch:** `fix/kyc-extraction-report-fixes` | **Date:** December 2026

---

> **Setup:** Login as fund manager on entity with KYC Doc Extractor enabled (agent with `validate_documents: true`).
>
> **Prompt fix:** Before testing, update the **Nominee** prompt in the CML extraction rules from
> `"How many nominees are listed in this document? Return only the number: 1, 2, or 3"`
> to: `"How many nominees are listed in this document? Return only one of these exact values: 1, 2, or 3. If there are no nominees, return an empty string."`

---

## S1 — Upload Tax ID only (XV-only rules)

1. Create a new individual KYC. Save it blank.
2. Type by hand: PAN = `ABCDE1234F`, Full Name = `Test User`, DOB = `01-01-1990`.
3. Upload a valid Tax ID document (PAN card image).
4. Wait for extraction to complete.
5. Click **Save**.
6. Check field tooltips and Extraction Report tab.

**EXPECTED:**

- PAN, Full Name, DOB show badges (Verified or Mismatch)
- Field badge = grey **"Pre-filled"** (not blue "Extracted")
- Tooltip Source = **"Pre-filled"** (not "Upload Tax ID")
- Report Source column = **"Pre-filled"**
- No entries for bank fields, address, nominees (no CML uploaded)
- No noise "Pre-filled" rows for fields without XV results

---

## S2 — Upload valid Cancelled Cheque only (Extraction + XV)

1. Create a new individual KYC. Save it blank.
2. Upload a valid cancelled cheque image.
3. Wait for extraction to complete.
4. Check form — bank fields should be filled by agent.
5. Click **Save**.
6. Check tooltips and Extraction Report.

**EXPECTED:**

- Bank Name, Branch, Account Type, Account Number, IFSC filled by agent
- Field badge = blue **"Extracted"**
- Tooltip Source = **"Extracted from Cancelled Cheque"**
- Report Source column = **"Extracted from Cancelled Cheque"**
- No entries for PAN/Name/DOB (Tax ID not uploaded)
- XV against CML won't run (CML not uploaded) — no noise entries

---

## S3 — Upload invalid Cancelled Cheque (Invalid Doc)

1. Create a new individual KYC. Save it blank.
2. Upload a **wrong document** as Cancelled Cheque (e.g. payment instruction PDF).
3. Wait for extraction to complete.
4. Check form — bank fields should stay **blank**.
5. Check field badges — should show "Invalid Doc".
6. Go to Extraction Report tab.

**EXPECTED:**

- "1 Invalid Doc" pill visible in report
- Bank fields remain **blank** (agent did not write values from invalid document)
- No "Extracted from Cancelled Cheque" entries
- No "Pre-filled" noise entries

---

## S4 — Full flow: Tax ID + Cancelled Cheque + CML (All docs)

1. Create a new individual KYC. Save it blank.
2. Upload valid Tax ID, valid Cancelled Cheque, and CML.
3. Wait for extraction to complete.
4. Check form — note which fields were filled by agent.
5. Type PAN, Full Name, DOB by hand (if not extracted).
6. Click **Save**.
7. Check Extraction Report — all tabs (Mismatches, Partial Matches, Verified, Extracted).

**EXPECTED:**

- PAN/Name/DOB: grey **"Pre-filled"** badge, Source = **"Pre-filled"**, XV against Tax ID
- Bank fields: blue **"Extracted"** badge, Source = **"Extracted from Cancelled Cheque"**, XV against CML
- CML fields (Dp, Client, Esign Emails): blue **"Extracted"** badge, Source = **"Extracted from CML"**
- Report columns say **"KYC Record Value"** and **"Source"** (not "Extracted Value" / "Source Doc")
- Mixed sources visible per-row in the same table
- No noise entries for blank fields

---

## S5 — Invalid cheque + manual bank entry (Invalid + Pre-filled)

1. Create a new individual KYC. Save it blank.
2. Upload valid Tax ID and a **wrong document** as Cancelled Cheque.
3. Wait for extraction — bank fields should stay blank.
4. Type PAN, DOB by hand.
5. Type bank fields by hand: Bank Name = `HDFC Bank`, Account = `1234567890`, IFSC = `HDFC0001234`.
6. Click **Save**.
7. Check Extraction Report.

**EXPECTED:**

- "1 Invalid Doc" pill visible
- PAN/DOB: **"Pre-filled"** with XV from Tax ID (Verified/Mismatch)
- Bank fields should NOT appear as "Pre-filled" in report (no CML for XV, invalid cheque)
- No noise entries for bank fields

---

## S6 — Extraction Report visible for investor

1. Use a KYC that has extraction results (e.g. from S2 or S4).
2. Log in as the **investor** who owns this KYC.
3. Navigate to the KYC show page.
4. Click "View Extraction Report" link.

**EXPECTED:**

- Extraction Report tab is **visible** (not hidden)
- Report content matches what FM sees
- Link navigates to the report tab (not just the show page)

---

## S7 — Replace invalid doc with valid one (Re-upload)

1. Start from S3 (invalid cheque uploaded, bank fields blank).
2. Replace the invalid cheque with a **valid** cancelled cheque image.
3. Wait for extraction to run again.
4. Check bank fields and tooltips.
5. Click **Save**, then check Extraction Report.

**EXPECTED:**

- Bank fields now filled by agent
- "Invalid Doc" badge replaced with blue **"Extracted"** badge
- Tooltip Source = **"Extracted from Cancelled Cheque"**
- Report shows bank fields with Source = **"Extracted from Cancelled Cheque"**

---

## S8 — CML extraction + Nominee prompt fix

1. Update nominee count extraction prompt in agent config (see Prompt fix above).
2. Upload CML document.
3. Wait for extraction — DP, Client, nominee fields extracted.
4. Check tooltips.
5. Click **Save**, then check Extraction Report.

**EXPECTED:**

- DP, Client fields: Source = **"Extracted from CML"**
- Nominee count = `""` (empty) if no nominees (not "0")
- Nominee count tooltip Source = **"Extracted from CML"** (not "Pre-filled")

---

## Badge Reference

| Badge | Color | When |
|---|---|---|
| **Extracted** | Blue (`bg-info`) | Agent read the value from a document (`value_source = "document"`) |
| **Pre-filled** | Grey (`bg-secondary`) | Value was already on the form — typed, CKYC, FM pre-fill (`value_source = "form"`) |
| **Verified** | Green (`bg-success`) | Cross-verification matched |
| **Mismatch** | Red (`bg-danger`) | Cross-verification found a difference |
| **Partial Match** | Yellow (`bg-warning`) | Cross-verification partially matched |
| **Stale Doc** | Yellow (`bg-warning`) | Document exceeds max age |
| **Invalid Doc** | Red (`bg-danger`) | Document validation failed (wrong document type) |
| **Fresh Doc** | Green (`bg-success`) | Document is within freshness window |
