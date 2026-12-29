# ⑥ The figures of a filed Form D, read from its XML (Form D XML Technical Specification v13). The XML is outside input:
# strict parsing, no network and no entity expansion.
# Worked examples H10, X10 — openspec/changes/us-spv-filings/business-rules.md
class FormDDocument
  class Unreadable < StandardError
  end

  Data = Struct.new(:ciks, :issuer_name, :exemptions, :first_sale_on, :offering_amount, :amount_sold,
                    :investors, :non_accredited, keyword_init: true)

  # @return [Data] offering_amount and amount_sold are whole dollars, nil when "Indefinite" or absent
  def self.parse(xml)
    doc = Nokogiri::XML(xml) { |config| config.strict.nonet }
    doc.remove_namespaces!
    root = doc.at_xpath("/edgarSubmission")
    raise Unreadable, "not a Form D" if root.nil? || root.at_xpath("primaryIssuer").nil? || root.at_xpath("offeringData").nil?

    text = ->(path) { root.at_xpath(path)&.text&.strip.presence }
    Data.new(ciks: root.xpath("primaryIssuer/cik | issuerList/issuer/cik").map { |node| node.text.to_i },
             issuer_name: text.call("primaryIssuer/entityName"),
             exemptions: root.xpath("offeringData/federalExemptionsExclusions/item").map { |node| node.text.strip },
             first_sale_on: date(text.call("offeringData/typeOfFiling/dateOfFirstSale/value")),
             offering_amount: whole(text.call("offeringData/offeringSalesAmounts/totalOfferingAmount")),
             amount_sold: whole(text.call("offeringData/offeringSalesAmounts/totalAmountSold")),
             investors: whole(text.call("offeringData/investors/totalNumberAlreadyInvested")),
             non_accredited: whole(text.call("offeringData/investors/numberNonAccreditedInvestors")))
  rescue Nokogiri::XML::SyntaxError, Date::Error => e
    raise Unreadable, e.class.name
  end

  def self.date(value)
    value && Date.iso8601(value)
  end

  # "Indefinite" is allowed for the offering amount
  def self.whole(value)
    value.to_i if value.to_s.match?(/\A\d+\z/)
  end
  private_class_method :date, :whole
end
