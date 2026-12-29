# frozen_string_literal: true

# The four kinds of briefing event and how each is found (add-jarvis-wow D60, card ①; lld.md > Queries and Indexes). Each kind is
# ONE bounded query that plucks ids and dates only - the sweep never loads a record, and never reads money columns beyond the
# one threshold compare. Read only.
#
# Two kinds are TIME-based (a call or KYC that passed its date) and look at a fixed 7-day window; two are CURSOR-based (a payment
# or document created since the last sweep). Every row has a dedupe key, so looking at the same thing twice is harmless.
#
# Row shape: { kind:, subject_type:, subject_id:, fund_id:, occurred_at:, dedupe_key: }
class JarvisBriefingKinds
  ALL = %w[call_overdue kyc_expired payment_large documents_added].freeze
  # Events older than this are never noted nor kept (E408, E410)
  WINDOW = JarvisBriefingEvent::RETENTION
  # H402/E404 - a payment dated more than this many days before it was entered is history being keyed in, not news
  BACKDATE_DAYS = 2
  MAX_PER_RUN = 200
  # Documents belonging to these records are the ones a GP wants to hear about (D60)
  DOC_OWNERS = %w[Fund CapitalCall CapitalDistribution InvestorKyc].freeze
  DOC_SCAN_LIMIT = 2_000
  PAYMENT_SCAN_LIMIT = 2_000
  # R30 - files CapHive itself produces. Every template-generated document carries from_template_id (checked in
  # DocumentGeneratorBase), so these two owner tags only cover generated files with no template: data downloads
  # (ModelDownload, DocumentDownloadJob: "Generated") and AML reports ("AML"). Not "documents added" by a person (E405).
  SYSTEM_OWNER_TAGS = %w[Generated AML].freeze

  # What one kind found: its rows and, when the query hit its scan limit, the time the scan reached (so the cursor can resume there)
  Found = Struct.new(:rows, :scanned_to)

  class << self
    # @param kind [String] one of ALL
    # @param entity [Entity]
    # @param from [Time] the cursor, already clamped to the 7-day window (cursor kinds only)
    # @param now [Time]
    # @param rule [JarvisHouseRule] the firm's switches (the large-payment amount)
    # @return [Found]
    def rows(kind, entity:, from:, now:, rule:)
      case kind
      when "call_overdue" then call_overdue(entity, now)
      when "kyc_expired" then kyc_expired(entity, now)
      when "payment_large" then payment_large(entity, from, rule)
      when "documents_added" then documents_added(entity, from)
      else raise ArgumentError, "unknown briefing kind #{kind.inspect}"
      end
    end

    private

    # H401/E406/E408 - due in [today - 7 d, today) and not fully collected. A call due today is not late yet. Noted as of the
    # start of the day after its due date, so it is the same instant however late the sweep ran.
    def call_overdue(entity, now)
      today = now.to_date
      # Approved only: nobody has been asked for a draft call's money, so it cannot be late (as CapitalRemittance.late)
      calls = CapitalCall.where(entity_id: entity.id, approved: true, due_date: (today - WINDOW.in_days.to_i)...today)
                         .where("collected_amount_cents < call_amount_cents").pluck(:id, :fund_id, :due_date)
      Found.new(calls.map do |id, fund_id, due|
        row("call_overdue", "CapitalCall", id, fund_id, due.next_day.in_time_zone, "call_overdue:#{id}")
      end, nil)
    end

    # H403 - the KYC's expiry date has passed (the expiry day itself is still valid)
    def kyc_expired(entity, now)
      today = now.to_date
      kycs = InvestorKyc.where(entity_id: entity.id, expiry_date: (today - WINDOW.in_days.to_i)...today).pluck(:id, :expiry_date)
      Found.new(kycs.map do |id, expiry|
        row("kyc_expired", "InvestorKyc", id, nil, expiry.next_day.in_time_zone, "kyc_expired:#{id}:#{expiry.iso8601}")
      end, nil)
    end

    # H402/E402/E403/E404 - entered since the cursor, at or above the firm's line (major units; amount_cents is minor units, so
    # x100), and not dated more than BACKDATE_DAYS before it was entered. The date test is done here, not in SQL: DATE
    # arithmetic differs between MySQL and the sqlite test database, and the scan below is bounded and pluck-only. The
    # payment_date lower bound lets MySQL use its index: a payment entered after the cursor cannot be dated before cursor - 2 d.
    def payment_large(entity, from, rule)
      line = rule.briefing_large_amount.to_d * 100
      scan = CapitalRemittancePayment.where(entity_id: entity.id, created_at: from..)
                                     .where(payment_date: (from.to_date - BACKDATE_DAYS)..)
                                     .where(amount_cents: line..).order(:created_at, :id).limit(PAYMENT_SCAN_LIMIT)
                                     .pluck(:id, :fund_id, :created_at, :payment_date)
      kept = scan.select { |_id, _fund, created, paid| paid && paid >= created.to_date - BACKDATE_DAYS }
      Found.new(kept.map { |id, fund_id, created, _| row("payment_large", "CapitalRemittancePayment", id, fund_id, created, "payment_large:#{id}") },
                scan.size >= PAYMENT_SCAN_LIMIT ? scan.last[2] : nil)
    end

    # H404/E405 - documents people added to a fund, call, distribution or KYC since the cursor, one event per record and hour (so
    # an upload of nine files is one line). Templates, template-generated and system-generated files are not "added" (E405).
    # Document has no fund id of its own: only a Fund owner gives one for free; the inbox resolves the rest through the record.
    def documents_added(entity, from)
      scan = Document.where(entity_id: entity.id, created_at: from.., owner_type: DOC_OWNERS, template: false, from_template_id: nil)
                     .where("documents.owner_tag IS NULL OR documents.owner_tag NOT IN (?)", SYSTEM_OWNER_TAGS)
                     .order(:created_at, :id).limit(DOC_SCAN_LIMIT).pluck(:owner_type, :owner_id, :created_at)
      groups = scan.group_by { |type, owner_id, created| [type, owner_id, created.strftime("%Y%m%d%H")] } # machine key, not a display format
      rows = groups.map do |(type, owner_id, hour), items|
        row("documents_added", type, owner_id, type == "Fund" ? owner_id : nil, items.last[2], "documents_added:#{type}:#{owner_id}:#{hour}")
      end
      Found.new(rows, scan.size >= DOC_SCAN_LIMIT ? scan.last[2] : nil)
    end

    def row(kind, type, id, fund_id, occurred_at, key)
      { kind:, subject_type: type, subject_id: id, fund_id:, occurred_at:, dedupe_key: key }
    end
  end
end
