# A fund-side review comment on a document: one WebViewer annotation (highlight, sticky note or reply)
# stored as its own cleaned XFDF snippet, so the author can be checked on every change (D6).
# Only the owning firm's staff ever see these (DocumentPolicy#fund_side?).
# openspec/changes/pdf-viewer-enhancements/design.md#③-comment-store
class DocumentComment < ApplicationRecord
  # The most comments one document may hold (E36)
  MAX_PER_DOCUMENT = 1000

  belongs_to :entity
  belongs_to :document
  belongs_to :user

  # Bell entries for this comment go when it does (design card ④ FAQ)
  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"

  # The firm is the document's, set on create and never changed (security item 2)
  attr_readonly :entity_id
  before_validation :copy_entity_from_document, on: :create

  validates :annotation_id, presence: true, length: { maximum: 64 }, uniqueness: { scope: :document_id }
  validates :in_reply_to, length: { maximum: 64 }
  validates :page_number, numericality: { only_integer: true, greater_than: 0 }
  validates :xfdf, presence: true
  validate :within_document_limit, on: :create

  # Alerts go out from a job, after the row is committed (D15)
  after_create_commit -> { DocumentCommentNotificationJob.perform_later(id) }

  # "u4512" - how the XFDF names this comment's author (D8)
  def self.author_key(user)
    "u#{user.id}"
  end

  # Deletes this comment and every reply to it, in one transaction - WebViewer removes the whole
  # thread when its root is deleted, so the server does the same (D9, E41)
  def destroy_thread
    transaction do
      document.document_comments.where(in_reply_to: annotation_id).find_each(&:destroy!)
      destroy!
    end
  end

  private

  def copy_entity_from_document
    self.entity_id = document&.entity_id
  end

  # At most MAX_PER_DOCUMENT comments per document
  def within_document_limit
    return unless document
    return if document.document_comments.count < MAX_PER_DOCUMENT

    errors.add(:base, "This document already has #{ActiveSupport::NumberHelper.number_to_delimited(MAX_PER_DOCUMENT)} comments.")
  end
end
