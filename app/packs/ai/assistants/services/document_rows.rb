# frozen_string_literal: true

# A page of documents as a person would name them: what each is on, who filed it and when, and whether it is signed. Each document is put to
# DocumentPolicy#show? here, the last step before it is returned.
class DocumentRows
  SIGNED = %w[completed signed].freeze
  WAITING = %w[requested sent inprogress].freeze

  # @param documents [Array<Document>] with their folders loaded
  def initialize(user, documents)
    @user = user
    @documents = documents
    @names = RecordNames.new(documents)
    # The same record is asked about once, however many documents are on it
    @owners_seen = {}
  end

  # @return [Array<Hash>]
  def rows = @documents.select { |document| may_open?(document) }.map { |document| row(document) }

  private

  def may_open?(document)
    # The policy reads the owner: it is loaded already
    document.association(:owner).target = @names.owner_of(document)
    policy = Pundit.policy(@user, document)
    policy.owner_visibility = @owners_seen
    policy.show?
  end

  def row(document)
    { document: document.name, **@names.for(document), folder: document.folder&.full_path, filed_on: document.created_at.to_date, filed_by: people[document.user_id],
      tag: document.owner_tag.presence || document.tag_list.presence, signing: signing(document), template: (true if document.template),
      **duty(document), view_link: "/documents/#{document.id}", note: nil }
  end

  # Proof filed on a compliance duty: when it was due and when it was done are on the duty, not in the day the file was uploaded
  def duty(document)
    duty = @names.owner_of(document) if document.owner_type == "ComplianceDuty"
    { duty_due_on: duty&.due_on, duty_done_on: duty&.done_on }
  end

  def signing(document)
    status = document.esign_status.to_s.downcase
    return "signed" if document.owner_tag == "Signed" || SIGNED.include?(status)
    return "waiting for a signature" if WAITING.include?(status) || (status.empty? && document.sent_for_esign)

    status.empty? ? "no signature recorded" : "signature #{status}"
  end

  def people = @people ||= User.where(id: @documents.map(&:user_id).uniq).pluck(:id, :first_name, :last_name).to_h { |id, *names| [id, names.join(" ").squish] }
end
