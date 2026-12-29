# CKYC and KRA

How to fetch an investor's verified KYC record from India's central registries — CKYC (with an OTP) and KRA (PAN and date of birth) — and copy it into the KYC instead of typing it.

> **Where to find it:** Open a KYC from Sidebar → [**Funds → KYCs**](/investor_kycs) → **KYC Actions → Fetch CKYC Data / Fetch KRA Data** (or **View …** once fetched), **Fetch from CKYC/KRA** and **Select CKYC/KRA Data**. New KYCs start with a lookup form when CKYC or KRA is enabled. Needs CKYC and/or KRA switched on for your entity. CKYC also needs its FI code and CKYC connection; KRA needs your fund's KRA account connected by CapHive.

---

## CKYC Integration

CKYC (Central KYC Registry) is India's central repository of KYC records maintained by CERSAI. CapHive can search CKYC and download a verified KYC record directly from the registry using the investor's PAN, which reduces manual data entry and ensures compliance.

> **Where to find it:** On a KYC record, **KYC Actions → Fetch CKYC Data** (or **View CKYC Data** once fetched). Shown only when CKYC is enabled for your entity; enabling it also needs your entity's FI code.

### Pre-filling a new KYC from CKYC/KRA

When CKYC or KRA is enabled, a new KYC (and the first edit by an investor who was sent a blank KYC) starts with a short lookup form: **PAN**, **Date of birth** (**Date of incorporation** for a Non Individual KYC, when KRA is on) and **Mobile number** (when CKYC is on). A row of steps at the top of each lookup screen — **Details → KRA → CKYC (OTP) → Review → Complete KYC** — shows where you are; steps your entity hasn't enabled are left out. Click **Next** to save the KYC and look it up, or **Continue without CKYC/KRA** to go straight to the full form.

- The details are checked before anything is saved: the PAN must look like ABCDE1234F (lower case is converted to capitals), the mobile must have 10 digits (a +91 prefix and spaces are accepted) and the date of birth can't be in the future. Mistakes are shown next to the field.
- When KRA is on, KRA is looked up first; then **Continue to CKYC** sends the OTP. With only CKYC on, the OTP is sent straight away.
- Nothing is copied into the KYC until someone clicks **Select CKYC Data** or **Select KRA Data**.
- To run the same lookup on a KYC that already exists, use **KYC Actions → Fetch from CKYC/KRA** (**Fetch from KRA** when only KRA is enabled). Investors have it too, until they submit.
- An investor who chooses **Continue without CKYC/KRA** is not shown the lookup form again on later edits in the same browser session.

### CKYC flow

CKYC lookup requires a three-step process with OTP verification:

**Step 1: Search CKYC**

1. Open the KYC record.
2. Click **KYC Actions → Fetch CKYC Data**. A **New CKYC Data** form opens with the KYC's PAN filled in.
3. Enter the investor's 10-digit mobile number and click **Save**. The mobile must be the one registered with CKYC (usually the one given to their bank).
4. CapHive searches CKYC by PAN and, if a record is found, CKYC sends an OTP to that mobile. If CKYC has **several records** for the PAN, the **Choose the investor's CKYC record** screen lists them (name, father's or spouse's name, age, masked CKYC number, KYC date): pick the investor's and click **Send OTP to this record**.

**Step 2: Enter OTP**

1. The **CKYC — Enter OTP** screen shows the mobile the OTP went to (only its last 4 digits).
2. Ask the investor for the OTP, enter it in the **OTP** field and click **Submit**.
3. If the OTP is wrong, you stay on the same screen with a message and can try again; no new OTP is sent.

> **OTP rules:**
> - At most **3 OTPs** can be sent for a KYC's CKYC data within **30 minutes**, at least **90 seconds** apart. The screen shows how many are left.
> - A successful download resets the allowance.
> - Reloading the OTP screen or coming back to it within 10 minutes shows the same OTP screen again instead of sending a new OTP. Only **Resend OTP** sends a new one.
> - **Change it** (next to "Wrong mobile number?") opens the CKYC data form to correct the mobile; **Skip for now** leaves without CKYC.

**Step 3: Download and review**

1. After successful OTP verification, CapHive downloads the CKYC record.
2. The downloaded data is stored in a **KYC Data** record linked to this KYC (open it with **KYC Actions → View CKYC Data**).
3. **KYC Actions → Select CKYC/KRA Data** shows the fetched values beside the KYC's own.
4. Choose the data to copy into the KYC record (see [Assigning KYC Data](#assigning-kyc-data-from-ckyc-or-kra)).

### Resending the OTP

If the investor did not receive the OTP or the OTP expired:

1. Wait for the 90-second countdown under **Resend OTP** to finish.
2. Click **Resend OTP**. A new OTP is sent to the same mobile and the countdown restarts. Each OTP is a paid CKYC request.


---

## KRA Integration

KRA (KYC Registration Agency) is an alternate SEBI-recognised KYC registry. CapHive supports direct lookup via KRA using PAN and Date of Birth — **no OTP is required**.

> **Where to find it:** On a KYC record, **KYC Actions → Fetch KRA Data** (or **View KRA Data** once fetched). Shown only when KRA is enabled for your entity.

### KRA flow

1. Open the KYC record.
2. Click **KYC Actions → Fetch KRA Data**. A **New KRA Data** form opens with the PAN and date of birth filled in.
3. Click **Save**; CapHive submits the investor's PAN and date of birth to the KRA.
4. If KRA returns a validated record, it is stored as a **KYC Data** record with source = KRA (open it later with **KYC Actions → View KRA Data**; **Re-fetch** fetches again).
5. Assign it to the KYC record as needed (see below).

Reloading the KRA result page within an hour of a successful lookup shows the same result again instead of asking KRA again.

### When a lookup fails

The message says what happened and what to do next; the registry's own wording is shown in brackets after it.

| What you see | What it means |
|---|---|
| "The KRA/CKYC registry isn't responding right now" | The registry did not answer. Nothing is wrong with the details; try again in a few minutes. The record's status shows **Unavailable**. |
| "KRA isn't set up for this fund yet" | Your fund's KRA account isn't connected to CapHive, so no lookup was made. Fill the KYC by hand, and ask CapHive support to connect it. KRA data fetched before stays available. |
| "KRA has a record … but it is Registered …, not Validated" | KRA has the investor's details but hasn't validated them. You can still fill the KYC from the record, marked **Registered, not validated**. Check the details with the investor, who may have to complete their KYC again for this fund. |
| "KRA has a record … but its status is On Hold" (or Rejected, Under Process, Deactivated) | KRA knows the investor but the record can't be used. The investor has to resolve it with their KRA; meanwhile use CKYC or fill the KYC by hand. |
| "… the date of birth doesn't match" | Correct the date of birth and re-fetch. |
| "No KRA record / No CKYC record was found" | The registry has nothing for this PAN (and, for KRA, this date of birth). |
| "… isn't the mobile registered with CKYC" | Ask the investor which mobile they gave their bank or registry, change it and try again. |
| "That OTP is not correct" / "This OTP has expired" | Re-enter the OTP, or use **Resend OTP**. |
| "Too many OTP requests" / "Please wait … seconds" | The OTP limits above. Wait, or continue without CKYC. |

### Status and match badges

A KYC Data record shows a **Status** badge (**Success**, **OTP Sent**, **Unavailable**, **Not fetched**, or a failure such as **Failed** / **Not Found**) and, next to PAN, DOB, Name and both addresses, a badge comparing what the registry returned with the KYC: **Match**, **No Match**, or **Not compared** when the registry returned nothing to compare or the KYC field is empty. Names are compared ignoring capitals, spacing and titles such as Mr or Mrs. Hover over any badge for an explanation.

Changing the PAN, date of birth (KRA) or mobile (CKYC) on a KYC Data record clears the data fetched before, because it described the old details; **Re-fetch** to get it again. The earlier answers are still kept in the record's history.

### CKYC vs KRA comparison

| Feature | CKYC | KRA |
|---|---|---|
| Registry | CERSAI Central KYC | SEBI KRA (CAMS, Karvy, etc.) |
| OTP required | Yes — sent to investor's mobile | No — direct fetch |
| Inputs required | PAN + registered mobile | PAN + Date of Birth |
| Attempt limits | 3 OTPs per 30 minutes, 90 s apart | None |
| Best for | Comprehensive individual KYC with OTP | Quick lookups where investor is not available for OTP |


---

## Assigning KYC Data from CKYC or KRA

After downloading CKYC or KRA data, you can review and selectively apply it to the KYC record.

1. Open the KYC record.
2. Click **KYC Actions → Select CKYC/KRA Data** (shown once either registry has returned usable data). The lookup flow also ends on this screen.
3. Under **Choose each field**, each row (**Name**, **Permanent address**, **Correspondence address**) shows the KYC's **Current KYC** value next to the **KRA** and **CKYC** values. Values that differ from the KYC are highlighted. Pick one per row: a filled field keeps its current value by default, and an empty one defaults to CKYC (or KRA when CKYC has nothing).
4. The PAN card image CKYC returns is never added to the KYC: CERSAI's scan is often too unclear to verify, so the investor always uploads their own PAN card in the document step that follows. You can still view the CKYC image on the CKYC data page.
5. Click **Use selected** to copy only what you picked. To take everything from one source instead, use **Select KRA Data** or **Select CKYC Data** under that source's details, or **Continue without Selecting**.
6. You land on the KYC edit form; review the updated record and save.

> The registries' email and phone go into custom fields named after their source — **KRA Email**, **KRA Phone**, **CKYC Email**, **CKYC Phone** — which are added to the KYC's form type the first time they are needed, so they show on the KYC form and page. **Use selected** saves them from every source shown; **Select KRA Data** / **Select CKYC Data** saves only that source's. Date of birth is shown for comparison but not copied. A **verified** KYC can't be changed this way: the screen shows a lock notice and **Back to KYC** instead of the table and Select buttons — un-verify the KYC first. The downloaded data is kept in its KYC Data record for audit purposes, even after it is assigned. Each KYC holds at most one CKYC and one KRA record for the same PAN.
---

## Frequently Asked Questions

### Navigation and getting there

**Where do I fetch an investor's CKYC or KRA record?**
Open the KYC from Sidebar → [**Funds → KYCs**](/investor_kycs) and choose **KYC Actions → Fetch from CKYC/KRA**, or **Fetch CKYC Data** / **Fetch KRA Data** for one registry. New KYCs start with the same lookup form. You need permission to edit the KYC, and the registry must be enabled for your company.

**Where do I see the CKYC or KRA record already fetched?**
On the KYC choose **KYC Actions → View CKYC Data** or **View KRA Data**. The page shows what the registry returned, whether it matches the KYC, and when the registry last updated its record.

**Can the investor fetch their own CKYC or KRA record?**
Yes. A blank KYC you send them opens with the lookup form, and until they submit, their KYC page has **KYC Actions → Fetch from CKYC/KRA**. The CKYC OTP goes to their own mobile, so this is often quicker than doing it for them.

### Creating, updating and managing CKYC and KRA data

**How do I copy CKYC or KRA details into the KYC?**
Choose **KYC Actions → Select CKYC/KRA Data**. Pick a value for the name and each address and click **Use selected**, or take everything from one source with **Select KRA Data** or **Select CKYC Data**. Then review and save the KYC form. See [Assigning KYC Data](#assigning-kyc-data-from-ckyc-or-kra).

**How do I fetch the CKYC or KRA record again?**
Open **KYC Actions → View CKYC Data** or **View KRA Data** and click **Re-fetch**. If you have just fetched it, the same result may be shown again. A new CKYC fetch needs a new OTP from the investor.

**How do I see which KYCs still need a CKYC or KRA lookup?**
On [**Funds → KYCs**](/investor_kycs) open **New KYC → CKYC** or **KRA** and choose **Success**, **Not done** or **Failed**. The Excel download of the list also has **CKYC Last Updated** and **KRA Last Updated** as its last columns.

### Why use CKYC and KRA

**Why fetch from CKYC or KRA instead of typing the KYC?**
The name and address come from a record the registry already holds, so there is less to type, fewer spelling mistakes and fewer mismatches later in the PAN and bank checks. You also see whether the investor's record is validated, on hold or missing before you rely on it.

### What happens when I …

**What happens when I click Use selected on the CKYC/KRA review?**
Each field (name, permanent address, correspondence address) gets the value you picked in its row; a row left on **Current KYC**, or a value the registry didn't return, is not changed. You land on the KYC edit form to review and save, and the fetched records stay unchanged for audit.

**Where do the investor's email and phone from CKYC or KRA go?**
The KYC has no email or phone field of its own, so they are saved in custom fields named after the registry they came from: **KRA Email**, **KRA Phone**, **CKYC Email** and **CKYC Phone**. The fields are added to the KYC's form type the first time a value is saved, and appear with the KYC's other custom fields; one registry never overwrites the other's.

**What happens when I click Select CKYC Data or Select KRA Data?**
The KYC's name, permanent address and correspondence address are replaced with that source's values. The CKYC PAN card image is not added — the investor uploads their own PAN card. The source's email and phone go into its **KRA/CKYC Email** and **Phone** custom fields; date of birth is not copied. You land on the KYC edit form to review and save; the fetched record itself is kept unchanged for audit.

**What happens when I click Continue without CKYC/KRA?**
The KYC is saved with what you entered and you go straight to the full KYC form; no registry is contacted. For an investor, the lookup form is not shown again on later edits in the same browser session. You can still fetch later from **KYC Actions**.

**What happens when I reload the KRA result or the CKYC OTP screen?**
Nothing is charged again. A KRA result from the last hour is shown again instead of asking KRA, and an OTP sent in the last 10 minutes is shown again instead of sending a new one. Use **Re-fetch** or **Resend OTP** when you really want a fresh request.

### Troubleshooting and edge cases

**Why am I asked to choose a CKYC record?**
CKYC has more than one record for this PAN, for example an old and a new KYC. The screen lists each with the name, father's or spouse's name, age, masked CKYC number and KYC date; pick the one that belongs to this investor and click **Send OTP to this record**. The OTP goes to the mobile registered on that record, and no OTP is sent until you choose.

**Why does the new KYC form reject my PAN or mobile number?**
The lookup form checks details before saving: the PAN must be 5 letters, 4 digits and 1 letter (lower case is fine), the mobile must have 10 digits (+91 and spaces are accepted), and the date of birth can't be in the future. Leave PAN blank, or click **Continue without CKYC/KRA**, to skip the lookup.

**The CKYC OTP timed out. What do I do?**
Click **Resend OTP** once its 90-second countdown ends. If you have left the OTP screen, open **KYC Actions → View CKYC Data** and click **Re-fetch**; within 10 minutes of the last OTP this shows the same OTP screen again rather than sending a new one. Alternatively, use **Fetch KRA Data** if an OTP is not feasible.

**Why is Resend OTP greyed out on the CKYC screen?**
Either the 90-second wait since the last OTP is still running (the countdown shows under the button), or the limit of 3 OTPs in 30 minutes has been reached ("No more OTPs can be sent for now"). The limit is enforced by CapHive, not just the button. It resets 30 minutes after the last OTP, or as soon as a CKYC download succeeds.

**I entered the wrong CKYC OTP. Do I need a new one?**
No. A wrong OTP keeps you on the **CKYC — Enter OTP** screen with "That OTP is not correct"; enter the right code and click **Submit** again. If it says the OTP has expired, use **Resend OTP**.

**CKYC says the mobile isn't registered. What do I do?**
CKYC only sends the OTP to the mobile registered against the investor's CKYC record, usually the one given to their bank. Ask the investor which number that is, click **Change it** on the OTP screen (or **Edit** on the CKYC data record), save the new mobile and the OTP is sent to it.

**Why does KRA say the investor's status is On Hold?**
KRA has a record for the PAN, but the investor's KYC there is on hold, rejected, under process or deactivated. CapHive can't use it until the investor resolves it with their KRA. Meanwhile, fetch from CKYC or fill the KYC by hand.

**What does "Registered, not validated" mean?**
KRA holds the investor's details but hasn't validated them yet. You can review the record and click **Use selected** to fill the KYC, as with a validated one. Check the details with the investor first. They may have to complete their KYC again for this fund.

**What does "The KRA registry isn't responding right now" mean?**
The registry did not answer in time or returned an error. Your details are fine; the record's status shows **Unavailable**. Try **Re-fetch** again in a few minutes, or continue without KRA/CKYC.

**Why can't I click Select CKYC Data or Select KRA Data?**
The KYC is verified, and a verified KYC can't be changed by copying registry data; the screen shows a lock notice and **Back to KYC** instead. Un-verify the KYC first if its details must change. For an investor, Select is also disabled once the name and addresses are already filled in.

**What do the Match, No Match and Not compared badges on CKYC/KRA data mean?**
They compare what the registry returned with the KYC: **Match** means the same, **No Match** means different (check before selecting), and **Not compared** means the registry returned nothing for that field or the KYC field is empty. Names are compared ignoring capitals, spacing and titles like Mr.

**Why did the fetched CKYC/KRA data disappear after I edited the record?**
Changing the PAN, the date of birth (KRA) or the mobile (CKYC) on a CKYC/KRA data record clears what was fetched before, because it described the old details. Click **Re-fetch** to look it up again; earlier answers stay in the record's history.

**What is the difference between CKYC and KRA?**
Both are central registries, but CKYC (CERSAI) requires an OTP sent to the investor's registered mobile, while KRA (SEBI-registered KYC agencies like CAMS KRA) allows direct lookup using PAN and date of birth with no OTP. KRA is faster but may not have records for all investors.

---

## Related Guides

- [Investor KYC](investor_kyc_user_guide) — the KYC record the registry data is copied into.
- [KYC Verification Checks: PAN, Bank and AML](kyc_verification_checks_user_guide) — the checks that run after the data is in.
- [Onboard Stakeholder](investor_onboarding_user_guide) — sending a KYC to a new investor, who then sees the CKYC/KRA lookup form.
