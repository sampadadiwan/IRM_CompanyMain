# KRA: how it works and setting it up for a client

KRA lookup fills a new KYC from the investor's record at a KRA agency (the registries SEBI intermediaries use), so
staff don't type the name and addresses. We ask CVL KRA directly, with each fund's own CVL login. There is no other
route: a fund without a tested KRA connection has no KRA lookups.

Related: [kra_direct_setup.md](../../operations/kra_direct_setup.md) (connecting a fund, step by step),
[kra_lookup_screens.md](kra_lookup_screens.md) (the screens) and [ckyc_kra_explained.md](ckyc_kra_explained.md)
(code walkthrough).

## 1. What KRA needs

| Need | Detail |
|---|---|
| **From the investor** | **PAN and date of birth** (date of incorporation for a company). No mobile, no OTP. |
| **Entity settings** | KYC module on and **`enable_kra`** on. No FI code (only CKYC uses it). |
| **The fund's KRA connection** | In **Admin › KRA connections**: the fund's CVL login, its **Server IP**, environment **Live**, and a passed **Test connection**. India only. |

## 2. How one lookup works

1. Staff enter the PAN and date of birth on the KYC lookup form, then click **Next**.
2. We ask CVL whether it holds the PAN, then fetch the record for the PAN and date of birth.
3. What staff see:
   - **Validated:** the review screen, where they pick, field by field, what to copy into the KYC;
   - **Registered:** the same review, marked **Registered, not validated**;
   - **anything else:** a message saying what to fix (see §4).
4. **The answer is stored and reused**, because every fetch is paid:

| Last answer for the same PAN + date of birth | Asked again? |
|---|---|
| Found, under 10 minutes old | No, the stored answer is shown |
| Failed (not found, DOB mismatch, Registered, On Hold…), under 6 hours old | No, the stored answer is shown |
| KRA down ("Unavailable") or CVL refused the fund's account ("Not Configured") | Yes, straight away |
| Older than that, or the PAN or date of birth changed | Yes |

A support user can open the KRA step with `?debug=true` to get **Force re-fetch**, which always asks KRA. Each
forced call is logged.

## 3. Setting up a client

1. Connect the fund: [kra_direct_setup.md](../../operations/kra_direct_setup.md).
2. In **Admin › Entities**, turn on `enable_kycs` and `enable_kra` for the fund.
3. Run one lookup with the PAN and date of birth of someone who has agreed to it, then tell the client's team.

## 4. When a lookup fails

| What happened | Screen says | Status | What to do |
|---|---|---|---|
| No usable connection (none, not tested, failed, no Server IP, UAT in production) | KRA isn't set up for this fund yet | unchanged; no call made | Connect the fund (§3) |
| Date of birth doesn't match | Date of birth doesn't match | Failed | Check the date with the investor |
| Not a valid PAN | Not a valid PAN | Failed | Check the PAN |
| Record is Registered | KRA has a record … but it is Registered …, not Validated | Failed | Check the details with the investor; the record can fill the KYC |
| Record is On Hold, Rejected… | Its status and code | Failed | The investor sorts it out with their KRA |
| No record | No KRA record found | Failed | Check both, or continue without KRA |
| CVL refused the fund's login, keys, IP or privileges | KRA isn't working for this fund right now because of its KRA account | Not Configured | Our side and the fund's, not the investor's. Support is emailed. See the setup doc's "When something breaks" |
| Timeout, or CVL not answering | The KRA registry isn't responding | Unavailable | Try again in a few minutes |

Records fetched through Digio before the move to CVL stay as they are: they still show, and can still fill a KYC.

## 5. Code and tests

- **The gate and the call:** `KycVerify#get_kra_pan_response`, `KraConnection#usable?`, `Kra::Cvl::Gateway`.
- **Messages and the reuse rule:** `CkycKraService#get_kra_data`, `KycData#kra_reuse_answer?`.
- **Tests:** `features/kyc/kra_direct_*.feature`, `features/kyc/kra_lookup_*.feature`,
  `features/kyc/kra_registered_prefill.feature`.
