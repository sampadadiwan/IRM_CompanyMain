
namespace :partitions do
  desc "Ensure the next calendar year's partition exists for account_entries"
  task ensure_account_entries: :environment do
    conn = ActiveRecord::Base.connection
    current_year = Time.current.year
    required_year = current_year + 1  # e.g. if now is 2025, we only care about 2026

    # Get existing yearly partitions (p2023, p2024, ...); pmax is the catch-all
    partitions = conn.select_values(<<~SQL)
      SELECT PARTITION_NAME
      FROM information_schema.PARTITIONS
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'account_entries'
    SQL

    years = partitions.grep(/\Ap\d{4}\z/).map { |p| p.delete_prefix("p").to_i }.sort
    Rails.logger.info { "Current partitions: #{years.join(', ')} + pmax" }
    Rails.logger.info { "Next calendar year required: #{required_year}" }

    # ✅ Idempotence: if partition already exists, exit
    if years.include?(required_year)
      msg = "✅ Partition for #{required_year} already exists. Nothing to do."
      Rails.logger.info { msg }
      EntityMailer.with(subject: "#{Rails.env}: Partition Check PASSED", msg: { process: "PARTITION CHECK", result: "SKIPPED", message: msg }).notify_info.deliver_now
      next
    end

    # Safety: with no yearly partitions there is nothing to extend
    if years.empty?
      msg = "❌ ERROR: account_entries has no yearly partitions. Partition the table first."
      Rails.logger.error { msg }
      EntityMailer.with(subject: "#{Rails.env}: Partition Check FAILED", msg: { process: "PARTITION CHECK", result: "FAILED", message: msg }).notify_info.deliver_now
      abort(msg)
    end

    # Safety: a later year exists but the required one does not, so pmax cannot supply it
    if years.max > required_year
      msg = "❌ ERROR: p#{required_year} is missing but p#{years.max} exists. Fix the partitions by hand."
      Rails.logger.error { msg }
      EntityMailer.with(subject: "#{Rails.env}: Partition Check FAILED", msg: { process: "PARTITION CHECK", result: "FAILED", message: msg }).notify_info.deliver_now
      abort(msg)
    end

    # Every year after the latest partition, so a missed run is caught up too
    new_years = ((years.max + 1)..required_year).to_a
    definitions = new_years.map { |year| "PARTITION p#{year} VALUES LESS THAN (#{year + 1})" }
    definitions << "PARTITION pmax VALUES LESS THAN MAXVALUE"

    # Split pmax in one statement: rows already in it move to their year, none are lost.
    # Writes to the whole table wait while those rows are copied (instant when pmax is empty).
    Rails.logger.info { "Adding partitions for #{new_years.join(', ')}..." }
    begin
      conn.execute("ALTER TABLE account_entries REORGANIZE PARTITION pmax INTO (#{definitions.join(', ')})")
    rescue ActiveRecord::ActiveRecordError => e
      # The mail is the only signal from an unattended run, so send it before failing
      msg = "❌ ERROR: could not add partitions: #{e.message}"
      Rails.logger.error { msg }
      EntityMailer.with(subject: "#{Rails.env}: Partition Check FAILED", msg: { process: "PARTITION CHECK", result: "FAILED", message: msg }).notify_info.deliver_now
      raise
    end
    msg = "✅ Partitions added successfully: #{new_years.map { |year| "p#{year}" }.join(', ')}"
    Rails.logger.info { msg }
    EntityMailer.with(subject: "#{Rails.env}: Partition Check PASSED", msg: { process: "PARTITION CHECK", result: "PASSED", message: msg }).notify_info.deliver_now
  end
end
