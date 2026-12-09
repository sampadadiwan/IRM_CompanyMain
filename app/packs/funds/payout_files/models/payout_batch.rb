# frozen_string_literal: true

# ⑥ One payout file download for a distribution: Batch #n, the exact file as downloaded, and the payments it holds.
# While open, its payments are left out of new files (H18) until they are completed or the batch is cancelled (H19).
# openspec/changes/distribution-payout-files/design.md (card ⑥); lld "Schema Detail"
class PayoutBatch < ApplicationRecord
  include FileUploader::Attachment(:file)

  STATUSES = %w[open cancelled].freeze
  KIND_LABELS = { "nacha" => "NACHA", "bank_template" => "Bank template" }.freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :capital_distribution
  # A user removed later is soft-deleted; the batch still names them
  belongs_to :created_by, -> { with_deleted }, class_name: "User"
  belongs_to :cancelled_by, -> { with_deleted }, class_name: "User", optional: true
  has_many :payout_batch_items, dependent: :destroy

  audited except: %i[approvers_notified_at updated_at file_data]
  attr_readonly :entity_id, :fund_id, :capital_distribution_id, :number

  validates :number, :kind, :effective_date, :currency, :file_name, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :kind, inclusion: { in: PayoutFileFormat::KINDS }
  validates :cancel_reason, length: { minimum: 10, maximum: 500 }, if: :cancelled?
  monetize :total_cents, with_currency: ->(batch) { batch.currency }

  scope :open_batches, -> { where(status: "open") }

  # E79 — the tab's rows with "n of m completed" in one query: an item whose payment is gone counts as done (E69)
  scope :with_progress, lambda {
    left_joins(:payout_batch_items)
      # A soft-deleted payment is treated as gone (done), as completed_count and the batch view treat it
      .joins("LEFT JOIN capital_distribution_payments cdp ON cdp.id = payout_batch_items.capital_distribution_payment_id AND cdp.deleted_at IS NULL")
      .group("payout_batches.id")
      .select("payout_batches.*, COUNT(payout_batch_items.id) AS items_count, " \
              "SUM(CASE WHEN payout_batch_items.id IS NOT NULL AND (cdp.id IS NULL OR cdp.completed = TRUE) THEN 1 ELSE 0 END) AS completed_count")
  }

  # H18 — payment id → number of the open batch holding it
  def self.held_payment_ids(capital_distribution_id)
    PayoutBatchItem.joins(:payout_batch)
                   .where(payout_batches: { capital_distribution_id:, status: "open" })
                   .pluck(:capital_distribution_payment_id, "payout_batches.number").to_h
  end

  # E40 — the next weekday (bank holidays are the user's to pick around)
  def self.default_effective_date(today = Date.current)
    date = today + 1
    date += 1 while date.saturday? || date.sunday?
    date
  end

  def open? = status == "open"
  def cancelled? = status == "cancelled"
  def kind_label = KIND_LABELS.fetch(kind, kind)
  def to_s = "Batch ##{number}"

  # Completed count, from with_progress when it was used, else one query per load of the batch (the batch view asks
  # for it through the badge, closed?, cancel? and complete?); reload — and so with_lock — counts afresh
  def completed_count
    return self[:completed_count].to_i if has_attribute?(:completed_count)

    @completed_count ||= payout_batch_items.where.not(capital_distribution_payment_id: CapitalDistributionPayment.where(capital_distribution_id:, completed: false).select(:id)).count
  end

  def reload(*)
    @completed_count = nil
    super
  end

  # D10 — every payment it holds is completed (or deleted): nothing left to cancel or complete
  def closed?
    completed_count >= payments_count
  end

  # H19, H21, E64–E66 — releases its unpaid payments for a new file; the file itself is kept.
  # X27 a refused reason, X28/X29 a batch no longer cancellable: false, with the error, and the batch left as it was.
  def cancel!(by:, reason:)
    with_lock do
      if !open? || closed?
        errors.add(:base, "#{self} can no longer be cancelled")
        false
      elsif update(status: "cancelled", cancelled_by: by, cancelled_at: Time.current, cancel_reason: reason.to_s.strip)
        true
      else
        # The refused values go (restore_attributes keeps the errors for the popup)
        restore_attributes
        false
      end
    end
  end
end
