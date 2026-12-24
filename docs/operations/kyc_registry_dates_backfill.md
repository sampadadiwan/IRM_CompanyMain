# KYC registry dates backfill

Fills **Record last updated at CKYC / KRA** and **Record created at CKYC / KRA** on CKYC and KRA records that
were fetched **before** the `kyc-registry-last-updated` release. Records fetched after the release get them
automatically. The KYC Excel's **CKYC Last Updated** and **KRA Last Updated** columns read the same dates.

Run by Dev on production, once per production (`production_in`, `production_us`), after the release is live.
Nothing in the application writes to production for this; you run it.

## What it does

For every fetched CKYC or KRA record it reads the two dates from the record's own call log, exactly as a new
fetch does: the same method (`KycData#registry_dates_from_log`) the application uses.

- KRA: the last-modified and created dates CVL's inquiry gave (`APP_MODDT`, `APP_ENTRYDT`).
- CKYC: the "Last Updated on" and KYC date of the record CERSAI's search found (CKYC 1.0 only).
- Only records whose lookup succeeded get dates. A record that was never modified at KRA has no last-updated
  date; its created date is not put in its place.
- Uses `update_columns`: `updated_at` (which the KRA reuse window is measured from), status, the record and
  audits do not change, and no callback runs.
- Safe to run twice: a record whose dates already match is skipped, so the second run changes nothing.
- Records fetched through Digio have no CVL inquiry or CERSAI search in their log: no dates, counted as unchanged.
- One record failing is counted and logged, and the loop carries on.

## 1. Dry run (reads only)

```
bin/rails runner /tmp/kyc_registry_dates_backfill.rb
```

Save [the script below](#the-script) as `/tmp/kyc_registry_dates_backfill.rb` on the server, or paste it in
`bin/rails console`. Without `EXECUTE=1` it only counts, per source (`ckyc`, `kra`): `seen` (fetched records) and
`would_change` (records whose dates differ from their call log).

## 2. Run it

```
EXECUTE=1 bin/rails runner /tmp/kyc_registry_dates_backfill.rb
```

In the console: `ENV["EXECUTE"] = "1"` first. It prints `changed` and `failed` per source. Run the dry run again
afterwards: both sources should show `would_change=0`.

## 3. Spot check

Open the KRA Data page of a KYC that was looked up at KRA before the release: **Record created at KRA** shows a
date, and **Record last updated at KRA** a date or "Not available". Download that fund's KYC Excel: the last
column, **KRA Last Updated**, shows the same date.

## The script

One ruby block; the test of this change runs exactly this text.

```ruby
execute = ENV["EXECUTE"] == "1"
counts = Hash.new { |hash, source| hash[source] = { seen: 0, would_change: 0, changed: 0, failed: 0 } }

KycData.where.not(response: nil).find_each do |row|
  source = counts[row.source]
  source[:seen] += 1

  begin
    dates = row.registry_dates_from_log
    values = { registry_updated_on: dates[:updated], registry_created_on: dates[:created] }
    next if values.all? { |column, value| row[column] == value }

    source[:would_change] += 1
    next unless execute

    row.update_columns(values)
    source[:changed] += 1
  rescue StandardError => e
    source[:failed] += 1
    Rails.logger.error("Registry dates backfill failed for KycData #{row.id}: #{e.class}: #{e.message.truncate(200)}")
  end
end

puts(execute ? "EXECUTED" : "DRY RUN (set EXECUTE=1 to write)")
counts.each { |source, numbers| puts "#{source}: #{numbers.map { |key, value| "#{key}=#{value}" }.join(' ')}" }
```
