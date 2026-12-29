# frozen_string_literal: true

# What has been shared with an investor, or everything shared from one fund: funds, folders and papers, and who there can open each today
# (investor_people, view can_see).
#
# Two keys are needed to see anything: the thing is shared with the investor, and somebody there has approved access. A lookup that gives one
# of them answers "why can't Nilgiri see Fund I" wrongly half the time, so every row here has both: shared_with and can_open.
#
# Papers: only their names, and only for one investor at a time. What an investor may be shown is the documents screen's own rule
# (DocumentScope.for_investor): never another investor's own papers, nor a generated one still waiting for approval.
class InvestorSharedThings
  MAX_FUNDS = 20
  MAX_FOLDERS = 40
  MAX_PAPERS = 100
  ADVISOR_NOTE = "An advisor opens a paper only when they can open the fund or record it belongs to: folder and paper rows name the investor's own people only."

  # A thing shared: which investors with
  Share = Struct.new(:type, :id, :investor_ids, keyword_init: true)

  # @param contacts [InvestorContacts]
  # @param fund [Fund, nil] with no investor named: everything shared from this fund
  def initialize(user:, contacts:, fund: nil)
    @user = user
    @contacts = contacts
    @fund = fund
  end

  def call
    raise InvestorPeople::Refused, "For what can be seen, name an investor, a person or a fund." unless @fund || @contacts.named?
    raise InvestorPeople::Refused, "Funds are not open to this user, so what is shared from them cannot be shown." unless McpAreas.open?(@user, "funds")

    papers = paper_rows
    rows = fund_rows + folder_rows + papers
    { investors: investors.size, investor: (investors.values.first.name if investors.one?), nothing_shared: ("Nothing here has been shared." if rows.empty?),
      in_the_fund_but_fund_not_shared: InvestorPeople.names(not_shared), papers_not_listed: papers_left_out, not_covered: "Deals, approvals, offers and public papers are not looked at here.", note: ADVISOR_NOTE,
      limited: (true if cut?), rows: }.compact
  end

  private

  def investors = @contacts.investors
  def people_of(investor_id) = @contacts.by_investor.fetch(investor_id, [])
  def cut? = shares("Fund").size > MAX_FUNDS || top_folders.size > MAX_FOLDERS || papers_left_out.present?

  # ---- What is shared ----------------------------------------------------------------------------------------------------------------------

  # Rights given to these investors by name or by category. (A right that names a person is an advisor's or an employee's: the fund's own rule
  # reads those)
  def rights
    @rights ||= begin
      given = AccessRight.where(entity_id: @user.entity_id, owner_type: %w[Fund Folder], user_id: nil)
      given = given.where(access_to_investor_id: investors.keys).or(given.where(access_to_category: investors.values.map(&:category).uniq))
      # One fund asked about: its own right, and those on its folders
      given = given.where(owner_type: "Fund", owner_id: @fund.id).or(given.where(owner_type: "Folder", owner_id: Folder.where(owner_type: "Fund", owner_id: @fund.id).select(:id))) if @fund
      given.distinct.pluck(:owner_type, :owner_id, :access_to_investor_id, :access_to_category)
    end
  end

  def shares(type)
    (@shares ||= {})[type] ||= rights.select { |owner_type, *| owner_type == type }.group_by(&:second).map do |id, same|
      Share.new(type:, id:, investor_ids: same.flat_map { |_type, _id, investor_id, category| investor_id ? [investor_id] : investors.values.select { |one| one.category == category }.map(&:id) }.uniq & investors.keys)
    end
  end

  # ---- Funds -------------------------------------------------------------------------------------------------------------------------------

  def funds = @funds ||= Pundit.policy_scope!(@user, Fund).unscope(:order).where(id: shares("Fund").map(&:id)).order(:name).to_a.uniq

  def fund_rows
    funds.first(MAX_FUNDS).map do |fund|
      ids = shares("Fund").find { |share| share.id == fund.id }.investor_ids
      # The notices' own rule of who can open the fund, advisors included, once for each fund. A fund's topic is any
      allowed = Investor.subscriber_user_map(records.values_at(*ids).compact, fund, tag: "")
      row(shared: fund.name, kind: "fund", ids:, view_link: "/funds/#{fund.id}") { |person| person.active && Array(allowed[person.investor.id]).any? { |user| user.id == person.user_id } }
    end
  end

  def records = @records ||= Investor.where(id: investors.keys).index_by(&:id)

  # A commitment in a fund that was never shared with the investor: the usual reason that it sees nothing
  def not_shared
    shared = shares("Fund").to_h { |share| [share.id, share.investor_ids] }
    missing = investors.values.flat_map { |investor| investor.fund_ids.reject { |id| shared.fetch(id, []).include?(investor.id) }.map { |id| [investor, id] } }
    names = Fund.where(id: missing.map(&:last).uniq).pluck(:id, :name).to_h
    missing.map { |investor, id| "#{investor.name}: #{names[id]}" }
  end

  # ---- Folders -----------------------------------------------------------------------------------------------------------------------------

  def folders = @folders ||= Folder.where(id: shares("Folder").map(&:id)).order(:full_path).to_a.select { |folder| Pundit.policy(@user, folder).show? }

  # A right on a folder is copied to every folder inside it: only the topmost is a row
  def top_folders = @top_folders ||= folders.reject { |folder| folder.ancestor_ids.intersect?(folders.map(&:id)) }

  def folder_rows
    top_folders.first(MAX_FOLDERS).map do |folder|
      inside = [folder.id] + subfolders.select { |_id, above| above.include?(folder.id) }.map(&:first)
      ids = shares("Folder").find { |share| share.id == folder.id }.investor_ids
      row(shared: folder.name, kind: "folder", ids:, place: folder.full_path, papers: (paper_counts.values_at(*inside).compact.sum if papers_open?), view_link: "/folders/#{folder.id}") { |person| own_and_active?(person) }
    end
  end

  # [folder id, the ids above it] of everything inside the folders shown, in one read
  def subfolders
    @subfolders ||= top_folders.first(MAX_FOLDERS).map { |folder| Folder.descendants_of(folder) }.reduce(:or).to_a.map { |folder| [folder.id, folder.ancestor_ids] }
  end

  # Papers in these folders that investors can be shown. One investor's own papers are left out: the others never see them
  def paper_counts
    @paper_counts ||= Document.where(folder_id: top_folders.first(MAX_FOLDERS).map(&:id) + subfolders.map(&:first)).not_import_archive.not_pending_approval
                              .where("documents.owner_type IS NULL OR documents.owner_type NOT IN (?)", DocumentPolicy::LP_OWNED_DOCUMENT_TABLES.keys + DocumentPolicy::KYC_EVIDENCE_OWNERS).group(:folder_id).count
  end

  def papers_open? = McpAreas.open?(@user, "documents")

  # ---- One investor's papers ---------------------------------------------------------------------------------------------------------------

  def paper_rows
    return [] unless papers_open? && investors.one?

    papers.first(MAX_PAPERS).map do |paper|
      row(shared: paper.name, kind: "paper", ids: investors.keys, place: paper.folder&.full_path, view_link: "/documents/#{paper.id}") { |person| own_and_active?(person) }
    end
  end

  # Those shared one by one: what is in a folder above is counted there. Each passes the document's own policy for whoever asks
  def papers
    @papers ||= begin
      shared = shared_papers.where.not(folder_id: top_folders.first(MAX_FOLDERS).map(&:id) + subfolders.map(&:first)).order(created_at: :desc, id: :desc).limit(MAX_PAPERS + 1)
      Document.where(id: DocumentPolicy.ids_user_can_open(@user, Document.where(id: shared.map(&:id)))).includes(:folder).order(created_at: :desc, id: :desc).to_a
    end
  end

  def papers_left_out = (("Only the latest #{MAX_PAPERS} papers are listed." if papers.size > MAX_PAPERS) if papers_open? && investors.one?)

  # DocumentScope.for_investor without a user: Nilgiri's contact is not approved, and what is shared with it is still to be said
  def shared_papers
    investor = investors.values.first
    shared = Document.joins(:access_rights).joins(entity: :investors).where(entity_id: @user.entity_id, investors: { id: investor.id }, access_rights: { user_id: nil })
    shared = shared.where(access_rights: { access_to_investor_id: investor.id }).or(shared.where(access_rights: { access_to_category: investor.category }))
    shared = shared.where(owner_type: "Fund", owner_id: @fund.id) if @fund
    shared.not_import_archive.not_pending_approval.where(DocumentPolicy::LP_OWNED_DOCUMENT_CONDITION).distinct
  end

  # ---- A row -------------------------------------------------------------------------------------------------------------------------------

  def own_and_active?(person) = !person.advisor && person.can_sign_in?

  # @yield [InvestorContacts::Person] whether this person can open it today
  def row(shared:, kind:, ids:, view_link:, place: nil, papers: nil, &)
    people = ids.flat_map { |id| people_of(id) }
    # Advisors are judged on the fund only
    people = people.reject(&:advisor) unless kind == "fund"
    can, cannot = people.partition(&)
    alone = ids.reject { |id| people.any? { |person| person.investor.id == id } }.map { |id| "#{investors[id].name}: #{kind == 'fund' ? 'no contact on record' : 'no contact of its own'}" }
    { shared:, kind:, place:, papers:, shared_with_investors: ids.size, shared_with: InvestorPeople.names(ids.map { |id| investors[id].name }.sort),
      can_open: InvestorPeople.names(can.map { |person| named(person) }) || "nobody", cannot_open_yet: InvestorPeople.names(cannot.map { |person| "#{named(person)}: #{why(person)}" } + alone), view_link: }
  end

  def named(person) = person.advisor ? "#{person.name} (advisor of #{person.investor.name})" : person.name

  def why(person)
    return "access is #{person.access}" unless person.approved

    person.active ? "this fund is not open to them" : "account is switched off"
  end
end
