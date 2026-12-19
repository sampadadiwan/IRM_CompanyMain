# frozen_string_literal: true

# A firm's house rules for Jarvis (design D22, card ⑨): how amounts are SPOKEN (style and decimals, enforced by Rails in
# JarvisSpokenMoney), an "always answer in English" line and up to ten plain-text preferences. The last two are instruction text
# only: they are placed in the model's instruction after the fixed rules, flattened to one line each (JarvisInstruction), and
# can never widen what Jarvis reads or may do.
#
# One row per firm (unique entity_id). History is the audit trail (Trackable): the version of a record is its number of audits,
# a session stores the version it started with (jarvis_sessions.house_rules_version), and #rules_at rebuilds an older version
# for a reconnect (E128). A firm that never saved rules has no row: .for answers an unsaved record holding the defaults.
#
# @see openspec/changes/add-jarvis-console/design.md (D22), lld.md (Method Contracts)
class JarvisHouseRule < ApplicationRecord
  include Trackable.new(associated_with: :entity)

  STYLES = %w[by_currency indian international].freeze
  MAX_PREFERENCES = 10
  PREFERENCE_MAX = 200
  DECIMALS = (0..2)
  DEFAULTS = { amount_style: "by_currency", spoken_decimals: 1, answer_in_english: false, preferences: [] }.freeze

  belongs_to :entity
  belongs_to :updated_by, class_name: "User", optional: true

  # One record per firm and the firm never changes (X113)
  attr_readonly :entity_id

  # MySQL cannot give a JSON column a literal default, so the empty list is the model's
  attribute :preferences, :json, default: -> { [] }
  # Which kinds of briefing event the firm wants noted (add-jarvis-wow D64); same MySQL JSON-default reason. All off by default.
  attribute :briefing_kinds, :json, default: -> { [] }
  # The firm's review templates (owner, Dec 19, 2026), one per review kind: { "capital_call" => { "text", "items", "settings", "hidden",
  # "wording", "version", "applied_at", "applied_by_id" } }. Written only by #apply_review_template from a JarvisReviewTemplate check;
  # read by JarvisReviewSettings. Same MySQL JSON-default reason as above.
  attribute :review_templates, :json, default: -> { {} }

  validates :amount_style, inclusion: { in: STYLES }
  validate :limits_are_respected
  validate :briefing_switches_are_valid

  # @param entity [Entity]
  # @return [JarvisHouseRule] the firm's record, or an unsaved one holding the defaults (E132)
  def self.for(entity)
    rule = with_deleted.find_by(entity_id: entity.id)
    return new(DEFAULTS.merge(entity: entity)) unless rule
    return rule unless rule.deleted?

    # A soft-deleted row (Trackable is paranoid) still holds the unique entity_id, so building a new one failed on save (found on dev
    # for entity 157, 2026-12-18). Hand back that row from the defaults, as if it were new, with deleted_at cleared in memory only:
    # the form is a GET (read-only database role), and the row comes back when the admin saves. Its history stays in the audits.
    rule.assign_attributes(DEFAULTS.merge(deleted_at: nil))
    rule
  end

  # The textarea's text: one preference a line
  # The rules a sitting started under (the instruction the model was given): the firm's current rules when they have not changed
  # since, the version it started with otherwise, the defaults when it started before the firm had any
  def self.for_session(session)
    defaults = new(DEFAULTS)
    return defaults if session.house_rules_version.blank?

    rule = find_by(entity_id: session.entity_id)
    return defaults unless rule

    rule.updated_at <= session.created_at ? rule : rule.rules_at(session.house_rules_version)
  end

  def preferences_text
    Array(preferences).join("\n")
  end

  # E130 — split on lines, blank lines dropped, each line trimmed
  def preferences_text=(text)
    self.preferences = text.to_s.lines.map(&:strip).compact_blank
  end

  # @return [Integer, nil] how many times the record was saved (its audit count); nil for a record never saved
  def version
    return nil unless persisted?

    @version ||= audits.count
  end

  # The rules as they were at an earlier version, rebuilt from the audits' recorded changes (one query). The copy is frozen:
  # it is only read, to build the instruction a reconnect must repeat (E128).
  # @param number [Integer, nil] nil (a session that began before any rules existed) answers the defaults
  # @return [JarvisHouseRule]
  def rules_at(number)
    old = self.class.new(DEFAULTS.merge(entity_id: entity_id))
    return old.freeze if number.blank?

    audits.where(action: %w[create update]).where(version: ..number).reorder(:version).each do |audit|
      audit.audited_changes.each do |attribute, change|
        next unless DEFAULTS.key?(attribute.to_sym)

        # a create audit records the values, an update audit records [before, after]
        old[attribute] = audit.action == "create" ? change : change.last
      end
    end
    old.freeze
  end

  # @return [Hash, nil] the applied template of one review kind
  def review_template(kind) = review_templates.to_h[kind.to_s].presence

  # Stores a checked template as the kind's applied one, one version up. The check is run again here on the items, so only catalogue
  # values are ever stored, whatever the page posted. Saving is the caller's (the record's own audit is the history).
  # @param kind [String] a catalogue kind
  # @param text [String] the firm's words, kept to show and edit again
  # @param items [Array<Hash>] the preview's items
  # @param user [User]
  # @return [JarvisReviewTemplate::Check]
  def apply_review_template(kind, text:, items:, user:)
    check = JarvisReviewTemplate.check(kind, items)
    previous = review_template(kind).to_h
    self.review_templates = review_templates.to_h.merge(
      kind.to_s => { "text" => text.to_s.first(JarvisReviewTemplate::MAX_TEXT), "items" => check.items, "settings" => check.settings,
                     "hidden" => check.hidden, "wording" => check.wording, "version" => previous["version"].to_i + 1,
                     "applied_at" => Time.current.iso8601, "applied_by_id" => user.id }
    )
    self.updated_by = user
    check
  end

  # Back to the defaults for one kind: the template is removed, the next review runs as a firm without one
  def reset_review_template(kind, user:)
    self.review_templates = review_templates.to_h.except(kind.to_s)
    self.updated_by = user
  end

  # A form posts a hidden blank next to its checkboxes; it is not a kind
  def briefing_kinds=(list)
    super(Array(list).compact_blank)
  end

  private

  # D64 — only the four known kinds; the line for a "large payment" is a positive amount (major units)
  def briefing_switches_are_valid
    unknown = Array(briefing_kinds).map(&:to_s) - JarvisBriefingKinds::ALL
    errors.add(:base, "Unknown briefing kind: #{unknown.join(', ')}") if unknown.any?
    errors.add(:base, "Large payment must be more than 0") unless briefing_large_amount.to_d.positive?
  end

  def limits_are_respected
    list = Array(preferences)
    errors.add(:base, "At most #{MAX_PREFERENCES} preferences") if list.size > MAX_PREFERENCES
    errors.add(:base, "Each preference must be #{PREFERENCE_MAX} characters or fewer") if list.any? { |line| line.to_s.length > PREFERENCE_MAX }
    errors.add(:base, "Decimals must be 0, 1 or 2") unless DECIMALS.cover?(spoken_decimals.to_i) && spoken_decimals.to_s.match?(/\A\d+\z/)
  end
end
