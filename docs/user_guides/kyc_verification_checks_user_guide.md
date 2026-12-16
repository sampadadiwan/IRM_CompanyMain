# KYC Verification Checks: PAN, Bank and AML

The automatic checks CapHive runs on a KYC — PAN and bank account verification through Digio, the maker-checker rule when bank details change — and AML reports.

> **Where to find it:** Open a KYC from Sidebar → [**Funds → KYCs**](/investor_kycs). PAN and bank results show on the KYC; AML is under **KYC Actions → Generate AML Report** / **View AML Reports** when AML is enabled for your company.

---

## PAN Verification

CapHive automatically verifies PAN details against the government database using the Digio API.

### When it triggers

PAN verification runs automatically in the background whenever any of these fields change on a KYC record:

- PAN number
- Full Name
- Date of Birth

### What is checked

| Check | Details |
|---|---|
| **PAN number match** | Confirms the PAN number exists and is valid |
| **Name match** | Compares the name on the KYC with the name registered against the PAN |
| **Date of birth match** | Compares the date of birth on the KYC with the DOB registered against the PAN |

### Verification result fields

| Field | What it shows |
|---|---|
| **PAN Verification Status** | Pass / Fail / Pending / Not verified |
| **PAN Verification Response** | Full response from the Digio API (stored for audit) |

> **Note:** PAN verification only runs if your organisation has PAN verification enabled. Contact your administrator if the verification does not appear to be running.

### Interpreting results

- **Pass:** PAN, name, and DOB all matched. No action required.
- **Fail (name mismatch):** The investor's name on file does not match the PAN database. Ask the investor to check the name spelling.
- **Fail (DOB mismatch):** Date of birth does not match the PAN database. Confirm the investor's actual date of birth.
- **Fail (PAN not found):** The PAN number does not exist in the database. Confirm the number with the investor.


---

## Bank Account Verification

CapHive verifies the investor's bank account details using the Digio API (penny-drop method or name lookup, depending on configuration).

### When it triggers

Bank verification runs automatically in the background whenever any of these fields change:

- Bank Account Number
- IFSC Code
- Full Name

### What is checked

| Check | Details |
|---|---|
| **Beneficiary name at bank** | Confirms the name registered at the bank matches the investor's full name on the KYC |

### Verification result fields

| Field | What it shows |
|---|---|
| **Bank Verification Status** | Pass / Fail / Pending / Not verified |
| **Bank Verification Response** | Full response from the Digio API (stored for audit) |

> **Note:** Bank verification only runs if your organisation has bank verification enabled.

### Interpreting results

- **Pass (Bank Verified ✓):** the bank's own name match said yes, or every word of one name matches a word (or an initial) of the other, with at least one full word in common. Titles (Mr, Mrs, Shri, M/S …), punctuation and company suffixes (Private / Pvt, Limited / Ltd) are ignored, so "THIMMAIAH C" passes for "Thimmaiah Chengappa" and "ABC PVT LTD" for "ABC Private Limited".
- **Name needs review:** the bank found the account but the name only partly matches — for example "R KUMAR" for "A Kumar", or "KUMAR" alone. Bank Verified stays off with the status "Name needs review: the bank has '<name>'". Check proof of the account (a cancelled cheque or bank letter); then a KYC approver who did not change the bank details ticks **Bank Verified** on the KYC's **Edit** page (bank step). No second paid check is run.
- **Fail:** the bank could not find the account; the status shows the bank's message (for example "Invalid account"). Ask the investor to confirm the account number and IFSC.

### When the bank details change

A change to a KYC's **Bank Account Number** or **IFSC Code** — or to a custom field your firm marked as a **payout field**, such as SWIFT or IBAN (see [Custom Fields](custom_fields_user_guide#payout-fields-swift-iban)) — is a **bank change**. It does not matter how the change is made: the KYC form, the API, an import, **Compare CKYC/KRA**, Document Checks or AI extraction.

- **In the same save,** **Bank Verified** goes off, and a verified KYC goes back to **Completed** (as **UnVerify** does). Its journey moves back with the note "Bank details changed".
- **The change is recorded:** who made it (a firm user, the investor, or System for background work), how, the last 4 digits of the old and new account numbers and both IFSCs. Fund users see it as a note at the top of **Contact & Banking**; investors never see it. The full old values stay in the KYC's **Audit Trail**.
- **Emails:** the investor's contacts who receive KYC emails, and existed before the change, get "Your bank details with <firm> were changed" (last 4 digits only). The firm's KYC approvers who can see the KYC, except the person who made the change, get "Bank details changed for <KYC> — a second approver must verify" and a bell notification.
- **A second person verifies:** the person who made the change sees **Verify** greyed out. Any other KYC approver clicks **Verify**, reads the **Verify KYC — <name>** popup and clicks **Verify KYC**; the note then reads "Confirmed by <name> on <date>". A change made by the investor or by System can be confirmed by any KYC approver.
- **Only one approver:** if nobody else at the firm is a KYC approver who can see the KYC, the person who made the change may verify after a warning card in the popup, recorded as "only approver".
- **Payouts are flagged, not blocked:** the distribution journey panel, the distribution readiness check and the payments download (column **Unconfirmed Bank Change**) show KYCs whose change still waits for a second approver.

The first time bank details are entered (they were blank) is not a change: Bank Verified stays off until checked, but nothing is recorded and nobody is emailed. Changing only the bank name, branch or account type is not a change either.


---

## AML Reports

CapHive can generate Anti-Money Laundering (AML) check reports when AML integration is enabled for your organisation.

- AML checks are not run when a KYC is saved. Start one with **KYC Actions → Generate AML Report** on the KYC, with **Bulk Actions → Generate AML Reports** on the KYC list, or through the KYC Onboarding Agent.
- The check runs in the background using the KYC's full name; the **AML Status** field on the KYC record reflects the result.
- The AML report PDF is filed against the AML report record, not the KYC's **Documents** tab. View it with **KYC Actions → View AML Reports**.

Contact your administrator if AML checking is not running for your organisation.

---

## Frequently Asked Questions

### Why use Investor KYC

**Why does a bank detail change need a second person to verify the KYC?**
So that one person cannot redirect an investor's distributions alone. When the account number, IFSC or a payout field such as SWIFT or IBAN changes, Bank Verified goes off at once, the investor is emailed, and a KYC approver other than the person who made the change must click **Verify**. Until then distributions to that KYC are flagged on the distribution page, the readiness check and the payments download.

### What happens when I …

**What happens when I change a KYC's bank account number or IFSC?**
In the same save **Bank Verified** goes off and, if the KYC was verified, it goes back to **Completed**. A note at the top of **Contact & Banking** says who changed it and when, with the last 4 digits only. The investor's KYC contacts and your other KYC approvers are emailed, and a different approver must **Verify** the KYC. Changing only the bank name, branch or account type changes none of this.

**Who is emailed when bank details change on a KYC?**
The investor's approved contacts who receive KYC emails (or all topics) and had access before the change get "Your bank details with <firm> were changed", showing last 4 digits only. Your firm's KYC approvers who can see the KYC, except the person who made the change, get "Bank details changed for <KYC> — a second approver must verify" and a bell notification. Addresses typed into the KYC itself are never used.

**What happens when I click Verify on a KYC whose bank details changed?**
A **Verify KYC — <name>** popup shows the new account (last 4 digits and IFSC), who made the change and when, whether the investor was emailed, and the bank check status if it has not passed. Click **Verify KYC** to verify; the change is recorded as confirmed by you and the note turns grey. Click **Cancel** to leave it unverified.

**What happens when I import a KYC row that changes the bank details with Verified = Yes?**
The row is saved but the KYC is left unverified, and the import results say **Success with warnings** with "Bank details changed — the KYC was left unverified for another approver to verify". Another KYC approver then verifies it on the page, in bulk or by importing the row again. The same warning appears when the person who made the change imports Verified = Yes again. New KYCs imported with Verified = Yes are verified as before.

**What happens when I generate an AML report?**
**KYC Actions → Generate AML Report** queues a background check with the AML provider using the KYC's full name. When the provider finishes, the PDF is filed against the AML report and the **AML Status** on the KYC is updated; view it under **KYC Actions → View AML Reports**.

### Troubleshooting and edge cases

**Why is the Verify button greyed out on a KYC I edited?**
You changed this KYC's bank details (account number, IFSC or a payout field), so another KYC approver must verify it — hover over the button to see the reason. They were emailed about the change. You can still edit the KYC or **UnVerify** it. If your firm has no other KYC approver who can see the KYC, you can verify it yourself after a warning in the popup, and it is recorded as "only approver".

**Why does my bulk Verify list a KYC as "Not verified — you changed the bank details; another approver must verify"?**
You made a bank change on that KYC that still waits for a second person, so **Bulk Actions → Verify** skipped it and verified the others. Ask another KYC approver to verify it from its page or with their own bulk Verify.

**What does "Name needs review" mean on Bank Verified?**
The bank check found the account but the name the bank holds only partly matches the KYC name (for example "R KUMAR" for "A Kumar"). Bank Verified stays off. Check proof of the account, such as a cancelled cheque or bank letter; then a KYC approver who did not change the bank details ticks **Bank Verified** on the KYC's **Edit** page (bank step) and saves.

**Why does the Bank Verified badge say "Not verified — bank details changed"?**
The account changed after it was last checked, so the old tick no longer applies. With bank verification on, the bank check runs again within a few minutes. With it off, a KYC approver who did not make the change ticks **Bank Verified** on the **Edit** page after checking proof of the new account.

**Why can't I tick Bank Verified on the KYC form?**
The **Bank Verified** box is shown only to KYC approvers (the *Investor KYC Approve* permission or company admin) of the firm, and not to the person who made a bank change that still waits for a second person. A value sent by anyone else is ignored without failing the save.

**PAN verification is showing Fail but the investor says their PAN is correct. What do I do?**
Check whether the name on the KYC exactly matches the name on the PAN card (including spacing, initials, and legal name vs. common name). A middle name or abbreviation difference can cause a name mismatch. If the DOB is the issue, confirm the investor's exact date of birth as registered with the income tax authority.

**Bank verification is failing but the account details look correct.**
The bank verification checks the name at the bank. If the account is a joint account or a company account, the beneficiary name at the bank may not match the investor's name. In this case, document the discrepancy and verify manually.

**Where is the AML report stored?**
The AML report PDF is filed against the AML report record, not the KYC's **Documents** tab. Open the KYC and click **KYC Actions → View AML Reports** to see each report and download it.

**How do I see which KYCs have a recent AML report?**
Download the KYC list (**Download** on the KYCs page). With AML screening on, the sheet has a **Last AML Report Generated** column, right after **Expired**. It shows the date and time of the KYC's newest AML report PDF, for example `20-Nov-2026 10:05`. Reports run for an extra name on the KYC (a joint holder or signatory) count too. The column is blank if no report has been produced: a run that failed, or one still waiting on the provider, does not count. A report PDF that was deleted does not count either. Sort or filter on the column to find KYCs whose screening is older than your policy allows.

**Why is Clear AML match still waiting after I overrode the AML status?**
It is done only when the status is overridden to **No Match**. An override to **Potential Match** confirms the match, and the panel says "AML match confirmed — this KYC should not be verified".

---

## Related Guides

- [Investor KYC](investor_kyc_user_guide) — creating, sending and verifying KYCs.
- [CKYC and KRA](ckyc_kra_user_guide) — registry lookups that pre-fill name and addresses.
- [Workflow Templates](workflow_templates_user_guide) — review steps that gate **Verify**.
- [KYC Onboarding Agent](agents/kyc_onboarding_agent_user_guide) — automated checks and AML runs.
