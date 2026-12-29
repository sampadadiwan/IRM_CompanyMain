# What converting an opportunity would create (design ④, D3): rows, excluded EOIs, blockers, warnings and the
# total. Writes nothing (E5). The preview and the run both use it, so they cannot disagree.
# Worked examples H5, E5–E11, X10–X13 — openspec/changes/us-spv-vehicle-and-conversion/design.md#worked-examples
class SpvConversionPlan
  Row = Struct.new(:eoi, :investor, :kyc, :amount_cents, :account_number, :kyc_state, :signatory_emails, :notes, keyword_init: true)
  Excluded = Struct.new(:eoi, :reason, keyword_init: true)

  attr_reader :io, :template, :fund_name, :commitment_date, :rows, :excluded, :blockers, :warnings

  # own_conversion: the pending conversion being run, so it does not block itself
  def self.build(io:, template:, fund_name:, commitment_date:, own_conversion: nil)
    new(io, template, fund_name, commitment_date, own_conversion).tap(&:build)
  end

  def initialize(io, template, fund_name, commitment_date, own_conversion)
    @io = io
    @template = template
    @fund_name = fund_name.to_s.strip.squeeze(" ")
    @commitment_date = commitment_date
    @own_conversion = own_conversion
    @rows = []
    @excluded = []
    @blockers = []
    @warnings = []
  end

  def build
    check_basics
    build_rows
    check_cap
    check_warnings
  end

  def total_cents
    rows.sum(&:amount_cents)
  end

  def investor_count
    rows.map { |row| row.investor.id }.uniq.size
  end

  def creatable?
    blockers.empty?
  end

  private

  # Blockers that don't need the rows
  def check_basics
    blockers << "Choose an SPV template." if template.nil?
    # X10, X14
    blockers << "Lock allocations on this opportunity before creating the SPV." unless io.lock_allocations
    blockers << "Commitment date is required." if commitment_date.blank?

    existing = io.spv_conversions.live.where.not(id: @own_conversion&.id).order(:id).last
    if existing
      blockers << "This opportunity already has an SPV: #{existing.fund_name}."
    elsif fund_name.blank?
      blockers << "SPV name can't be blank."
    else
      taken = SpvFactory.name_taken_message(io.entity_id, fund_name)
      blockers << taken if taken
    end
  end

  # One row per approved EOI with an allocation above zero, ordered by id so preview and run number alike
  def build_rows
    # E28 — a withdrawn interest takes no part, so it is not even listed as left out
    eois = io.expression_of_interests.active.includes(:investor, :investor_signatory, investor_kyc: :investor, user: :roles).order(:id).to_a
    included, left_out = eois.partition { |eoi| eoi.approved && eoi.allocation_amount_cents.to_i.positive? }
    # E6, E7
    left_out.each { |eoi| excluded << Excluded.new(eoi:, reason: eoi.approved ? "No allocation" : "Not approved") }

    # X11
    blockers << "No approved expression of interest has an allocation." if included.empty?

    load_lookups(included)
    included.each { |eoi| add_row(eoi) }
  end

  # The relationship-manager investors and the investors' KYCs, one query each
  def load_lookups(eois)
    rm_names = eois.select { |eoi| rm_eoi?(eoi) && eoi.investor_kyc.nil? }.map(&:investor_name)
    @rm_investors = rm_names.empty? ? [] : Investor.where(entity_id: io.entity_id, investor_name: rm_names).to_a

    ids = eois.filter_map { |eoi| resolve_investor(eoi)&.id unless eoi.investor_kyc }.uniq
    @kycs = ids.empty? ? {} : InvestorKyc.where(entity_id: io.entity_id, investor_id: ids).order(:id).to_a.group_by(&:investor_id)
  end

  def rm_eoi?(eoi)
    # nil when the login that sent it has since been deleted
    eoi.user&.has_cached_role?(:rm)
  end

  # KYC first: approving an RM's EOI repoints the KYC to the client but leaves eoi.investor as the RM (H7).
  # Then, for an RM's EOI, the same name + email lookup EoiApprove uses; else the EOI's own investor.
  def resolve_investor(eoi)
    return eoi.investor_kyc.investor if eoi.investor_kyc
    return eoi.investor unless rm_eoi?(eoi)

    @rm_investors.find do |investor|
      investor.investor_name == eoi.investor_name && investor.primary_email.to_s.casecmp?(eoi.investor_email.to_s)
    end
  end

  def add_row(eoi)
    investor = resolve_investor(eoi)
    # X13 — and an investor of another firm is never used
    if investor.nil? || investor.entity_id != io.entity_id
      blockers << "Approve this expression of interest again so its investor record is created: #{eoi.investor_name.presence || "EOI #{eoi.id}"}."
      return
    end

    # The commitment goes to the KYC's investor, so another investor's KYC picked by mistake would give it to them
    if anothers_kyc?(eoi)
      blockers << "The KYC on #{eoi.investor.investor_name}'s interest belongs to #{investor.investor_name}. Link #{eoi.investor.investor_name}'s own KYC to it."
      return
    end

    notes = []
    kyc = eoi.investor_kyc || latest_kyc(investor, notes)
    rows << Row.new(eoi:, investor:, kyc:, amount_cents: eoi.allocation_amount_cents, notes:,
                    account_number: provisional_account_number(rows.size), kyc_state: kyc_state(kyc),
                    signatory_emails: signatory_emails(eoi, kyc))
  end

  # Not for a relationship manager's interest: its KYC is the client's on purpose (H7). Told by the stakeholder's category
  # too, as the login that sent it may have been deleted since
  def anothers_kyc?(eoi)
    return false if eoi.investor_kyc.nil? || rm_eoi?(eoi) || eoi.investor.category == "RM"

    eoi.investor_kyc.investor_id != eoi.investor_id
  end

  # E11 — none on the EOI: the latest verified, else the latest; more than one is worth a warning
  def latest_kyc(investor, notes)
    kycs = @kycs.fetch(investor.id, [])
    return nil if kycs.empty?

    chosen = kycs.rfind(&:verified) || kycs.last
    notes << "More than one KYC; #{chosen.verified ? 'latest verified' : 'latest'} used" if kycs.size > 1
    chosen
  end

  # H13 — who signs the SPV's documents for this investor: the KYC's signatories, as when commitments are imported, else
  # the signatory named on the interest
  def signatory_emails(eoi, kyc)
    SpvFactory.usable_emails(kyc&.esign_emails) || SpvFactory.usable_emails(eoi.investor_signatory&.email)
  end

  def kyc_state(kyc)
    return "Missing" if kyc.nil?

    kyc.verified ? "Verified" : "Not verified"
  end

  # An empty SPV numbers from 1 (FundFolioIds): what the run will assign, shown before anything exists
  def provisional_account_number(index)
    prefix = template&.folio_id_prefix.presence || FundFolioIds::DEFAULT_FOLIO_ID_PREFIX
    "#{prefix}#{(index + 1).to_s.rjust(FundFolioIds::FOLIO_ID_DIGITS, '0')}"
  end

  # X12, E8 — distinct investors against the cap; the ones past it are named, in row order (D7)
  def check_cap
    cap = template&.max_investors
    return if cap.nil? || investor_count <= cap

    over = rows.map(&:investor).uniq(&:id).drop(cap).map(&:investor_name)
    blockers << "#{investor_count} investors, but this SPV allows #{cap}. Over the limit: #{over.to_sentence}."
  end

  # Warnings inform and never stop creation (E9–E11)
  def check_warnings
    rows.group_by { |row| row.investor.id }.each_value do |same|
      next if same.size < 2

      warnings << "#{same.first.investor.investor_name} has #{same.size} expressions of interest: #{same.size} commitments, one place under the cap."
    end

    warnings << "The allocated total is above the amount being raised." if total_cents > io.fund_raise_amount_cents

    # E22 — said before anything is created; documents can't go out for signature without them
    no_fund_signatory = template && SpvFactory.fund_signatory_emails(template).nil?
    warnings << "No fund signatory email on the template's source fund: add it on the SPV's fund page before sending documents for signature." if no_fund_signatory

    rows.each do |row|
      name = row.investor.investor_name
      row.notes.unshift("No signatory email: add it on the KYC before creating, or on the commitment") if row.signatory_emails.nil?
      row.notes.unshift("No KYC yet") if row.kyc.nil?
      row.notes.unshift("KYC not verified") if row.kyc && !row.kyc.verified
      warnings.concat(row.notes.map { |note| "#{name}: #{note}" })
    end
  end
end
