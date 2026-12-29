# ① A loan described in words, or by a term sheet, and what was made of it so far. It fills the first terms of a loan
# only when a person chooses "Use these terms"; until then nothing else changes. LoanTermsDraftAction makes every
# change a person asks for, LoanTermsDraftJob runs the AI.
#   sources   — sentences: [{no, text, page, affects_cash, why, listed}]; terms: { path => {sentences, by} };
#               not_used: [{term, value}] of what the AI gave without a sentence (X29)
#   questions — [{id, kind: question | assumption | check, path, text, status: open | done, answer}]
#   known_figures — [{which, cents}] a real payment the terms must keep giving
#   locked_paths  — terms a person typed: changed only when they agree (E39)
# Worked examples H41–H46, E37–E42 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsDraft < ApplicationRecord
  STATUSES = %w[drafting ready used failed].freeze
  MAX_DESCRIPTION = 10_000
  # What the borrower's text, and anything worked out from it, must never leave behind in a log or an exception mail (X31)
  self.filter_attributes += %i[description sources questions sent_context]

  belongs_to :entity
  belongs_to :loan, inverse_of: :loan_terms_drafts
  belongs_to :user
  belongs_to :source_document, class_name: "Document", optional: true
  has_many :rounds, -> { order(:round_no) }, class_name: "LoanTermsRound", dependent: :destroy, inverse_of: :loan_terms_draft
  has_many :loan_terms_versions, dependent: :nullify
  attr_readonly :entity_id, :loan_id, :user_id

  validates :status, inclusion: { in: STATUSES }
  validates :description, presence: { message: "is missing" }, length: { maximum: MAX_DESCRIPTION, message: "is longer than 10,000 characters" }
  validate { errors.add(:entity, "must be the loan's firm") if loan && entity_id != loan.entity_id }

  # Everything undo puts back, exactly as it was (H46)
  SNAPSHOT = %w[terms sources questions known_figures locked_paths].freeze

  # Uploaded without a word typed: the description is just the file's name
  def file_only? = source_document.present? && description == source_document.name

  def snapshot = attributes.slice(*SNAPSHOT)

  def terms = super || {}
  def questions = super || []
  def known_figures = super || []
  def locked_paths = super || []
  def sentences = Array(sources.to_h["sentences"])
  def term_sources = sources.to_h["terms"].to_h
  def not_used = Array(sources.to_h["not_used"])

  # Sentence number => the terms it filled
  def used_for = @used_for ||= term_sources.each_with_object(Hash.new { |h, k| h[k] = [] }) { |(path, s), out| Array(s["sentences"]).each { |no| out[no] << path } }

  # E38: a sentence that changes what is paid but isn't in the terms
  def cash_not_modelled? = sentences.any? { |s| s["affects_cash"] && !used_for.key?(s["no"]) }

  def open_items(kind) = questions.select { |q| q["kind"] == kind && q["status"] == "open" }

  # The round the AI is working on. One left behind by a stopped job no longer counts
  def running_round = rounds.find(&:running?)
  def proposal = rounds.to_a.rfind { |r| r.status == "proposed" }
  # What Undo would take back: the last change applied, never the first draft
  def undoable_round = rounds.to_a.rfind { |r| r.status == "applied" && r.kind != "draft" }

  def reload(*)
    @used_for = nil
    super
  end
end
