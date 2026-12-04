# KRA: how it works and setting it up for a client

KRA lookup fills a new KYC from the investor's record at a KRA agency (the registries SEBI intermediaries use), so
staff don't type the name and addresses. We reach KRA through Digio. This page covers what KRA needs, how one lookup
works, how to switch it on for a client, how to test it, and what each failure means.

Related: [kra_lookup_screens.md](kra_lookup_screens.md) (the screens, step by step) and
[ckyc_kra_explained.md](ckyc_kra_explained.md) (code walkthrough). CKYC is a separate registry with a separate
setup: [ckyc_kra_explained.md §12](ckyc_kra_explained.md#12-ckyc--phase-2-plan-and-running-it-for-several-clients).

## 1. What KRA needs

| Need | Detail |
|---|---|
| **From the investor** | **PAN and date of birth** (date of incorporation for a company). No mobile, no OTP. |
| **Entity settings** | KYC module on, **`enable_kra`** on, and a **KRA service provider**: NDML, CDSL or CAMS. The provider is required to turn KRA on. |
| **Not needed** | An **FI code**. Only CKYC uses it. |
| **Digio account** | **Digio must configure KRA on our live Digio account** and tell us which agency it uses. Until then every live lookup is refused (see §6, `CREDENTIALS_NOT_CONFIGURED`). |

Only a record in **Validated** status (code 007) can fill a KYC. Other statuses are shown with their code.

## 2. Which Digio account each environment uses

| Environment | KRA calls go to | Why |
|---|---|---|
| Production | Live Digio, with production's own account | — |
| Staging | **Live Digio**, with the live account's keys (`DIGIO_CLIENT_ID_PROD` / `DIGIO_SECRET_PROD` + `DIGIO_BASE_URL_PROD`) | Digio's sandbox has no real records, so only live Digio can prove the lookup |
| Local | Digio's sandbox (`ext.digio.in:444`) | No live keys locally. The sandbox can't return real records. |

**Staging lookups are paid calls against real records.** Use only a consenting team member's PAN.

To check where an environment's lookups go, run this in a console. It prints only the URL:
```ruby
KycVerify.new.send(:digio_credentials).first   # https://api.digio.in = live
```

## 3. How one lookup works

1. Staff enter the PAN and date of birth on the KYC lookup form, then click **Next**.
2. Our app sends `POST {Digio}/v3/client/kyc/kra/download_pan?deserialize_codes=true` with:

   | Field | Value |
   |---|---|
   | `pan_no` | the PAN |
   | `dob` | **day-first**, DD/MM/YYYY |
   | `fetch_type` | `E` (data only, no images) |
   | `unique_request_id` | a fresh id per call |
   | `service_provider` | the entity's KRA service provider |

   Digio's spec has an optional `mobile` field that we don't send.
3. Digio asks the KRA agency and answers:
   - **found and Validated:** the review screen opens, and staff pick, field by field, what to copy into the KYC;
   - **anything else:** a message saying what to fix (see §6).
4. **The answer is stored and reused**, because every call is paid:

| Last answer for the same PAN + date of birth | Asked again? |
|---|---|
| Found, under 10 minutes old | No, the stored answer is shown |
| Failed (not found, DOB mismatch…), under 6 hours old | No: "Change the PAN or date of birth to try again" |
| KRA down ("Unavailable") or our account not set up ("Not Configured") | Yes, straight away |
| Older than that, or the PAN or date of birth changed | Yes |

A support user can open the KRA step with `?debug=true` to get **Force re-fetch**, which always asks KRA. Each
forced call is logged.

## 4. Setting up a client

1. **Digio, once for our account:** confirm KRA is configured on our live client id, and which agency it uses.
   See §7 for what to ask.
2. **The client's entity:**
   - In **Admin › Entities**, edit the entity. In its "Entity setting" section, pick the **KRA service provider**
     that Digio confirmed.
   - Turn on `enable_kycs` and `enable_kra`, and save. Both can go in the same save.
3. **Entities that already had KRA on** before the provider setting existed still save normally. Their lookups
   say "KRA service provider isn't set" and make no call until an admin sets it. To list them, read-only:
   ```ruby
   Entity.find_each.select { |e| e.permissions.enable_kra? }.map { |e| [e.id, e.name, e.entity_setting&.kra_service_provider] }
   ```
4. **Smoke test** (next section), then tell the client's team it's on.

## 5. Testing on staging

1. Deploy the branch to staging: `branch=<branch> bundle exec cap staging_in deploy`. Staging is shared, so tell the
   team first.
2. Check that staging calls live Digio (§2): the console prints `https://api.digio.in`.
3. Set up a test entity with KRA on and a provider, and leave CKYC off.
4. Watch the log in a second SSH session:
   ```bash
   tail -f /home/ubuntu/IRM/shared/log/staging.log | grep "KRA fetch"
   ```
5. Do one lookup with a consenting team member's real PAN and date of birth. A birth day after the 12th proves the
   day-first date format.

**Success looks like:**
- **Log:** `KRA fetch: POST https://api.digio.in/v3/client/kyc/kra/download_pan`, then `HTTP 200`.
- **Screen:** "KRA record found", then the review with Current KYC and KRA columns. Addresses end with the state
  name, country name and pincode.

The log line has the URL and HTTP status only, never the PAN or date of birth. Digio's full answer, with its
`code` and `details` reference, is in the call log on the KRA data page.

## 6. When a lookup fails

| Digio's answer | Screen says | Status | What to do |
|---|---|---|---|
| `ERR-90013`, `WEBERR-012` | Date of birth doesn't match | Failed | Check the date with the investor |
| `WEBERR-027`, `WEBERR-999`, `ERR-90021`, `ERR-00009` | Not a valid PAN | Failed | Check the PAN |
| `ERR-90136`, `ERR-90144`, `WEBERR-013`, `ERR-90085` | KRA couldn't share the record | Failed | Continue without KRA |
| A record that isn't Validated (On Hold, Rejected…) | Its status and code | Failed | The investor sorts it out with their KRA; continue without KRA meanwhile |
| HTTP 400 `REQUEST_VALIDATION_FAILED` | KRA rejected the details | Failed | Check the PAN and date of birth |
| No record | No KRA record found | Failed | Check both, or continue without KRA |
| HTTP 403 `CREDENTIALS_NOT_CONFIGURED`, or `API_DEPRECATED` | **KRA isn't set up on our Digio account** | **Not Configured** | **Our side, not the investor's.** Raise it with Digio, quoting the `details` reference from the call log. The next lookup calls again. |
| Timeout, HTTP 5xx, or not JSON | The KRA registry isn't responding | Unavailable | Try again in a few minutes |
| (no call made) | KRA service provider isn't set | — | An admin sets it (§4) |

Seen on staging on 2 Dec 2026: `CREDENTIALS_NOT_CONFIGURED` ("Credentials not configured for this Id"), Digio
refs `EX261202150326435YMC` and `EX261202150407528VGU`. Our live account doesn't have KRA set up yet.

## 7. Open with Digio

1. Configure KRA (`download_pan`) on our live client id. `get_pan_details`, which we called before, now answers
   "API discontinued".
2. Which agency (NDML, CDSL or CAMS) does our account fetch through? Do they need anything from us, such as our own
   registration with that agency?
3. Should we send `mobile` or `service_provider` in particular cases?
4. Cost per lookup.
5. **Several clients:** every client's KRA lookups currently go through our one Digio account. Before a second client
   relies on KRA, confirm with Digio whose KRA registration that account uses. Per-client Digio accounts for KRA
   would need a code change: today KRA always uses the app-wide account.

## 8. Code and tests

- **Request and account choice:** `KycVerify#get_kra_pan_response`, `#api_get_kra_pan_response`, `#digio_credentials`
  (`app/packs/core/investor_kycs/services/kyc_verify.rb`).
- **Messages, error groups, the reuse rule and account errors:** `CkycKraService#get_kra_data` (`ckyc_kra_service.rb`),
  `KycData#kra_reuse_answer?`.
- **Provider setting:** `EntitySetting::KRA_SERVICE_PROVIDERS`; the turn-on rule is in
  `EntityEnabled#validate_critical_flags`.
- **Tests:** `features/misc/kra_lookup.feature`, `features/misc/kra_lookup_screens.feature`.
- **Post-deploy steps:** `post_deploy_steps/kra-lookup-phase-1.md`.
