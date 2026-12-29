# frozen_string_literal: true

# Which outside advisor is on which investor of the firm, who put them there, and the commitments and KYCs behind it. Read by AdvisorOnboarding.
#
# How a link is found: the same way as AdvisorKycStatusReport, so the two agree. An AccessRight on one of the firm's funds names the advisor
# (user_id) and the client they act for (entity_id, the investor's own company), and the InvestorAdvisor grant for that pair must still exist. The
# grant alone is never enough: it belongs to the investor's company, which may be an investor of other fund managers too, with advisors of theirs.
#
# Onboarded or linked: the grant says who made it (created_by). The advisor's own login: they onboarded the investor. Anybody else: staff added
# them afterwards. A grant is made once and used again for the next fund or the next firm, so it only speaks for access given on the same day or so
# (SAME_OCCASION); for later access nobody recorded who gave it, and the investor counts as linked.
#
# Everything is read once, narrow columns, whatever the number of advisors: nothing here runs per row.
class AdvisorLinks
  SAME_OCCASION = 1.day

  # user_id, investor_id, fund_ids (the funds the advisor has for this investor), date (first linked), onboarded (true / false)
  Link = Struct.new(:user_id, :investor_id, :fund_ids, :date, :onboarded, keyword_init: true)
  Folio = Struct.new(:id, :fund_id, :investor_id, :kyc_id, :cents, :gp, keyword_init: true)
  Investor = Struct.new(:id, :name, :category, :firm_id, :company_id, keyword_init: true)
  Advisor = Struct.new(:id, :name, :firm, keyword_init: true)
  FundRow = Struct.new(:id, :name, :currency, :firm_id, keyword_init: true)

  # @param user [User] fund staff; everything comes through their own Pundit scopes
  # @param fund_id [Integer, nil] one fund; nil for every fund they may see
  def initialize(user:, fund_id: nil)
    @user = user
    @fund_id = fund_id
  end

  # fund id => its row. The firm's own funds only; a snapshot is a copy for reports
  def funds
    @funds ||= begin
      scope = Pundit.policy_scope(@user, ::Fund).unscope(:order).where(entity_id: firm_ids, snapshot: false)
      scope = scope.where(id: @fund_id) if @fund_id
      scope.distinct.pluck(:id, :name, :currency, :entity_id).to_h { |id, name, currency, firm| [id, FundRow.new(id:, name:, currency:, firm_id: firm)] }
    end
  end

  # One for each advisor and investor
  # @return [Array<Link>]
  def links
    @links ||= rights.group_by { |right| [right[:user_id], right[:investor_id]] }.map do |(user_id, investor_id), same|
      Link.new(user_id:, investor_id:, fund_ids: same.pluck(:fund_id).uniq, date: same.pluck(:given_at).min.to_date, onboarded: same.any? { |right| right[:onboarded] })
    end
  end

  # Every folio of these funds the user may see. gp: it is in one of the fund's GP unit classes (CapitalCommitment.gp's rule), so it is the
  # manager's own money, whatever category its investor has
  def folios
    @folios ||= visible(::CapitalCommitment).where(fund_id: funds.keys).pluck(:id, :fund_id, :investor_id, :investor_kyc_id, :committed_amount_cents, :unit_type)
                                            .map { |id, fund, investor, kyc, cents, unit| Folio.new(id:, fund_id: fund, investor_id: investor, kyc_id: kyc, cents: cents.to_d, gp: gp_classes.include?([fund, unit])) }
  end

  # investor id => the investor: those with a folio the user may see, and those of an advisor with none yet
  def investors
    @investors ||= begin
      columns = %i[id investor_name category entity_id investor_entity_id]
      committed = ::Investor.where(id: folios.map(&:investor_id).uniq)
      clients = visible(::Investor).where(entity_id: funds.values.map(&:firm_id).uniq, investor_entity_id: raw_rights.pluck(:client_id).uniq)
      (committed.pluck(*columns) | clients.pluck(*columns)).to_h do |id, name, category, firm, company|
        [id, Investor.new(id:, name: name.to_s, category:, firm_id: firm, company_id: company)]
      end
    end
  end

  # user id => the advisor and the advisory firm they belong to
  def advisors(ids = links.map(&:user_id))
    ::User.where(id: ids.uniq).left_joins(:advisor_entity).pluck("users.id", "users.first_name", "users.last_name", "entities.name")
          .to_h { |id, first, last, firm| [id, Advisor.new(id:, name: "#{first} #{last}".strip, firm:)] }
  end

  # kyc id => [stage, expiry date]. The stages are AdvisorKycStatusReport's own reading of a KYC. Without KYC access: none
  def kycs
    @kycs ||= if McpAreas.open?(@user, "kycs")
                visible(::InvestorKyc).where(id: folios.filter_map(&:kyc_id).uniq).pluck(:id, :verified, :completed_by_investor, :submission_status, :expiry_date)
                                      .to_h { |id, verified, completed, status, expiry| [id, [stage(verified, completed, status), expiry]] }
              else
                {}
              end
  end

  # Investors whose advisor's access the firm has not approved: [investor id, user id]
  def approved_pairs
    @approved_pairs ||= InvestorAccess.approved.where(investor_id: links.map(&:investor_id).uniq, user_id: links.map(&:user_id).uniq).pluck(:investor_id, :user_id).to_set
  end

  # Who gave each advisor their access: [investor id, user id] => name. Their own name when they onboarded the investor themselves
  def given_by
    @given_by ||= InvestorAccess.where(investor_id: links.map(&:investor_id).uniq, user_id: links.map(&:user_id).uniq).where.not(granted_by: nil).joins(:granter)
                                .pluck(:investor_id, :user_id, "users.first_name", "users.last_name").to_h { |investor, user, first, last| [[investor, user], "#{first} #{last}".strip] }
  end

  # Who may onboard into these funds: the grants the fund's Onboarding Partners screen lists
  # @return [Array<Hash>] { user_id:, fund_id:, on:, by: }
  def onboard_rights
    ::AccessRight.where(owner_type: "Fund", owner_id: funds.keys).where.not(user_id: nil).where_permissions(:onboard).order(:id)
                 .left_joins(:granted_by).pluck(:user_id, :owner_id, "access_rights.entity_id", "access_rights.created_at", "users.first_name", "users.last_name")
                 .select { |_user, fund, firm, *| funds[fund].firm_id == firm }
                 .map { |user, fund, _firm, on, first, last| { user_id: user, fund_id: fund, on: on.to_date, by: "#{first} #{last}".strip.presence } }
  end

  private

  # [fund id, unit class name]
  def gp_classes = @gp_classes ||= ::FundUnitSetting.where(fund_id: funds.keys, gp_units: true).pluck(:fund_id, :name).to_set

  # The user's own company; for a group company its children too, as in the fund lists
  def firm_ids = [@user.entity_id, *(@user.entity.child_ids if @user.entity.is_group_company?)]

  # The access rights on the funds that name a person and another company than the fund's own
  def raw_rights
    @raw_rights ||= ::AccessRight.where(owner_type: "Fund", owner_id: funds.keys).where.not(user_id: nil).pluck(:owner_id, :user_id, :entity_id, :created_at)
                                 .reject { |fund_id, _user, client, _at| funds[fund_id].firm_id == client }
                                 .map { |fund_id, user_id, client_id, given_at| { fund_id:, user_id:, client_id:, given_at: } }
  end

  # A right for each investor record the client has in the fund's own firm, with whether the advisor made it. A right whose grant has gone is no link
  def rights
    @rights ||= begin
      grants = InvestorAdvisor.where(user_id: raw_rights.pluck(:user_id).uniq, entity_id: raw_rights.pluck(:client_id).uniq)
                              .pluck(:user_id, :entity_id, :created_by_id, :created_at).to_h { |user, client, by, at| [[user, client], [by, at]] }
      by_client = investors.values.group_by { |investor| [investor.firm_id, investor.company_id] }
      raw_rights.uniq { |right| right.values_at(:fund_id, :user_id, :client_id) }.flat_map do |right|
        made_by, made_at = grants[right.values_at(:user_id, :client_id)]
        next [] unless made_at

        onboarded = made_by == right[:user_id] && (right[:given_at] - made_at).abs <= SAME_OCCASION
        by_client.fetch([funds[right[:fund_id]].firm_id, right[:client_id]], []).map { |investor| right.merge(investor_id: investor.id, onboarded:) }
      end
    end
  end

  # The two flags first: older verified KYCs still read "not_sent"
  def stage(verified, completed, status)
    return "verified" if verified

    completed ? "completed" : status.to_s
  end

  # The scope as a sub-select: some of them join and give a record several times
  def visible(klass) = klass.where(id: Pundit.policy_scope!(@user, klass).unscope(:order).reselect(klass.arel_table[:id]))
end
