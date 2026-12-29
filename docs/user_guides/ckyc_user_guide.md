# CKYC: look up and register investors

CKYC is India's Central KYC Registry. With CKYC switched on for your fund, CapHive can fetch an
investor's CKYC record into their KYC, and register investors who aren't in the registry yet, from the
KYC page.

> **Where to find it:** open a KYC (Sidebar → **Funds → KYCs**, then the KYC). Look-ups start from
> **KYC Actions → Fetch CKYC Data**; registration is on the KYC page's **CKYC registry** card.
> Needs *KYC create* rights to look up, *KYC update* rights to edit CKYC details, and *KYC approve* rights to
> register, update or decide duplicates. CapHive switches CKYC on for
> your fund once your CKYC service is connected; ask your CapHive contact.

> **Check this first:** this guide describes a newer CKYC service. If your screens ask for a mobile number and an OTP, you are on the current service: use [CKYC and KRA](ckyc_kra_user_guide) instead.

## One person, many KYCs

CKYC knows a person by their PAN. In CapHive, all your fund's KYCs with the same PAN share one CKYC
record: the investor's own KYC, a joint KYC where they are the first holder, and so on. So:

- consent given once covers every KYC with that PAN at your fund;
- the CKYC number and the registration status show on all of them;
- only one registration or update can be in progress for the person at a time.

A company or trust that holds the investment has its own PAN, so its KYC is a separate CKYC record.

## Looking up a record

1. On the KYC, make sure the PAN and date of birth are filled in. No mobile number is needed.
2. Click **KYC Actions → Fetch CKYC Data**. If the KYC already has CKYC data (including an older record marked
   *Fetched from CKYC 1.0*), the menu shows **View CKYC Data** instead: open it and click **Re-fetch CKYC Data**.
3. What happens next:

| CKYC says | You see |
|---|---|
| One record, consent needed | The OTP screen. The OTP went to the mobile and email on the investor's CKYC record (shown masked). Ask the investor for it and choose whether they got it by Mobile or Email. |
| Consent already on file | The record straight away; no OTP. |
| Several records for the PAN | A list to choose from, before any OTP is sent. |
| No record | "No CKYC record was found for PAN …". You can register the investor (below). |
| The record has no mobile or email | A consent page: send the investor a consent form to e-sign, or use a signed form you uploaded on the KYC (tag it *CKYC Download Consent*). The investor can instead take a face check when they look up their own KYC (not while someone is signed in as them). All of these need the date of birth on the KYC; the form also needs the investor's email. When the investor signs, you see an on-screen alert: open the CKYC data and click **Select CKYC Data**. |

4. On the record, click **Select CKYC Data** to fill the KYC from it.

OTP limits are per person: 3 OTPs in 30 minutes, at least 90 seconds apart, across all their KYCs.
Past the limit you see "Too many OTP requests for this PAN…" or "Please wait N seconds…": wait for the time shown.

Records fetched before this release stay on the KYC, marked *Fetched from CKYC 1.0*, until a new lookup
replaces them.

| Message | Means | What to do |
|---|---|---|
| "CKYC is not available for this fund right now. Please contact support." | Your fund's CKYC service isn't connected | Contact CapHive |
| "The CKYC registry isn't responding right now…" | The registry or your CKYC service is down | Try again later |

## Registering an investor

The **CKYC registry** card on a KYC shows the person's status and what to do next.

1. **Verify the KYC** first. Registration is offered only for verified individual KYCs whose person
   has no CKYC number yet. Companies, trusts and other entities can't be registered yet.
2. Click **Edit CKYC details** and complete the form. CapHive fills what it can from KRA, the CKYC
   download and the KYC. The form lists everything still missing; you can save it half-done.
   - Pick the state and district; typing the pincode narrows the districts. The pincode must belong
     to the district.
   - Pick the photograph, PAN card and proof of address from the KYC's documents: JPG, PDF or TIFF files
     only. Together they must stay under about 440 KB.
   - For an Aadhaar proof of address, only the last 4 digits are kept.
   - A pre-filled value you clear and save stays cleared.
   - Choose the verifying officer from your fund's list (CapHive keeps it; send us changes).
   - To send the investor's signed declaration, upload it on the KYC tagged *CKYC Declaration*.
3. When the form says **Ready to register**, click **Register with CKYC** on the card.
4. The card shows **Sending to CKYC**, then (refresh after a minute) **Submitted · Awaiting registry**. CKYC
   usually answers within hours; you get a bell notification and an email when it does.

| Status | Means | What next |
|---|---|---|
| Sending to CKYC | Just clicked; CapHive is sending it | Refresh in a minute |
| Waiting to send | Your CKYC service couldn't be reached; CapHive tries 5 times over about 75 minutes | Nothing, unless it ends Failed |
| Submitted · Awaiting registry | CKYC is checking it | Wait for the notification |
| Possible duplicate | CKYC thinks the person may already exist | **Review possible duplicates** before the date shown |
| Registered | The person has a CKYC number. "Matched to an existing registry record" means CKYC found them already registered and used that record | Nothing |
| Updated | CKYC accepted an update (it may say *No changes to send*) | Nothing |
| Rejected | CKYC refused it; the reason is shown | Fix it, then **Fix and resubmit** |
| Failed | It couldn't be completed | **Resubmit** |

### Possible duplicates

CKYC shows the records it thinks may be your investor, with photo, name, father's or spouse's name,
age, gender, masked contacts and how closely each matches. Click **This one** if one of them is your
investor (CKYC then updates that record and you get its number), or **None of these — register as
new**. Decide within 15 days, or the registration fails and must be resubmitted.

## Updating a registered record

When an investor's details change and the KYC is verified again, click **Update CKYC record** on the
card. CapHive sends the most recently changed of the person's KYCs. If their KYCs disagree (for
example a different address on the joint KYC), you see what differs and which KYC will be sent before
you confirm. If nothing changed, the card may say **No changes to send**.

## The KYC list

Funds with CKYC have a **CKYC** column on the KYC list, and **CKYC: Not registered** lists
verified KYCs whose person isn't in the registry yet (in the **New KYC** menu, with the other status filters).

## What investors see

Investors see their CKYC number on their own KYC, or "Under review by" and your fund's name while a
registration is in progress. They can look up their own record (and take the face check), but can't
register, update or decide on duplicates.
