# ④ A manual journal: a dated set of lines (account + amount in the account's natural sign) for something CapHive
# has no record of — the opening balance, paying a bill, depositing TDS, an auditor's adjustment.
#
# Lifecycle (stored status): draft → submitted → approved; submitted → draft on edit or reject. Approved is final:
# a mistake is fixed with a Reversal (a new journal). Only approved journals count in statements (⑤ Journals recipe).
# Approval is always two-person (design D7): the people in the preparer log (WithApprovalMakers, reused from
# maker–checker, D8) can never approve.
# Worked examples H10–H15, E22–E28, X12, X13 — openspec/changes/fund-ledger-derived/business-rules.md#3-manual-journals--phase-1
class FundLedgerJournal < ApplicationRecord
  include WithFolder
  include WithApprovalMakers

  # fund-ledger-simplify D5: Tally's voucher types — Payment (money left the bank), Receipt (money came in), Journal (no
  # money moved), Contra (between two of the fund's bank accounts) — beside the opening balance and Reverse's reversal.
  # "adjustment" is the kind journals had before D5: still valid, shown and filtered as Journal (L10). Stored as a string
  # (no migration); the English names here are the fallback for the site's own words (fund_ledger.voucher_types).
  KINDS = { "opening" => "Opening balance", "payment" => "Payment", "receipt" => "Receipt", "journal" => "Journal",
            "contra" => "Contra", "adjustment" => "Journal", "reversal" => "Reversal" }.freeze
  # The voucher types a journal can be given on the form or picked in the list filter
  VOUCHER_TYPES = %w[payment receipt journal contra].freeze
  # Kinds a person picks on the form (a reversal is created by Reverse)
  FORM_KINDS = (VOUCHER_TYPES + %w[opening]).freeze
  # Kinds the form keeps when it edits an older journal (a pre-D5 Adjustment stays an Adjustment until changed)
  EDITABLE_KINDS = (FORM_KINDS + %w[adjustment]).freeze
  STATUSES = { "draft" => "Draft", "submitted" => "Waiting for approval", "approved" => "Approved" }.freeze
  # E22 / E23: lines balance when the difference is under one cent
  TOLERANCE_CENTS = 1
  BALANCE_SHEET_TYPES = %w[asset liability capital].freeze
  # X14: attachments (invoice, challan, auditor's letter) are capped through Document's owner-defined limit
  MAX_DOCUMENT_SIZE = 10.megabytes

  audited associated_with: :fund
  has_associated_audits

  belongs_to :entity
  belongs_to :fund
  belongs_to :approved_by, class_name: "User", optional: true
  belongs_to :reversal_of, class_name: "FundLedgerJournal", optional: true
  # Journal import from Excel (H26): the upload that made it, and its Journal Ref there (both empty when typed in)
  belongs_to :import_upload, optional: true
  has_many :lines, class_name: "FundLedgerJournalLine", inverse_of: :journal, dependent: :delete_all
  accepts_nested_attributes_for :lines, allow_destroy: true, reject_if: ->(a) { a[:id].blank? && (a[:financial_statement_account_id].blank? || a[:amount_cents].blank?) }
  attr_readonly :entity_id, :fund_id

  validates :kind, inclusion: { in: KINDS.keys }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :journal_date, presence: true
  validates :description, presence: true, length: { maximum: 250 }
  validate :at_least_two_lines
  validate :accounts_of_fund
  validate :lines_balance
  validate :opening_rules
  validate :date_not_before_go_live
  validates :opening_key, uniqueness: { message: "This fund already has an opening balance" }, allow_nil: true
  validates :import_ref, length: { maximum: 40 }
  validate :import_ref_not_used

  # The Excel import's Journal Ref, never changed once saved (it is what blocks a second import of the same journal)
  attr_readonly :import_ref

  # One opening balance per fund (unique index on opening_key; MySQL has no partial indexes)
  before_validation { self.opening_key = kind == "opening" ? "opening-#{fund_id}" : nil }

  scope :approved, -> { where(status: "approved") }
  scope :pending, -> { where(status: "submitted") }

  def draft? = status == "draft"
  def submitted? = status == "submitted"
  def approved? = status == "approved"
  def opening? = kind == "opening"

  # The voucher type this journal shows as: a pre-D5 Adjustment is a Journal (L10)
  def voucher_type = kind == "adjustment" ? "journal" : kind

  # The site's word for the kind: "Contra" (India) or "Transfer" (US); "Opening balance", "Reversal"
  def kind_label = self.class.kind_label(kind)

  def self.kind_label(kind)
    type = kind == "adjustment" ? "journal" : kind.to_s
    I18n.t("fund_ledger.voucher_types.#{type}", locale: FundLedgerTerms.locale, default: KINDS[kind.to_s] || kind.to_s.humanize)
  end

  def status_label = STATUSES[status]

  # WithApprovalMakers reads this for the preparer log's "approved by a preparer" helper (not used for journals)
  def approved = approved?

  def approved_by_user_id = approved_by_id

  # Journals are never open-ended settlements (WithApprovalMakers#maker_checker_exempt?)
  def skip_journey? = false

  def editable?
    draft? || submitted?
  end

  def to_s
    "#{FundLedgerTerms.t(:journal_abbr)} ##{id} · #{description}"
  end

  # Read by Document#file_within_owner_limit (X14)
  def max_document_size = MAX_DOCUMENT_SIZE

  def folder_path
    "#{fund.folder_path}/Ledger Journals/#{id_or_random_int}"
  end

  # The journal's size: the sum of its asset lines' absolute amounts, else of every line / 2
  def size_cents
    kept = kept_lines
    asset = kept.select { |l| line_type(l) == "asset" }.sum { |l| l.amount_cents.to_d.abs }
    asset.positive? ? asset : kept.sum { |l| l.amount_cents.to_d.abs } / 2
  end

  # Δassets − (Δliabilities + Δcapital), with income/gain adding to capital and expenses reducing it (design §2.5)
  def imbalance_cents
    kept_lines.sum do |line|
      amount = line.amount_cents.to_d
      case line_type(line)
      # asset and expense lines on one side of the equation
      when "asset", "expense" then amount
      when "liability", "capital", "income", "gain_loss" then -amount
      else 0
      end
    end
  end

  def balanced?
    imbalance_cents.abs < TOLERANCE_CENTS
  end

  # A list of journals reads their accounts' types once (add-support-assistant-coverage, list_ledger_journals):
  # `types` is { account_id => account_type } for every line of the batch, so imbalance_cents asks nothing more.
  # @param types [Hash{Integer => String}]
  # @return [self]
  def preload_line_types(types)
    @line_type_ids = kept_lines.filter_map(&:financial_statement_account_id).uniq.sort
    @line_types = types.slice(*@line_type_ids)
    self
  end

  private

  def kept_lines
    lines.reject(&:marked_for_destruction?)
  end

  # Account type of a line: one query for every line's account (no per-line load), recomputed when the set of
  # accounts changes (a validation after an edit)
  def line_type(line)
    ids = kept_lines.filter_map(&:financial_statement_account_id).uniq.sort
    if @line_type_ids != ids
      @line_type_ids = ids
      @line_types = FinancialStatementAccount.where(id: ids).pluck(:id, :account_type).to_h
    end
    @line_types[line.financial_statement_account_id]
  end

  # X5 / X21: every line's account is one of this fund's accounts (one query for all lines)
  def accounts_of_fund
    ids = kept_lines.filter_map(&:financial_statement_account_id).uniq
    return if ids.empty?

    own = FinancialStatementAccount.where(id: ids, fund_id:).count
    errors.add(:base, "A line's account belongs to another fund") if own != ids.size
  end

  # X13: "A journal needs at least two lines"
  def at_least_two_lines
    errors.add(:base, "A journal needs at least two lines") if kept_lines.size < 2
  end

  # X12 / E23: "Lines don't balance: difference 0.30"
  def lines_balance
    return if kept_lines.size < 2 || balanced?

    diff = FundLedgerFormat.money(imbalance_cents, fund&.currency || "INR")
    errors.add(:base, "Lines don't balance: difference #{diff}")
  end

  # X13: balance-sheet accounts only, dated exactly on the go-live eve
  def opening_rules
    return unless opening?

    if kept_lines.any? { |l| (type = line_type(l)) && BALANCE_SHEET_TYPES.exclude?(type) }
      errors.add(:base, "An opening balance holds balance-sheet accounts only")
    end
    eve = fund&.fund_ledger_setting&.go_live_eve
    if eve.nil?
      errors.add(:base, "Choose the #{FundLedgerTerms.t(:ledger_start).downcase} before entering the opening balance")
    elsif journal_date != eve
      errors.add(:base, "The opening balance must be dated #{I18n.l(eve)}")
    end
  end

  # E75: a Journal Ref already imported for this fund (the unique index backs this up under a race)
  def import_ref_not_used
    return if import_ref.blank? || fund_id.nil?

    used = FundLedgerJournal.where(fund_id:, import_ref:).where.not(id:).pick(:id)
    errors.add(:base, "This Journal Ref was already imported (journal ##{used})") if used
  end

  # E28: only the opening balance may be dated before go-live
  def date_not_before_go_live
    return if opening? || journal_date.nil?

    go_live = fund&.fund_ledger_setting&.go_live_date
    errors.add(:base, "Only the opening balance can be dated before the #{FundLedgerTerms.t(:ledger_start).downcase}") if go_live && journal_date < go_live
  end
end
