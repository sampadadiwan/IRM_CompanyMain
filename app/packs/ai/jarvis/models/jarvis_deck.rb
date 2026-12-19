# frozen_string_literal: true

# An IC deck Jarvis built for one person (add-jarvis-wow D67, D69): up to MAX_SLIDES slides copied, as DATA, from the answers Jarvis
# showed in a sitting (JarvisDeckBuilder). The figures are fixed at build time: the deck is never re-queried and no number in it
# came from the model. It outlives the sitting's 15-minute cache and is deleted with the firm's Jarvis retention.
#
# Review gate (D69): a deck is `draft` until its owner marks it `reviewed`; downloads unlock only while reviewed. Changing any
# slide title afterwards returns it to draft, so what was downloaded was what was checked. This is a deliberate step, not security
# (the person could screenshot), and nothing here is shared: a deck is one person's working notes (JarvisDeckPolicy).
#
# Audited like other records, but the table has no deleted_at, so it uses `audited` directly rather than Trackable (which adds
# acts_as_paranoid). A deck is really deleted by its owner or by retention.
#
# @see openspec/changes/add-jarvis-wow/design.md (D67, D69, card ⑦), lld.md (Method Contracts)
class JarvisDeck < ApplicationRecord
  STATUSES = %w[draft reviewed].freeze
  # Was 3 (D67); a deck of the whole sitting needs room (owner, Dec 19, 2026)
  MAX_SLIDES = 12
  TITLE_MAX = 80
  ROWS_PER_SLIDE = 12
  MAX_BYTES = 65_536
  TOO_LARGE = "That deck is too large — ask for fewer rows."

  audited associated_with: :entity
  has_associated_audits

  belongs_to :entity
  belongs_to :user
  belongs_to :jarvis_session
  belongs_to :reviewed_by, class_name: "User", optional: true

  # Who owns the deck and where it lives never move (X407)
  attr_readonly :entity_id, :user_id, :jarvis_session_id

  # MySQL cannot give a JSON column a literal default; the builder always sets slides
  attribute :slides, :json, default: -> { [] }

  validates :status, inclusion: { in: STATUSES }
  validates :title, length: { in: 1..TITLE_MAX }
  validate :slides_are_valid

  def reviewed? = status == "reviewed"

  # E420 — the owner confirms the figures; downloads unlock. with_lock so a title edit racing the review cannot leave
  # "reviewed" on a deck whose titles changed after the click.
  # @param reviewer [User]
  # @return [JarvisDeck] self
  def review!(reviewer)
    with_lock do
      update!(status: "reviewed", reviewed_at: Time.current, reviewed_by: reviewer)
    end
    self
  end

  # H410, E420, X406 — new slide titles ({ "0" => "text" }); only titles are ever settable, never figures (X408). A title that
  # really changes returns a reviewed deck to draft. Nothing is saved when a title is blank or too long (the old ones stay).
  # @param titles [Hash{String, Integer => String}] slide index => title
  # @raise [ActiveRecord::RecordInvalid]
  def retitle!(titles)
    with_lock do
      changed = false
      list = slides.map(&:dup)
      titles.to_h.each do |index, text|
        position = Integer(index.to_s, exception: false)
        slide = position && position >= 0 ? list[position] : nil
        next unless slide

        text = text.to_s.squish
        changed ||= slide["title"] != text
        slide["title"] = text
      end
      self.slides = list
      if changed && reviewed?
        self.status = "draft"
        self.reviewed_at = nil
        self.reviewed_by = nil
      end
      save!
    end
    self
  end

  # "Fund II IC notes · 18/12/2026.pptx"-safe name: the deck title with only letters, digits, space, dot, dash and underscore
  # (design D68). The date is a machine format (CLAUDE.md), added by the browser.
  def file_stem
    title.to_s.tr("/", "-").gsub(/[^\w .-]/, "").squish.presence || "IC deck"
  end

  private

  def slides_are_valid
    list = slides
    return errors.add(:base, "A deck needs slides") unless list.is_a?(Array) && list.any?

    errors.add(:base, "A deck holds at most #{MAX_SLIDES} slides") if list.size > MAX_SLIDES
    titles = list.map { |slide| slide.is_a?(Hash) ? slide["title"].to_s.squish : "" }
    errors.add(:base, "Slide titles can't be blank") if titles.any?(&:empty?)
    errors.add(:base, "Slide titles can be at most #{TITLE_MAX} characters") if titles.any? { |text| text.length > TITLE_MAX }
    errors.add(:base, TOO_LARGE) if list.to_json.bytesize > MAX_BYTES
  end
end
