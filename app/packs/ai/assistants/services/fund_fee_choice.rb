# frozen_string_literal: true

# Which of a fund's entry names are its management fee, and the tax on it (fund_fees). Every view counts the same ones.
#
# Why (Dec 27, 2026): firms keep the fee under several names at once: "Management Fees" (the fee), "Management fee for quarter" (a working figure it is
# made from), "Quarterly Management Fees" (a copy), "Apportioned Expenses Management Fees" (the same money in another step). Added together they
# gave a real fund 60 times its fee. So:
#   1. the plain name wins: "Management Fee", with at most a tax, "on NAV" or a class beside it
#   2. several plain names (one for each class) are added only when no folio was charged under two of them in one quarter
#   3. anything else is not known: the names are shown, and nothing is added
class FundFeeChoice
  include FundFeeNames

  # fees, taxes: what is counted. unknown: names of which one may be the fee. unsure_taxes: the same for the tax
  Chosen = Struct.new(:fees, :taxes, :unknown, :unsure_taxes)

  # What may stand beside the words "management fee" in a plain name
  PLAIN = %w[incl including inclusive excl excluding exclusive before with without and plus on of the for at charge charged management mgmt advisory gst cgst sgst igst vat tax nav].to_set.freeze
  BESIDE = /\b(?:class|series)\s+[\w.-]+|\bnet of [csi]?(?:gst|vat|tax)\b|\d+(?:\.\d+)?\s*%|\bq[1-4]\b|\bfy\s*[\d-]+/i
  PARTS_OF_GST = /\b[csi]gst\b/i
  # A step of a calculation, often made again at every run date: never the charge by itself
  STEP = /\b(?:(?:un)?apportioned|reinvest\w*|applicable|adjust\w*|working)\b/i
  # Copies of a figure over a period, and totals of it
  COPY = /\A(?:quarterly|ytd|since inception|total)\b/i
  STATEMENT = /\AFS\b/
  MAX_NAMES = 8

  # @param data [FundFeeData]
  def initialize(data)
    @data = data
  end

  def of(fund) = (@of ||= {})[fund] ||= choose(fund)

  def counted?(fund, name) = (of(fund).fees + of(fund).taxes).any? { |known| known.casecmp?(name) }

  # Names like the fee's that are not in the figures
  def others(fund)
    chosen = of(fund)
    return [] if chosen.fees.empty?

    names(fund).select { |name| name.match?(MANAGEMENT) && !name.match?(STATEMENT) && (fee?(name) || tax?(name) || name.match?(COPY)) && !counted?(fund, name) }
  end

  # Nothing but the fee's own words, its tax, "on NAV" or a class
  def plain?(fund, name)
    beside = classes(fund).reduce(name.gsub(MANAGEMENT, " ")) { |rest, own| rest.gsub(/(?<![[:alnum:]])#{Regexp.escape(own)}(?![[:alnum:]])/i, " ") }
    only_plain?(beside.gsub(BESIDE, " "))
  end

  private

  def names(fund) = @data.names.fetch(fund, [])
  def classes(fund) = @data.unit_classes.keys.filter_map { |id, name| name.presence if id == fund }.sort_by { |name| -name.size }
  def only_plain?(words) = words.downcase.scan(/[[:alnum:]]+/).all? { |word| PLAIN.include?(word) }

  def choose(fund)
    fees, unknown = pick(fund, names(fund).select { |name| fee?(name) })
    taxes, unsure = pick(fund, names(fund).select { |name| tax?(name) })
    # A fee stored with its tax in it is not taxed again, and a tax without its fee is not a charge
    taxes = [] if fees.empty? || fees.any? { |name| fee_with_tax?(name) }
    Chosen.new(fees, taxes, unknown, unsure)
  end

  # @return [Array(Array<String>, Array<String>)] the names to count, or those it can't be decided between
  def pick(fund, candidates)
    return [candidates, []] if candidates.empty? || (candidates.one? && !candidates.first.match?(STEP))

    plain, rest = candidates.partition { |name| plain?(fund, name) }.map { |list| list.select { |name| charged_under?(fund, name) } }
    return rest.one? && !rest.first.match?(STEP) ? [rest, []] : [[], rest] if plain.empty?
    return [plain, []] if plain.one? || parts_of_gst?(plain) || !together?(fund, plain)

    # "Management Fee" beside "Management Fee (incl. GST)" for the same folio: the one with nothing beside it
    bare = plain.select { |name| bare?(name) }
    bare.one? ? [bare, []] : [[], plain]
  end

  # Whether any folio has an entry of this name: it may be the fund's own only. One row is looked for
  def charged_under?(fund, name) = @data.of_folios([name], ..@data.today).exists?(fund_id: fund)

  # CGST and SGST are two halves of one tax
  def parts_of_gst?(names) = names.all? { |name| name.match?(PARTS_OF_GST) } && names.map { |name| name[PARTS_OF_GST].downcase }.uniq.size == names.size

  def bare?(name)
    left = name.gsub(MANAGEMENT, " ")
    left = left.sub(TAX, " ").sub(/\bon\b/i, " ") if tax?(name) && !name.match?(PARTS_OF_GST)
    left.scan(/[[:alnum:]]/).empty?
  end

  # Whether some folio was charged under two of the names in one quarter. A zero is no charge: a rule for one class leaves it on the others
  def together?(fund, names)
    entries = @data.of_folios(names, ..@data.today).where(fund_id: fund).where.not(amount_cents: 0)
    both = entries.group(:capital_commitment_id).having("COUNT(DISTINCT account_entries.name) > 1").pluck(:capital_commitment_id)
    return false if both.empty?

    entries.where(capital_commitment_id: both).distinct.pluck(:capital_commitment_id, :name, :reporting_date)
           .group_by { |folio, _, day| [folio, day.beginning_of_quarter] }.any? { |_, rows| rows.map(&:second).uniq.many? }
  end
end
