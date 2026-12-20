# KYC address titleize backfill

New and edited KYCs now have their **permanent address** and **correspondence address** written in title case on save
(`12 MG ROAD, ANDHERI EAST` becomes `12 Mg Road, Andheri East`). This script does the same for KYCs saved before.

Run by Dev on production, once per production (`production_in`, `production_us`), after the release is live.
Nothing in the application writes to production for this; you run it.

## What it does

- Words written in capitals become title case (`SUBASH ROAD FALNA Falna` becomes `Subash Road Falna Falna`). Words that
  already have lower case are left as written. `C/O`, state and road codes (`UP`, `NH`, `PO`, ...) and words that start
  with a digit (`4B`, `306116`) keep their capitals. An address entirely in lower case is title-cased throughout.
  An address with no capitals word of 4 or more letters was typed normally, so it is left as written: `12 MG Road, Bengaluru`
  stays. US state codes keep their capitals as their own part of the address (`NEWARK, NJ 07102`).
  This is the same rule the save uses (`InvestorKyc.titleize_address`).
- Writes with `update_columns`: verified KYCs stay verified, `updated_at` and audits do not change, no callback runs.
  The address is not in the search index, so nothing is reindexed.
- Safe to run twice: an address already in title case is skipped.
- One KYC failing is counted and logged, and the loop carries on.

## 1. Dry run (reads only)

Save [the script below](#the-script) as `/tmp/kyc_address_titleize_backfill.rb` on the server, or paste it in `bin/rails console`.

```
bin/rails runner /tmp/kyc_address_titleize_backfill.rb
```

Without `EXECUTE=1` it prints, per fund, how many KYCs would change and the first three before / after pairs.

## 2. Run it

```
EXECUTE=1 bin/rails runner /tmp/kyc_address_titleize_backfill.rb
```

In the console: `ENV["EXECUTE"] = "1"` first. Run the dry run again afterwards: every fund should show `would_change=0`.

## The script

One ruby block; the test of this change runs exactly this text.

```ruby
execute = ENV["EXECUTE"] == "1"
counts = Hash.new { |hash, fund| hash[fund] = { seen: 0, would_change: 0, changed: 0, failed: 0 } }
samples = Hash.new { |hash, fund| hash[fund] = [] }

InvestorKyc.includes(:entity).find_each do |kyc|
  fund_name = "#{kyc.entity_id} #{kyc.entity&.name}"
  fund = counts[fund_name]
  fund[:seen] += 1

  updates = { address: kyc.address, corr_address: kyc.corr_address }.filter_map do |column, text|
    titled = InvestorKyc.titleize_address(text)
    [column, titled] if titled != text
  end.to_h
  next if updates.empty?

  fund[:would_change] += 1
  samples[fund_name] << "#{kyc.id}: #{kyc.address.to_s.truncate(40)} => #{updates[:address].to_s.truncate(40)}" if samples[fund_name].size < 3
  next unless execute

  begin
    kyc.update_columns(updates)
    fund[:changed] += 1
  rescue StandardError => e
    fund[:failed] += 1
    Rails.logger.error("Address backfill failed for InvestorKyc #{kyc.id}: #{e.class}: #{e.message.truncate(200)}")
  end
end

puts(execute ? "EXECUTED" : "DRY RUN (set EXECUTE=1 to write)")
counts.each do |fund, numbers|
  puts "#{fund}: #{numbers.map { |key, value| "#{key}=#{value}" }.join(" ")}"
  samples[fund].each { |line| puts "  #{line}" }
end
```
