# KYC Doc Extractor Agent — User Guide

## What This Agent Does

The **KYC Doc Extractor Agent** automates KYC form filling by reading uploaded documents and extracting field values using AI. When an investor (or RM) uploads documents through the doc-first wizard, the agent:

1. **Extracts** field values from each document (e.g., PAN number from a PAN card, name, address, etc.)
2. **Pre-fills** the KYC form with the extracted values
3. **Cross-verifies** (optional) — extracts the same field from a second document and compares values to catch mismatches
4. **Checks document freshness** (optional) — flags documents that are older than a specified age limit

The form then shows inline indicators next to each field:
- **Verified** (green) — extracted and cross-verified successfully, values match
- **Mismatch** (red) — cross-verification failed, values from two documents don't match
- **Stale Doc** (yellow) — document is older than the allowed age limit
- **Extracted** (blue) — value was extracted but no cross-verification was configured

A summary banner at the top of the form shows counts: total fields extracted, mismatches found, and documents flagged as stale.

---

## New Features Added

### Cross-Document Verification
Previously the agent only extracted values from documents. Now, for any extraction rule, you can enable **cross-verification** — the agent will extract the same field from a **second** document and compare both values. If they don't match, the field is flagged as a **Mismatch** on the KYC form.

**Example:** PAN is extracted from the PAN card. Cross-verification is enabled against the CML document. If the PAN in the CML doesn't match the PAN on the PAN card, the field shows a red "Mismatch" badge. The RM can click the badge to see both values.

### Document Freshness Check
For any extraction rule, you can enable a **document age limit**. The agent asks the AI to find the date on the document, then checks if the document is older than the specified number of months. If the AI can't find a date, it falls back to the upload date.

**Example:** Board Resolution must be less than 6 months old. If someone uploads a Board Resolution from 10 months ago, the fields extracted from it are flagged as "Stale Doc" in yellow.

---

## Prerequisites

Before setting up the agent, ensure the following:

### 1. KYC Form Types Must Exist
Your entity must have KYC form types (`IndividualKyc` and/or `NonIndividualKyc`) configured.

### 2. Custom Document Fields Must Exist
Standard documents (Tax ID, Address Proof, Correspondence Address Proof) are always available. For additional documents (CML, Board Resolution, Passport, Cancelled Cheque, etc.), you need to create **File-type FormCustomFields** on the KYC form:

**How to create a custom document field:**
1. Go to **Settings → Customize Forms**
2. Select the relevant KYC form (e.g., IndividualKyc)
3. Click **Add Field**
4. Set:
   - **Field Type:** `File`
   - **Label:** The document name exactly as you want it to appear (e.g., `Upload CML`, `Upload Board Resolution`, `Upload Cancelled Cheque`)
   - **Name:** A machine-friendly name (e.g., `upload_cml`)
   - **Help Text:** Optional instructions (e.g., "Please upload a certified copy of the CML")
5. Save the form

> **Important:** The label you give the custom field is exactly what appears in the doc-first wizard upload page and in the agent config dropdowns. Use clear, descriptive names like "Upload CML" or "Upload Board Resolution".

---

## Setting Up the Agent

### Step 1: Create or Edit the Agent

1. Navigate to **Support Agents** (from the sidebar or admin menu)
2. Click **New Agent** (or edit the existing KYC Doc Extractor agent)
3. Fill in:
   - **Name:** `KYC Doc Extractor` (or your preferred name)
   - **Agent Type:** `KycDocExtractorAgent`
   - **Category:** `Onboarding`
   - **Form Type:** Select your KYC form type
   - **Enabled:** Check to enable
   - **With Steps:** Check to enable the doc-first wizard UI

### Step 2: Set Overwrite Mode

At the top of the configuration section, choose the **Overwrite Mode**:

| Mode | Behaviour |
|------|-----------|
| **Blank Only** (default) | Only fills fields that are currently empty. If a field already has a value, it's skipped. |
| **Always** | Overwrites existing field values with newly extracted values every time. |

**Recommendation:** Use **Blank Only** for production. Use **Always** only during testing or when you want re-extraction to overwrite previous values.

### Step 3: Add Extraction Rules

Each form type (IndividualKyc, NonIndividualKyc) has its own set of rules. For each rule, you configure:

| Setting | Description | Example |
|---------|-------------|---------|
| **Document** (dropdown) | Which uploaded document to read | `Upload Tax ID`, `Upload CML` |
| **Extraction Prompt** | The instruction sent to the AI | `Extract the PAN number from this document. Return only the 10-character alphanumeric PAN.` |
| **Target Field** | Which form field to populate with the result | `PAN`, `full_name`, `address` |

#### Adding a Rule
1. Click **+ Add Rule** in the relevant form type card
2. Select a **Document** from the dropdown (standard docs + your custom File-type fields)
3. Write a clear **Extraction Prompt** — be specific about what to extract and the expected format
4. Enter the **Target Field** name — this must match either a database column name or a custom field name

#### Target Field Naming
- **Standard DB columns:** `PAN`, `full_name`, `address`, `bank_account_number`, `ifsc_code`, `email`, `phone`, etc. (these are InvestorKyc column names)
- **Custom fields (json_fields):** Use the FormCustomField `name` value (e.g., `cin_number`, `gst_number`). The extracted value is stored in `investor_kyc.json_fields[target_field]`.

### Step 4: Enable Cross-Verification (Optional)

For any rule where you want to verify the extracted value against a second document:

1. Check the **Cross-Verify** checkbox below the rule row
2. Select the **Cross-Verify Document** from the dropdown — this is the second document the agent will check against
3. Enter a **Cross-Verify Prompt** (optional) — a custom prompt for extracting the same field from the second document. If left blank, the original extraction prompt is used.

**Example configuration for PAN cross-verification:**

| Setting | Value |
|---------|-------|
| Document | `Upload Tax ID` |
| Prompt | `Extract the PAN number from this document. Return only the 10-character alphanumeric PAN (e.g. ABCDE1234F). No explanation.` |
| Target Field | `PAN` |
| Cross-Verify | ✅ Checked |
| Cross-Verify Document | `Upload CML` |
| Cross-Verify Prompt | `Extract the PAN number from this CML document. Return only the 10-character PAN.` |

**How it works:**
- The agent first extracts PAN from the Tax ID document → `ABCPS1234K`
- Then extracts PAN from the CML document → `ABCPS1234K` (or different)
- Compares both values (case-insensitive, whitespace-normalized)
- If they match → **Verified** (green badge)
- If they don't → **Mismatch** (red badge showing both values)

### Step 5: Enable Document Freshness Check (Optional)

For any rule where you want to enforce a document age limit:

1. Check the **Doc Age Limit** checkbox below the rule row
2. Enter **Max Age (months)** — the maximum allowed age of the document in months

**Example:** To require Board Resolution to be less than 6 months old:

| Setting | Value |
|---------|-------|
| Document | `Upload Board Resolution` |
| Doc Age Limit | ✅ Checked |
| Max Age | `6` months |

**How it works:**
- The agent asks the AI to find the date on the document (issue date, certification date, etc.)
- If a date is found, it calculates the age in months
- If the age exceeds the max, the field is flagged as **Stale Doc** (yellow badge)
- If the AI cannot determine the date, it falls back to the **upload date** and notes this in the tooltip

> **Note:** If multiple rules reference the same document with different max ages, the **strictest** (smallest) max age is used.

### Step 6: Save

Click **Save** to persist the configuration. The agent is now ready to run.

---

## Setting Up for 40+ Fields

When configuring the agent for a large number of fields (e.g., 40+ extractions across 10+ documents), follow these guidelines:

### Organize by Document

Group your rules by document. Each unique document triggers **one LLM call** that extracts all fields configured for that document in a single request. This means:

- 3 rules from "Upload Tax ID" = 1 LLM call (not 3)
- 2 rules from "Upload Address Proof" = 1 LLM call
- 5 rules from "Upload CML" = 1 LLM call

**Total LLM calls = number of unique documents, not number of rules.**

### Create All Custom Document Fields First

Before configuring the agent, create all required File-type FormCustomFields on your KYC form. Example document set:

| Document | Label for FormCustomField |
|----------|--------------------------|
| PAN Card | *(standard — already exists as "Upload Tax ID")* |
| Address Proof | *(standard — already exists)* |
| CML | `Upload CML` |
| Board Resolution | `Upload Board Resolution` |
| Passport | `Upload Passport` |
| POA (Power of Attorney) | `Upload POA` |
| AI Certificate | `Upload AI Certificate` |
| Cancelled Cheque | `Upload Cancelled Cheque` |
| MCA Certificate | `Upload MCA Certificate` |
| Shareholding Pattern | `Upload Shareholding Pattern` |

### Write Clear, Specific Prompts

Good prompts produce accurate extractions. For each field:

- **Be specific** about what to extract and the exact format expected
- **Mention the document type** in the prompt for context
- **Ask for only the value** — no labels, explanations, or formatting

**Good prompts:**
```
Extract the PAN number from this document. Return only the 10-character 
alphanumeric PAN (e.g. ABCDE1234F). No explanation.
```
```
Extract the full registered address of the company from this document.
Return the complete address as plain text on a single line. No labels.
```
```
Extract the CIN (Corporate Identity Number) from this document.
Return only the 21-character CIN. No explanation.
```

**Bad prompts (too vague):**
```
Get the PAN.
```
```
Extract information from this document.
```

### Cross-Verification Strategy

You don't need to cross-verify every field. Focus on **high-value fields** that appear in multiple documents:

| Field | Primary Document | Cross-Verify Against |
|-------|-----------------|---------------------|
| PAN | Upload Tax ID | Upload CML |
| Company Name | Upload MCA Certificate | Upload Board Resolution |
| Registered Address | Upload MCA Certificate | Upload CML |
| Bank Account Number | Upload Cancelled Cheque | Upload CML |

### Freshness Strategy

Apply freshness checks to documents that have regulatory or legal validity periods:

| Document | Suggested Max Age |
|----------|------------------|
| Board Resolution | 6 months |
| AI Certificate | 12 months |
| Cancelled Cheque | 6 months |
| MCA Certificate | 12 months |
| PAN Card | No limit needed (permanent document) |
| Passport | No limit needed (checked via expiry, not age) |

### Performance Considerations

For 40+ fields across 10+ documents:

- **Extraction:** ~10 LLM calls (one per unique document), running sequentially
- **Cross-verification:** Additional LLM calls for each unique cross-verify document
- **Freshness:** Additional LLM call per unique document with freshness enabled
- **Total estimated time:** 30–60 seconds depending on document count and LLM response speed
- The job runs asynchronously via Sidekiq — the user sees a loading state, then the form appears pre-filled

---

## How the User Flow Works

### For the Investor / RM

1. Navigate to **KYCs → New KYC**
2. The **doc-first upload wizard** appears (if the agent is enabled with steps)
3. Upload all required documents (PAN card, Address Proof, CML, Board Resolution, etc.)
4. Click **"Continue to Fill Form →"**
5. Wait while the agent extracts data (button shows "Extracting data from documents…")
6. The KYC form loads with:
   - Fields pre-populated from documents
   - A **summary banner** at the top showing extraction results
   - **Inline badges** next to each extracted field
7. Click any badge to see details (source document, extracted value, cross-verify result, freshness status)
8. Review all fields, correct any mismatches, and submit

### For the RM Reviewing Mismatches

When a **red "Mismatch"** badge appears:

1. Click the badge to see the tooltip with both values
2. Check which value is correct by reviewing the actual documents
3. Manually correct the field value if needed
4. The mismatch badge remains as a visual flag for audit purposes

### Skip Option

If the investor prefers to fill the form manually, they can click **"Fill Form Manually"** to skip the doc-first wizard entirely.

---

## Troubleshooting

### Agent Runs But Extracts Nothing
- Check that extraction rules are configured for the correct form type ID
- Verify the document labels in rules match the actual document names exactly
- Check the agent is enabled

### Cross-Verification Not Running
- Ensure the cross-verify document is selected from the **dropdown** (not typed manually)
- The cross-verify document must be uploaded by the investor — if it's missing, verification is silently skipped
- Check logs: search for `[KycDocExtractorAgent] XV` in `development.log`

### Freshness Always Shows "Date Not Found"
- Some documents (e.g., PAN cards) don't have dates on them — the agent falls back to the upload date
- For dated documents, ensure the scan quality is good enough for the AI to read the date
- The fallback to upload date is noted in the tooltip

### Fields Not Populating
- Check that the **Target Field** name matches either an InvestorKyc column name or a FormCustomField name exactly
- If using **Blank Only** mode, fields that already have values are skipped
- Switch to **Always** mode temporarily for testing

### Custom Documents Not Appearing in Dropdowns
- Ensure the FormCustomField has **Field Type = File**
- The field must be on the same form type (IndividualKyc or NonIndividualKyc) as the extraction rules
- Save the custom field, then reload the agent config page
