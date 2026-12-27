# frozen_string_literal: true

# Which documents are filed, on what, by whom and whether they are signed (find_documents, about_record). Names and links only: what a document
# says is never read here, and nothing of its text, its signers or its file is returned.
#
# Who sees what:
#   - every document starts in the user's own Document scope (the firm) and each one returned passes DocumentPolicy#show?
#   - a company admin may open them all, so the database can count them
#   - other staff may open some. On a named record the newest STAFF_CHECKED are checked one by one by the policy's own rule; without a record only
#     the documents they filed themselves are listed, as on the Documents page. The answer says so, and never how many were left out
#   - files kept on an assistant (owner SupportAgent) are instructions written for an AI: they are never listed or counted
class DocumentFinder
  DEFAULT_ROWS = 25
  MAX_ROWS = 50
  # The policy asks about each record a document is on, one by one
  STAFF_CHECKED = 50
  ASSISTANT_FILES = "SupportAgent"
  SIGNING = %w[signed not_signed waiting never_sent].freeze
  # `Document.signed` is a tag put on by hand; an e-signature that ended well is the other way a paper is signed
  # COALESCE throughout: in SQL a tag that is empty makes "not signed" neither true nor false, and the row goes missing
  SIGNED = "(COALESCE(documents.owner_tag, '') = 'Signed' OR LOWER(COALESCE(documents.esign_status, '')) IN ('completed', 'signed'))"
  WAITING = "(LOWER(COALESCE(documents.esign_status, '')) IN ('requested', 'sent', 'inprogress') OR (documents.sent_for_esign = :yes AND COALESCE(documents.esign_status, '') = ''))"
  NEVER_SENT = "(COALESCE(documents.esign_status, '') = '' AND (documents.sent_for_esign IS NULL OR documents.sent_for_esign = :no))"
  # What a row and DocumentPolicy#show? read. The file, the custom fields and the text stay in the database
  COLUMNS = %i[id name entity_id folder_id owner_type owner_id user_id owner_tag tag_list esign_status sent_for_esign approved template send_email
               public_visibility created_at from_template_id as_of].freeze
  OWN_ONLY = "Only documents this user filed themselves, and may still open, are listed or counted. Name a record to see the others they may open."

  attr_reader :family

  # @param family [RecordFamily, nil] the record asked about, with what is under it
  # @param filters [Hash] name:, tag:, folder:, filed_by:, filed_from:, filed_to:, signing:
  def initialize(user:, family: nil, **filters)
    @user = user
    @family = family
    @filters = filters.compact_blank
  end

  # @return [String, nil] why the filters cannot be used
  def problem
    return @problem if defined?(@problem)

    @problem = bad_filter
  end

  # @return [CutList, Array<Hash>] the newest first, with the true total when cut
  def list(limit: nil)
    cap = limit.to_i.positive? ? limit.to_i.clamp(1, MAX_ROWS) : DEFAULT_ROWS
    page = documents.select(*COLUMNS).includes(:folder).order(created_at: :desc, id: :desc).limit(cap).to_a
    rows = DocumentRows.new(@user, page).rows
    rows.first[:note] = [limited_to, same_names(rows)].compact.join(" ").presence if rows.any?
    total > page.size ? CutList.new(rows, total_count: (total if rows.size == page.size)) : rows
  end

  def total = @total ||= documents.count

  # @return [ActiveRecord::Relation] the documents this user may open that match, unordered
  def documents = @documents ||= admin? ? matching : openable

  def admin? = @user.enable_documents && @user.has_cached_role?(:company_admin)

  # @return [DocumentFinder] the same filters without the record
  def of_the_firm = self.class.new(user: @user, **@filters)

  # @return [String, nil] what the answer leaves out, in words
  def limited_to
    [@family&.part_note, staff_words].compact.join(" ").presence
  end

  private

  def staff_words
    return if admin?

    # Asked for here, as only then is it known whether there were more
    documents
    newest = " Only the #{STAFF_CHECKED} newest were looked at, so there may be more." if @more_to_check
    "#{@family ? 'Only documents this user may open are listed or counted.' : OWN_ONLY}#{newest}"
  end

  def bad_filter
    signing = @filters[:signing]
    return "`#{signing}` is not one of: #{SIGNING.join(', ')}." if signing && SIGNING.exclude?(signing)
    return "`name` is too short to search by." if @filters[:name].to_s.squish.length == 1

    %i[filed_from filed_to].each { |key| return "`#{key}` must be a date as YYYY-MM-DD." if @filters[key] && !day(key) }
    @person, message = PersonNamed.find(@user, @filters[:filed_by], filed, :user_id) if @filters[:filed_by]
    message
  end

  def day(key)
    Date.iso8601(@filters[key].to_s) if @filters[key]
  rescue Date::Error
    nil
  end

  # The firm's documents on this record, before the other filters
  def filed
    scope = Pundit.policy_scope(@user, Document).unscope(:order).where("documents.owner_type IS NULL OR documents.owner_type <> ?", ASSISTANT_FILES)
    @family ? @family.filed(scope) : scope
  end

  def matching
    raise ArgumentError, problem if problem

    scope = filed
    scope = scope.where("documents.name LIKE ?", pattern(@filters[:name])) if @filters[:name]
    scope = tagged(scope, pattern(@filters[:tag])) if @filters[:tag]
    scope = scope.where(folder_id: Folder.where(entity_id: firm_ids).where("folders.full_path LIKE ?", pattern(@filters[:folder])).select(:id)) if @filters[:folder]
    scope = scope.where(user_id: @person) if @person
    scope = scope.where(created_at: day(:filed_from).beginning_of_day..) if @filters[:filed_from]
    scope = scope.where(created_at: ..day(:filed_to).end_of_day) if @filters[:filed_to]
    @filters[:signing] ? by_signing(scope) : scope
  end

  # The firms of BaseScope, which the documents come from: a group company's documents are its companies'
  def firm_ids = @user.entity_type == "Group Company" ? @user.entity.child_ids : @user.entity_id

  def tagged(scope, like) = scope.where("documents.owner_tag LIKE :like OR documents.tag_list LIKE :like", like:)

  def by_signing(scope)
    case @filters[:signing]
    when "signed" then scope.where(SIGNED)
    when "not_signed" then scope.where("NOT #{SIGNED}")
    when "waiting" then scope.where("NOT #{SIGNED}").where(WAITING, yes: true)
    else scope.where("NOT #{SIGNED}").where(NEVER_SENT, no: false)
    end
  end

  # The words in their order, whatever is between them: "side letter" finds "Side-Letter"
  def pattern(text) = "%#{text.to_s.squish.split(/[\s-]+/).map { |word| ActiveRecord::Base.sanitize_sql_like(word) }.join('%')}%"

  # Staff who are not company admins: DocumentPolicy#show? restated for a list by the policy itself. It checks each record a document is on once,
  # so no more than the newest STAFF_CHECKED documents are put to it
  def openable
    # The policy asks about each document's owner, and an owner that is one of the allocation engine's SQLite copies cannot be read
    readable = matching.where("documents.owner_type IS NULL OR documents.owner_type NOT LIKE '%Sqlite'")
    candidates = @family ? readable : readable.where(user_id: @user.id)
    newest = candidates.order(created_at: :desc, id: :desc).limit(STAFF_CHECKED + 1).pluck(:id)
    @more_to_check = newest.size > STAFF_CHECKED
    DocumentPolicy.openable_by_firm_staff(@user, Document.where(id: newest.first(STAFF_CHECKED)))
  end

  # "Side Letter" is Bharat's and Vridhi's: one given as the other is the mistake to prevent
  def same_names(rows)
    twice = rows.pluck(:document).tally.select { |_name, times| times > 1 }.keys
    "Several documents have the same name (#{twice.first(5).join(', ')}): say which record each is on." if twice.any?
  end
end
