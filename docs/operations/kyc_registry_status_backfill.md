# KYC registry status backfill

Fills **CKYC Status, CKYC Number, KRA Status and KRA Number** on KYCs that were looked up **before** the
`kyc-registry-status-filters` release. KYCs looked up after the release get them automatically.

Run by Dev on production, once per production (`production_in`, `production_us`), after the release is live.
Nothing in the application writes to production for this; you run it.

## What it does

For every KYC that has at least one CKYC or KRA lookup it copies the registry's status and number onto the KYC,
exactly as a new lookup would: the same method (`InvestorKyc#sync_registry_fields`) the application uses.

- Creates the four read-only fields (Show in filter ticked) on the KYC's form type, and a default Individual or
  Non Individual form type if the fund has none. The first KYC of each fund that has a lookup does this.
- Uses `update_columns`: verified KYCs stay verified, `updated_at` and audits do not change, nothing is reindexed
  (the filter reads the database).
- Safe to run twice: a KYC whose values already match is skipped, so the second run changes nothing.
- A KYC with no lookups is not touched.
- One KYC failing is counted and logged, and the loop carries on.

## 1. Dry run (reads only)

```
bin/rails runner /tmp/kyc_registry_status_backfill.rb
```

Save [the script below](#the-script) as `/tmp/kyc_registry_status_backfill.rb` on the server, or paste it in `bin/rails console`. Without `EXECUTE=1` it only counts, per fund:
`seen` (KYCs with lookups) and `would_change` (KYCs whose fields differ from the lookups).

## 2. Run it

```
EXECUTE=1 bin/rails runner /tmp/kyc_registry_status_backfill.rb
```

In the console: `ENV["EXECUTE"] = "1"` first. It prints `changed` and `failed` per fund. Run the dry run again
afterwards: every fund should show `would_change: 0`.

## 3. Spot check

Open the KYC list of one fund, add the filter **KRA Status contains Validated**, and open **New KYC > KRA > Done /
Success**. Both should list KYCs.

## The script

One ruby block; the test of this change runs exactly this text.

```ruby
execute = ENV["EXECUTE"] == "1"
counts = Hash.new { |hash, fund| hash[fund] = { seen: 0, would_change: 0, changed: 0, failed: 0 } }

kycs = InvestorKyc.where(id: KycData.where.not(investor_kyc_id: nil).select(:investor_kyc_id)).includes(:entity)
kycs.find_each do |kyc|
  fund = counts["#{kyc.entity_id} #{kyc.entity&.name}"]
  fund[:seen] += 1

  current = kyc.json_fields || {}
  values = { "ckyc_status" => kyc.ckyc_data&.registry_status, "ckyc_number" => kyc.ckyc_data&.registry_number,
             "kra_status" => kyc.kra_data&.registry_status, "kra_app_no" => kyc.kra_data&.registry_number }
  next unless values.any? { |key, value| current[key].presence != value }

  fund[:would_change] += 1
  next unless execute

  begin
    kyc.sync_registry_fields
    fund[:changed] += 1
  rescue StandardError => e
    fund[:failed] += 1
    Rails.logger.error("Registry backfill failed for InvestorKyc #{kyc.id}: #{e.class}: #{e.message.truncate(200)}")
  end
end

puts(execute ? "EXECUTED" : "DRY RUN (set EXECUTE=1 to write)")
counts.each { |fund, numbers| puts "#{fund}: #{numbers.map { |key, value| "#{key}=#{value}" }.join(" ")}" }
```
