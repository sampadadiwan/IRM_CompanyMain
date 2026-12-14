# Custom-field date clean-up (one-off)

Run once per production region after deploying the custom-field date and money filter fix
(`fix-custom-field-date-money-filters`). It rewrites Date custom-field values that are not stored as
`YYYY-MM-DD`, mostly old imports such as `20/02/2025`, into that form.

Until it runs, list filters on a Date custom field skip those records. For example,
*KYC Date greater than 01/01/2025* misses a commitment imported with `20/02/2025`. New saves are
already stored as `YYYY-MM-DD`, so this is needed only once.

Each value is read exactly as the existing "must be a valid date" check reads it. Day-first dates
(`20/02/2025`) keep showing the same date on the record page.

## Before applying

Run the dry run first (`apply = false`), save its output, and check it for:

- **`CHECK` lines.** The value has no 4-digit year, or the date read is outside 1900–2100. For example,
  `01-03-25` reads as 25 Mar 2001 and `45292` reads as 19 Oct 2045. The record page already shows
  these dates today. Ask the client whether they are right; if not, correct them on the record before
  applying, or leave them, since applying keeps the same date.
- **Ambiguous dates for US clients.** For a value like `03/01/2025` (both parts 12 or less), users
  with a US-English browser saw 1 March; after the clean-up everyone sees 3 January, which is how
  everyone else already saw it. Check these with clients that use US date format.
- **`SKIP` lines.** The value is not a date (for example `TBD`). It is left as it is and the record
  fails the date check on its next save. Someone needs to correct these on the record.

## Script

Paste into `bin/rails console` on production.

- **`apply = false`** (dry run): changes nothing and prints a `WOULD FIX` line per value.
- **`apply = true`**: writes the changes and prints a `FIX` line per value.
- **`entity_id = 123`**: limits the run to one company. Leave it `nil` for the whole region.

```ruby
apply = false
entity_id = nil

iso = /\A\d{4}-\d{2}-\d{2}\z/
fields = FormCustomField.joins(:form_type).where(field_type: "DateField")
fields = fields.where(form_types: { entity_id: }) if entity_id
fields = fields.pluck(:name, "form_types.id", "form_types.name").uniq
fixed = checks = skipped = errors = 0

fields.each do |name, form_type_id, model_name|
  klass = model_name.safe_constantize
  unless klass.is_a?(Class) && klass < ActiveRecord::Base && klass.include?(WithCustomField)
    puts "SKIP      form type ##{form_type_id} #{model_name}: not a custom-field record type"
    next
  end

  path = %($."#{name}")
  columns = [klass.primary_key, "json_fields", ("entity_id" if klass.column_names.include?("entity_id"))].compact
  # Only text values that are not already YYYY-MM-DD; nulls, numbers and "" are left alone
  scope = klass.unscoped.where(form_type_id:)
               .where("JSON_TYPE(JSON_EXTRACT(json_fields, ?)) = 'STRING'", path)
               .where("JSON_UNQUOTE(JSON_EXTRACT(json_fields, ?)) <> ''", path)
               .where("JSON_UNQUOTE(JSON_EXTRACT(json_fields, ?)) NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'", path)
               .select(*columns)

  scope.find_each(batch_size: 500) do |record|
    old = record.json_fields[name]
    label = "#{klass.name} ##{record.id} (entity #{record.try(:entity_id)}) #{name}: #{old.inspect}"
    next if old.blank?

    new_value = WithCustomField.normalize_date_value(old)
    unless new_value.is_a?(String) && new_value.match?(iso)
      puts "SKIP      #{label} (not a date)"
      skipped += 1
      next
    end

    check = old.to_s !~ /(?<!\d)\d{4}(?!\d)/ || !(1900..2100).cover?(new_value[0, 4].to_i)
    if apply
      # Re-read just before writing so a key edited since the scan is not lost. update_all, like
      # update_column, skips callbacks and audit, and also works on read-only snapshot rows
      row = klass.unscoped.where(klass.primary_key => record.id)
      current = row.pick(:json_fields)
      unless current.is_a?(Hash) && current[name] == old
        puts "SKIP      #{label} (changed since the scan)"
        skipped += 1
        next
      end
      row.update_all(json_fields: current.merge(name => new_value))
    end
    puts "#{apply ? 'FIX      ' : 'WOULD FIX'} #{label} -> #{new_value.inspect}#{' CHECK' if check}"
    fixed += 1
    checks += 1 if check
  rescue StandardError => e
    puts "ERROR     #{label || "#{klass.name} ##{record.id}"}: #{e.class}: #{e.message}"
    errors += 1
  end
end

puts "-- #{apply ? 'applied' : 'dry run'}: #{fixed} #{apply ? 'fixed' : 'would fix'} (#{checks} CHECK), " \
     "#{skipped} skipped, #{errors} errors"
```

To confirm, run it again with `apply = true`. It should print `0 fixed`.

## Notes

- The rewrite does not appear in a record's audit history and does not change its "updated at" time,
  so the console output is the only record of what changed. Keep the dry-run and apply outputs.
- No search index holds custom-field values, so nothing needs reindexing.
- Records without a form type are not touched, because their fields can't be known.
- Saved snapshots of a record (for example older portfolio investment snapshots) get the same date
  reformat, so filters on them behave the same. The date itself does not change.
