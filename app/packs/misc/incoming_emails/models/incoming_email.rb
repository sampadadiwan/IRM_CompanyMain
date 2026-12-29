# SendGrid (login using support@caphive.com) is used to route incoming emails to our app
# We have setup godaddy domain to route emails to SendGrid
# email@local.caphive.app, email@dev.caphive.app and email@prod.caphive.app are all routed to SendGrid
# SendGrid then forwards the email to our app with the original email address as the recipient
# InboundEmailReceive works out the firm and the record (or that a person must choose) and saves it here.
# An email with no owner is waiting in Needs Filing; there is no separate status.
# Design: openspec/changes/smart-email-filing/design.md

class IncomingEmail < ApplicationRecord
  include WithFolder
  # Who filed or moved it, and from where to where. Only on an edit, and never the body
  audited only: %i[owner_type owner_id filed_by_user_id filing_reason], on: %i[update destroy]

  # Why an email was filed where it is, and why one waits: shown by IncomingEmailHelper
  FILED_REASONS = %w[contact contact_kyc record_address by_hand].freeze
  WAITING_REASONS = %w[outside_sender not_verified no_match many_stakeholders no_kyc many_kycs no_access
                       old_address record_gone filing_off].freeze

  belongs_to :owner, polymorphic: true, optional: true
  belongs_to :entity
  belongs_to :filed_by_user, class_name: 'User', optional: true
  # The verified staff member who sent it in, nil for anyone else
  belongs_to :sender_user, class_name: 'User', optional: true

  # Arrived, but not on any record yet (design.md, D1)
  scope :needs_filing, -> { where(owner_id: nil) }

  validates :filing_reason, inclusion: { in: FILED_REASONS + WAITING_REASONS }, allow_nil: true
  # M22 — the owner must be in the email's own firm, checked when it is set or changed (create, or an
  # edit that sends owner_id / owner_type), so an email can't be filed against another firm's record.
  # Every writer (SendGrid, mail add-ins, the controller) already takes the firm from the owner.
  # Worked examples M22-1, M22-2 — docs/security/security_review_2026_10.md#core--misc--medium-and-low
  validate { validate_parent_in_own_firm(:owner) if entity_id.present? && (will_save_change_to_owner_id? || will_save_change_to_owner_type?) }

  # Blank must become NULL, not "". idx_incoming_emails_dedup is unique across
  # (entity_id, internet_message_id, owner_type, owner_id), and while both MySQL and SQLite
  # allow repeated NULLs in a unique index, they do not allow repeated "". A client that
  # cannot supply a Message-ID sends an empty string, which would otherwise make two
  # completely unrelated emails collide and the second one be reported as "already filed"
  # against the first.
  normalizes :internet_message_id, with: ->(value) { value.presence }
  normalizes :message_id, with: ->(value) { value.presence }

  # ---- The Filter card on All Incoming Emails ----
  # E30 — Edge case: a company admin finds one email among many
  #   openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1
  # The words the list shows, so a person can type what they see and not a stored code
  RECORD_KINDS = { "Investor" => "Stakeholder", "InvestorKyc" => "KYC", "CapitalCommitment" => "Commitment", "Fund" => "Fund" }.freeze
  FILED_WORDS = { "contact" => "Automatically", "contact_kyc" => "Automatically", "record_address" => "Sent to this record's address",
                  "by_hand" => "By hand" }.freeze

  # SQL that turns a column's stored values into those words; built from the constants above only, never from input
  def self.words_sql(column, words, otherwise)
    whens = words.map { |value, word| "WHEN #{connection.quote(value)} THEN #{connection.quote(word)}" }.join(" ")
    Arel.sql("(CASE #{column} #{whens} ELSE #{otherwise} END)")
  end

  # The list's Received column: emails from before received_at existed show when they were saved
  ransacker(:received_at, type: :datetime) { Arel.sql("COALESCE(incoming_emails.received_at, incoming_emails.created_at)") }
  ransacker(:filed_on) { words_sql("incoming_emails.owner_type", RECORD_KINDS, "'Needs filing'") }
  # A waiting email has no "how" yet; an older filing has a person but no stored reason
  ransacker(:how_it_was_filed) do
    words_sql("incoming_emails.filing_reason", FILED_WORDS, "(CASE WHEN incoming_emails.owner_id IS NULL THEN 'Needs filing' ELSE 'By hand' END)")
  end
  # The stakeholder of the record it is on, whichever kind that is (a fund has none)
  ransacker(:stakeholder) do
    Arel.sql(<<~SQL.squish)
      (SELECT investors.investor_name FROM investors WHERE investors.id = (CASE incoming_emails.owner_type
        WHEN 'Investor' THEN incoming_emails.owner_id
        WHEN 'InvestorKyc' THEN (SELECT investor_kycs.investor_id FROM investor_kycs WHERE investor_kycs.id = incoming_emails.owner_id)
        WHEN 'CapitalCommitment' THEN (SELECT capital_commitments.investor_id FROM capital_commitments WHERE capital_commitments.id = incoming_emails.owner_id)
        END))
    SQL
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[body cc_emails filed_on forwarded_from from how_it_was_filed received_at stakeholder subject to]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def to_s
    "From: #{from}, Subj: #{subject}"
  end

  # Removes this filing without taking the shared folder — and other emails' documents —
  # with it.
  #
  # #folder_path resolves to one folder per (owner, sender), and setup_document_folder
  # reuses an existing folder at that path, so every email from the same sender to the same
  # investor shares one Folder. WithFolder then attaches that folder to the email twice
  # over: `belongs_to :document_folder, dependent: :destroy` and
  # `has_many :folders, as: :owner, dependent: :destroy`, where the owner is whichever
  # email most recently materialised it. Folder itself declares
  # `has_many :documents, dependent: :destroy`.
  #
  # So a plain destroy of one filing can delete the shared folder through *either* path and
  # take every document in it, including other emails' attachments. Both links are severed
  # here; the folder is handed to another email that still points at it, or left ownerless
  # rather than deleted. This email's own attachments still cascade through
  # `has_many :documents, as: :owner, dependent: :destroy`, which is intended.
  def destroy_filing!
    release_folder!
    destroy!
  end

  # Lets go of the folder without deleting it (see destroy_filing!), so the email can be deleted or moved
  def release_folder!
    folder = document_folder_id.present? ? Folder.find_by(id: document_folder_id) : nil
    update_column(:document_folder_id, nil) if document_folder_id.present?

    if folder && folder.owner_type == self.class.name && folder.owner_id == id
      # document_folder_id is already cleared above, so this cannot find self.
      heir_id = IncomingEmail.where(document_folder_id: folder.id).limit(1).pick(:id)
      folder.update_columns(owner_id: heir_id, owner_type: heir_id ? self.class.name : nil)
    end

    # The loaded copy still points at the folder: forget it, so nothing cascades into it
    association(:document_folder).reset
    folders.reset
    folder
  end

  def waiting?
    owner_id.nil?
  end

  # Puts this email and its files on a record. IncomingEmailMove checks who may; call it inside a lock.
  # H5, H6 — Happy path: choose a record, or move to another one
  #   openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1
  def file_on!(new_owner, user:)
    # 1. Leave the old folder. E11 — other emails from the same sender keep their files in it
    was_waiting = waiting?
    old_folder = release_folder!

    # 2. The new record; the suggestions have done their work
    update!(owner: new_owner, filed_by_user: user, filing_reason: "by_hand", filing_suggestions: nil)

    # 3. The files follow into the new record's folder
    new_folder = setup_document_folder
    documents.each do |document|
      document.update!(folder: new_folder)
      # E33 — whoever could open them on the old record must not keep that: start again from the new folder's access
      document.access_rights.destroy_all
      document.access_rights.reset
      document.setup_access_rights
    end

    # 4. A waiting email's folder was only its own: nothing is left in it
    old_folder.destroy! if was_waiting && old_folder && old_folder.documents.none? && old_folder.children.none?
  end

  # E22 — Edge case: investors must not see emails about them. A new folder copies its parent's access rights
  # and files copy their folder's, so an LP given the KYC's folder would get these too. Drop the inherited
  # investor grants; one a person made on this very folder has no parent grant and stays.
  #   openspec/changes/smart-email-filing/business-rules.md#4-record-addresses--phase-3
  def setup_document_folder
    return if document_folder_id.present?

    folder = super
    return folder if folder.nil?

    email_folders = [folder, folder.parent].compact.reject { |f| f.full_path == "/" }
    AccessRight.where(owner_type: "Folder", owner_id: email_folders.map(&:id), user_id: nil)
               .where.not(parent_access_right_id: nil).find_each(&:destroy)
    folder.access_rights.reset
    folder
  end

  # SendGrid posts attachments as attachment1, attachment2, ... alongside the mail fields.
  # Worked examples H2-H, H2-6 — docs/security/security_review_2026_10.md#h2--sendgrid-inbound-email
  def save_attachments(params)
    attachment_keys = params.keys.select { |k| k.start_with?("attachment") && params[k].is_a?(ActionDispatch::Http::UploadedFile) }
    return if attachment_keys.empty?

    # H2-6: the From header is the sender's claim, not proof. Credit the documents to the sender only
    # when they are someone the owner's firm knows; otherwise to the support user, never to an
    # arbitrary employee of the firm. Resolved once, outside the loop.
    user = credited_sender || User.support_users.first
    failures = save_uploaded_attachments(attachment_keys.map { |key| params[key] }, user: user)
    # The webhook still answers 200 (the email itself is filed); say why an attachment is missing
    Rails.logger.warn { "IncomingEmail #{id}: attachments not saved: #{failures.join('; ')}" } if failures.any?
  end

  # The user the From address names, if they are staff of the owner's firm or one of its stakeholder
  # contacts (an approved investor access of that firm). nil for anyone else (H2-H, H2-6).
  def credited_sender
    # The bare address out of "Name <someone@example.com>": the LAST <...>, since a display name can hold
    # another person's address ("<ravi@acme.com>" <x@evil.com>), as InboundEmail#from_address
    address = from.to_s.scan(/<([^<>]+)>/).flatten.last || from.to_s.strip
    return nil if address.blank? || entity_id.nil?

    sender = User.find_by(email: address.downcase)
    return nil if sender.nil?

    # Staff of the owner's firm
    return sender if sender.entity_id == entity_id
    # A stakeholder contact of the owner's firm
    return sender if InvestorAccess.exists?(entity_id:, email: sender.email, approved: true)

    nil
  end

  # Shared attachment path, used by the SendGrid webhook above and by the Outlook/Gmail
  # add-ins via MailFilingCreate. The add-ins attribute the documents to the filing user;
  # SendGrid has no signed-in user and resolves one from the sender.
  # @param files [Array<ActionDispatch::Http::UploadedFile>]
  # @param user [User] who the resulting Documents are attributed to
  # @return [Array<String>] messages for files that could not be saved, so callers can
  #   report a partial failure instead of a clean success with documents missing
  def save_uploaded_attachments(files, user:)
    Array(files).compact.filter_map do |file|
      document = documents.build(name: file.original_filename, entity:, user:, orignal: true)
      # E19 — saving a document closes its file, and an email to two records saves each file twice: open it again
      file.tempfile.open if file.tempfile.closed?
      document.file = file.tempfile
      next if document.save

      "#{file.original_filename}: #{document.errors.full_messages.join(', ')}"
    end
  end

  after_create_commit :perform_summarization
  def perform_summarization
    return unless owner.is_a?(Entity)

    FolderLlmReportJob.perform_later(folder_id, document_folder_id, report_template_name: "Investor Presentation Template")
  end

  # The owner's folder, one sub-folder per sender. A waiting email has no owner yet: a folder of its own
  def folder_path
    return "/Incoming Emails/Needs Filing/#{id}" if owner.nil?

    "#{owner.folder_path}/Incoming Emails/#{from}"
  end
end
