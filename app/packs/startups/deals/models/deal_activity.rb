class DealActivity < ApplicationRecord
  include Trackable.new(associated_with: :deal_investor)

  include WithFolder

  attr_accessor :has_documents_nested_attributes

  enum :status, { Incomplete: "incomplete", Complete: "complete", Skip: "skip", Template: "template" }

  acts_as_list scope: %i[deal_id deal_investor_id], column: :sequence

  default_scope { order(sequence: :asc) }

  belongs_to :deal, touch: true
  attr_readonly :deal_id # never moves to another deal (funds_api_security_policy_plan.md, B)
  belongs_to :deal_investor, optional: true
  belongs_to :entity

  # Derived activities are investor-specific copies generated from this template (linked via template_id).
  # Cascade destroy so deleting a template removes all investor copies.
  has_many :derived_activities, class_name: "DealActivity", foreign_key: :template_id, dependent: :destroy

  # { template_id => number of investor steps derived from it } for a list of templates, in ONE
  # grouped query — the template list shows this count in each row's delete popup, and asking each
  # row's derived_activities.count was an N+1 (one COUNT per template).
  def self.derived_counts_for(templates)
    # unscope(:order): the default scope's ORDER BY sequence is invalid next to GROUP BY on MySQL
    unscope(:order).where(template_id: templates.map(&:id)).group(:template_id).count
  end

  delegate :investor_name, to: :deal_investor, allow_nil: true
  delegate :name, to: :entity, prefix: :entity
  delegate :name, to: :deal, prefix: :deal

  has_rich_text :details
  validates :title, :days, presence: true
  validates :status, length: { maximum: 20 }
  validates :completed, length: { maximum: 5 }
  validates :status_temp, length: { maximum: 20 }, allow_blank: true

  scope :templates, ->(deal) { where(deal_id: deal.id).where(deal_investor_id: nil).order(:sequence) }
  scope :not_templates, ->(deal) { where(deal_id: deal.id).where.not(deal_investor_id: nil).order(:sequence) }

  before_save :set_defaults
  before_destroy :clear_investor_activity_pointer, if: :Template?
  after_commit :recreate_activities, unless: :destroyed?

  # Completing a step is an interaction with the investor, alongside a note's "On"
  # date and a task's completed_on.
  #
  # It has to live here rather than on DealInvestor. CompleteDealActivity saves the
  # investor only when the step just completed is its *current* one and another
  # incomplete step follows it — so completing the last step, or ticking one out of
  # order, never reached DealInvestor's own callbacks. Every completion route
  # (the grid's inline dropdown, #toggle_completed, PerformActivityAction's
  # `Complete!`) goes through save, so this one hook covers them all.
  after_save :register_investor_interaction, if: :saved_change_to_status?

  validate :check_done

  def set_defaults
    self.status = "Template" if deal_investor_id.nil?
  end

  # Templates are excluded for free: set_defaults forces their status to "Template",
  # and they have no deal_investor to register against.
  def register_investor_interaction
    return unless Complete?

    deal_investor&.register_interaction(Time.zone.today)
  end

  def clear_investor_activity_pointer
    # DealInvestor.deal_activity_id stores the template id; clear it so investors
    # don't point to a deleted template after cascade destroy.
    DealInvestor.where(deal_id: deal_id, deal_activity_id: id).update_all(deal_activity_id: nil)
  end

  def check_done
    errors.add(:documents, "required for completing the activity") if Complete? && docs_required_for_completion && !(has_documents_nested_attributes || documents.present?)
    # TODO: completed is not used anymore; update below validation
    errors.add(:details, "required for marking N/A") if completed == "N/A" && details_required_for_na && details.blank?
  end

  def recreate_activities
    # If the deal has already started && this template for the deal is saved
    if status == "Template"
      # Then we recreate the activities for the deal
      GenerateDealActivitiesJob.perform_later(deal_id, "Deal")
    end
  end

  def completed_status
    Complete? ? "Yes" : "No"
  end

  def to_s
    "#{title} : #{investor_name}"
  end

  def folder_path
    if deal_investor.present?
      "#{deal_investor.folder_path}/Steps/#{title.delete('/')}"
    else
      "#{deal.folder_path}/Steps/#{title.delete('/')}"
    end
  end

  def folder_type
    :regular
  end
end
