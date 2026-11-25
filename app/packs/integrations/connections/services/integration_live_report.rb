# A markdown report of what CapHive recorded for one real connection since a time: the connection, its
# Activity entries, what it linked, what waits for review and how its accounts are mapped. Written by
# `integrations:live:report` for a developer to read beside the manual checks in
# docs/modules/integrations/live_testing/<key>.md, and to attach to the test sign-off.
# Holds no secrets: credentials and connection settings are never printed (a Teams address is a secret).
class IntegrationLiveReport
  RUN_LIMIT = 200

  def initialize(connection, since:)
    @connection = connection
    @since = since
  end

  def markdown
    [header, activity, links, review_items, mappings, sign_off].compact.join("\n\n") << "\n"
  end

  private

  def header
    c = @connection
    owner = c.owner.try(:investor_name) || c.owner.try(:name) || c.owner.to_s
    <<~MD.chomp
      # #{c.provider_label} live check — #{c.name}

      | | |
      |---|---|
      | Connection | #{c.id} (#{c.provider}) |
      | Firm | #{c.entity.name} (#{c.entity_id}) |
      | Belongs to | #{c.owner_type} #{owner} (#{c.owner_id}) |
      | Status | #{c.status}#{" — #{c.last_error}" if c.last_error.present?} |
      | Connected | #{c.connected_at ? I18n.l(c.connected_at, format: :abbr_date_time) : '—'} by #{c.connected_by&.full_name || '—'} |
      | Enabled for the firm | #{IntegrationProviders.enabled?(c.entity, c.connector) ? 'yes' : 'NO'} |
      | Report covers | since #{I18n.l(@since, format: :abbr_date_time)}, written #{I18n.l(Time.current, format: :abbr_date_time)} |
      | Guide | #{IntegrationLiveCheck.guide_path(c.provider)} |
    MD
  end

  def activity
    runs = @connection.integration_sync_runs.where(created_at: @since..).order(id: :desc).limit(RUN_LIMIT).to_a
    return "## Activity\n\nNo Activity entries in this period." if runs.empty?

    rows = runs.map do |r|
      when_at = r.finished_at || r.started_at || r.queued_at
      [r.id, r.kind, r.trigger, r.event_name, r.status, r.read_count, r.written_count, r.skipped_count, r.failed_count,
       when_at ? I18n.l(when_at, format: :abbr_date_time) : "", r.error_message].map { |v| cell(v) }.join(" | ")
    end
    tally = runs.group_by(&:kind).map { |kind, list| "#{kind}: #{list.map(&:status).tally.map { |s, n| "#{n} #{s}" }.join(', ')}" }
    <<~MD.chomp
      ## Activity (#{runs.size}#{" — newest #{RUN_LIMIT}" if runs.size == RUN_LIMIT})

      #{tally.join(' · ')}

      | Entry | Kind | Trigger | Event | Status | Read | Written | Skipped | Failed | When | Error |
      |---|---|---|---|---|---|---|---|---|---|---|
      #{rows.map { |row| "| #{row} |" }.join("\n")}
    MD
  end

  def links
    scope = @connection.integration_record_links
    return nil unless scope.exists?

    counts = scope.group(:local_type, :external_type, :origin).count
    recent = scope.where(updated_at: @since..).count
    rows = counts.map { |(local, external, origin), n| "| #{local} | #{external} | #{origin} | #{n} |" }
    <<~MD.chomp
      ## Linked records (#{recent} changed in this period)

      | CapHive record | External record | Origin | Count |
      |---|---|---|---|
      #{rows.join("\n")}
    MD
  end

  def review_items
    scope = @connection.integration_review_items
    return nil unless scope.exists?

    pending = scope.where(status: "pending").order(id: :desc).limit(20).pluck(:id, :external_type, :external_id, :created_at)
    lines = pending.map { |id, type, ext, at| "| #{id} | #{type} | #{cell(ext)} | #{I18n.l(at, format: :abbr_date_time)} |" }
    <<~MD.chomp
      ## Review items (#{scope.group(:status).count.map { |s, n| "#{n} #{s}" }.join(', ')})

      #{pending.empty? ? 'Nothing waits for review.' : "Waiting for review (newest 20):\n\n| Item | Type | External id | Arrived |\n|---|---|---|---|\n#{lines.join("\n")}"}
    MD
  end

  def mappings
    accounts = @connection.integration_account_mappings
    fields = @connection.integration_field_mappings
    return nil unless accounts.exists? || fields.exists?

    parts = ["## Mappings"]
    parts << "Accounts: #{accounts.group(:status).count.map { |s, n| "#{n} #{s}" }.join(', ')}" if accounts.exists?
    parts << "Field mappings: #{fields.count} customised" if fields.exists?
    parts.join("\n\n")
  end

  def sign_off
    <<~MD.chomp
      ## Manual review

      Work through the manual tests in #{IntegrationLiveCheck.guide_path(@connection.provider)} and record each result here.

      | Test | Result (pass / fail) | Notes |
      |---|---|---|
      | | | |

      Tested by: ________  Date: ________
    MD
  end

  def cell(value) = value.to_s.gsub("|", "\\|").gsub(/\s+/, " ").first(120)
end
