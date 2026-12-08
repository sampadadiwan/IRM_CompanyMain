# ② The inputs the entity's attached packs need, with ✓ / ✗ and the checks each missing input blocks (US-3).
# Monitoring cannot be turned on while a required input is missing (X15).
class ComplianceInputs
  Input = Struct.new(:key, :label, :type, :optional, :packs, :mapped, :missing_funds, keyword_init: true) do
    def missing?
      !optional && (type == "fund_figure" ? missing_funds.any? : !mapped)
    end
  end

  def self.for(entity)
    new(entity).inputs
  end

  # setup / fund_packs: a caller that already loaded them (ComplianceGettingStarted) passes them in so the
  # same rows are not queried again in one request; fund_packs must be the entity's active attachments with
  # :fund, :compliance_pack and :compliance_pack_version preloaded. Omitted, they are loaded here as before.
  def initialize(entity, setup: nil, fund_packs: nil)
    @entity = entity
    @setup = setup || ComplianceEntitySetup.for(entity)
    @fund_packs = fund_packs
  end

  def inputs
    by_key = {}
    active_fund_packs.each do |fp|
      next if fp.compliance_pack_version.nil?

      used = used_inputs(fp)
      fp.compliance_pack_version.inputs.each do |inp|
        next unless used.include?(inp["key"])

        rec = by_key[inp["key"]] ||= Input.new(key: inp["key"], label: inp["label"].presence || inp["key"].humanize, type: inp["type"],
                                               optional: inp["optional"] == true, packs: [], mapped: mapped?(inp), missing_funds: [])
        rec.packs |= [fp.pack_name]
        rec.missing_funds |= [fp.fund.name] if inp["type"] == "fund_figure" && @setup.fund_figure(inp["key"], fp.fund).nil?
      end
    end
    by_key.values
  end

  # Labels of required inputs still missing: "Estimated expenses"
  def self.missing_labels(entity)
    self.for(entity).select(&:missing?).map { |i| i.label.upcase_first }
  end

  # How many applicable checks of the entity's attachments read any of these input keys — the
  # "without them 4 checks show Could not check" count in Getting started (H81, E191)
  def self.blocked_checks_count(entity, keys)
    new(entity).blocked_checks_count(keys)
  end

  def blocked_checks_count(keys)
    keys = Array(keys).map(&:to_s)
    return 0 if keys.empty?

    # Passed-in attachments are reused; else the original query, which needs only the version preloaded
    fund_packs = @fund_packs || FundCompliancePack.active.where(entity_id: @entity.id).includes(:compliance_pack_version)
    fund_packs.sum do |fp|
      v = fp.compliance_pack_version
      next 0 unless v

      applicable_checks(fp).count { |c| used_by_check(c, v).intersect?(keys) }
    end
  end

  private

  # The entity's active attachments in id order — the order find_each walked them in, so labels, pack lists
  # and missing-fund lists come out the same whether the rows were passed in or loaded here
  def active_fund_packs
    return @fund_packs.sort_by(&:id) if @fund_packs

    FundCompliancePack.active.where(entity_id: @entity.id).includes(:fund, :compliance_pack, :compliance_pack_version).find_each
  end

  # Inputs referenced by the checks that apply to this attachment's classification
  def used_inputs(fund_pack)
    v = fund_pack.compliance_pack_version
    applicable_checks(fund_pack).flat_map { |c| used_by_check(c, v) }.uniq
  end

  def applicable_checks(fund_pack)
    fund_pack.compliance_pack_version.checks.select do |c|
      c["applies_to"].nil? || c["applies_to"] == "all" || Array(c["applies_to"]).include?(fund_pack.classification)
    end
  end

  # The input keys one check reads, through its measures (and its document input)
  def used_by_check(check, version)
    measure_keys = expand([check["figure"], check.dig("limit", "expr"), check["document_input"]], version)
    input_refs = version.measures.select { |m| measure_keys.include?(m["key"]) }
                        .flat_map { |m| [m["input"]] + Array(m["filters"]).select { |f| f.first == "investor_group" }.map(&:last) }
    (input_refs + [check["document_input"]]).compact.uniq
  end

  def expand(refs, version)
    keys = []
    stack = refs.flatten.compact.grep(String)
    while (k = stack.pop)
      next if keys.include?(k)

      keys << k
      m = version.measures.detect { |x| x["key"] == k }
      stack.concat(Array(m&.dig("expr")).flatten.grep(String)) if m
    end
    keys
  end

  def mapped?(inp)
    case inp["type"]
    when "investor_group" then @setup.group_categories(inp["key"]).present?
    when "document" then @setup.document_mapping(inp["key"]).present?
    else true
    end
  end
end
