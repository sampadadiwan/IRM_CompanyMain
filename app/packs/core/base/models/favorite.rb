# A shortcut in the top bar's Favorites menu (openspec/changes/archive/2026-11-28-entity-level-favorites).
# level "user" = only its creator sees it; "entity" = pinned for every employee of the firm (D1).
# A favorite with a report follows that report's current link (D2); otherwise it opens the saved url.
class Favorite < ApplicationRecord
  extend Enumerize

  AI_DRAFT_CATEGORY = "AI draft".freeze
  # Pages inside CapHive only: "/..." but never "//host/...", one line, no spaces (X5)
  RELATIVE_PATH = %r{\A/(?!/)\S*\z}

  belongs_to :user
  belongs_to :entity
  belongs_to :report, optional: true

  enumerize :level, in: %w[user entity], default: "user"

  attr_readonly :entity_id

  before_validation :set_target_digest

  validates :title, presence: true
  validates :url, presence: true, format: { with: RELATIVE_PATH, allow_blank: true }
  # E2 one favorite per page per person (also the unique index); E9 one pin per page per firm
  validates :target_digest, uniqueness: { scope: %i[user_id entity_id level] }
  validates :target_digest, uniqueness: { scope: %i[entity_id level] }, if: -> { level.entity? }
  validate :report_in_firm
  validate :no_ai_draft_pin
  validate :report_page_not_already_saved

  after_commit :touch_owner

  # The digest that makes two favorites "the same": the report for a report favorite, else the link (D3)
  def self.digest_for(url:, report: nil)
    Digest::SHA256.hexdigest(report ? "report:#{report.id}" : url.to_s)
  end

  # Every digest that means "this page" (E13): on a report page the report, and also the page's link, which is how a
  # favorite of the report saved before report favorites existed was stored (the migration kept it a saved link)
  def self.digests_for(url:, report: nil)
    [digest_for(url:, report:), (digest_for(url:) if report)].compact
  end

  # Where opening the favorite goes (⑦ open)
  def destination
    report ? report.url : url
  end

  private

  def set_target_digest
    self.target_digest = self.class.digest_for(url:, report:)
  end

  def report_in_firm
    errors.add(:report, "must belong to this firm") if report && report.entity_id.present? && report.entity_id != entity_id
  end

  # E10 an AI draft report is private to its maker, so it can't be pinned for everyone
  def no_ai_draft_pin
    errors.add(:level, "can't be everyone for an AI draft report") if level.entity? && report&.category == AI_DRAFT_CATEGORY
  end

  # E13 a report favorite is "Already in favorites." when the user already saved the report page as a plain link
  def report_page_not_already_saved
    return unless report && level.user?

    saved = Favorite.where(user_id:, entity_id:, level: "user", target_digest: self.class.digest_for(url:))
                    .where.not(id:).exists?
    errors.add(:target_digest, :taken) if saved
  end

  # The top bar is cached per user and firm (cache_key("topbar")): touching the firm refreshes every employee's menu
  # for a pin, touching the user refreshes only theirs (D8). Skipped when that firm or user is itself being deleted
  # (E15): a hard delete leaves it destroyed, and touching a destroyed record raises.
  def touch_owner
    owner = level.entity? || saved_change_to_level? ? entity : user
    owner.touch if owner&.persisted?
  end
end
