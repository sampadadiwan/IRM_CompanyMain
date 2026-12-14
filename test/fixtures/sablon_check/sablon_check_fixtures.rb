require_relative "docx_template_builder"

# The named templates of the Template Check features and QA checklist
# (openspec/changes/add-sablon-template-check/business-rules.md › Shared setup). Each is a list of
# paragraphs in DocxTemplateBuilder's notation. `build_fixtures.rb` writes them all for manual QA.
module SablonCheckFixtures
  UBO2 = "investor_kyc.custom_fields.compare_ubo_no_gteq_2".freeze
  UBO3 = "investor_kyc.custom_fields.compare_ubo_no_gteq_3".freeze
  KYC_IF = "investor_kyc.individual?".freeze

  # The staging FATCA template's shape: "=" on the four UBO conditions, the Entity 2 heading on the
  # gteq_2:if line, and "Date: Place:" sharing a line with gteq_2:endIf and gteq_3:if (7 problems)
  FATCA_BROKEN = [
    "FATCA Self-Certification for Entities",
    "Name of the entity: {=capital_commitment.investor_name}",
    "Disclosure on Controlling Persons of the Entity 1",
    "Name of controlling person 1: {=investor_kyc.full_name}",
    "{=#{UBO2}:if}, Disclosure on Controlling Persons of the Entity 2",
    "Name of controlling person 2: {=investor_kyc.custom_fields.ubo_2_name}",
    "Date: Place: {=#{UBO2}:endIf} {=#{UBO3}:if}",
    "Disclosure on Controlling Persons of the Entity 3",
    "Name of controlling person 3: {=investor_kyc.custom_fields.ubo_3_name}",
    "{=#{UBO3}:endIf}",
    "Signature of the authorised signatory"
  ].freeze

  # The same template as a person would fix it: same words, no problems
  FATCA_FIXED = [
    "FATCA Self-Certification for Entities",
    "Name of the entity: {=capital_commitment.investor_name}",
    "Disclosure on Controlling Persons of the Entity 1",
    "Name of controlling person 1: {=investor_kyc.full_name}",
    "{#{UBO2}:if}",
    ", Disclosure on Controlling Persons of the Entity 2",
    "Name of controlling person 2: {=investor_kyc.custom_fields.ubo_2_name}",
    "Date: Place:",
    "{#{UBO2}:endIf}",
    "{#{UBO3}:if}",
    "Disclosure on Controlling Persons of the Entity 3",
    "Name of controlling person 3: {=investor_kyc.custom_fields.ubo_3_name}",
    "{#{UBO3}:endIf}",
    "Signature of the authorised signatory"
  ].freeze

  # Every keyword the merge engine accepts, used correctly (E22): 7 values, 3 conditions, 1 loop
  CLEAN = [
    "Commitment letter for {=capital_commitment.investor_name}",
    "Fund: {=fund.name}",
    "Date: {=date}",
    "Amount: {=capital_commitment.committed_amount}",
    "{investor_kyc.joint_holding:if}",
    "Dear investors,",
    "{investor_kyc.joint_holding:else}",
    "Dear partners,",
    "{investor_kyc.joint_holding:endIf}",
    "Dear {capital_commitment.investor_name:if}Sir or Madam{capital_commitment.investor_name:endIf},",
    "{capital_remittances:if(any?)}",
    "Remittances received:",
    "row: Date | Amount",
    "row: {capital_remittances:each(r)} | ",
    "row: {=r.remittance_date} | {=r.collected_amount}",
    "row: {capital_remittances:endEach} | ",
    "{capital_remittances:endIf}",
    "{comment}",
    "Internal note that is never printed",
    "{endComment}",
    "Signed for {=fund.name}"
  ].freeze

  # A section with no end (rule 6, stops generation)
  NO_END = ["Dear {=capital_commitment.investor_name}", "{#{KYC_IF}:if}", "For individuals only", "Thank you"].freeze

  TEMPLATES = {
    "fatca_broken" => FATCA_BROKEN,
    "fatca_fixed" => FATCA_FIXED,
    "clean" => CLEAN,
    "no_end" => NO_END,
    # Rules, one file each (E9–E24) - also the drift guard's inputs (X4)
    "rule_1" => ["Before", "{=#{KYC_IF}:if}", "INDIVIDUAL ONLY", "{=#{KYC_IF}:endIf}", "After"],
    "rule_2" => ["Before", "{#{KYC_IF}:unless}", "UNLESS TEXT", "{#{KYC_IF}:endUnless}", "After"],
    "rule_3" => ["PAN: {investor_kyc.PAN}"],
    "rule_4" => ["Quantity: {raw:MERGEFIELD Qty_in_words}"],
    "rule_5" => ["Fund: «=fund.name»"],
    "rule_6" => NO_END,
    "rule_7" => ["Before", "{#{KYC_IF}:endIf}", "After"],
    "rule_8" => ["{a:if}", "A", "{b:if}", "B", "{a:endIf}", "{b:endIf}"],
    "rule_9" => ["{fund.name:if}", "FUND TEXT", "{fund.name:endIf} {#{KYC_IF}:if}", "INDIVIDUAL ONLY", "{#{KYC_IF}:endIf}"],
    "rule_10" => ["{fund.name:if}", "FUND TEXT", "Date: {fund.name:endIf}", "After"],
    "elsif" => ["{x:if}", "One", "{x:elsif}", "Two", "{x:elsIf}", "Three", "{x:else}", "Four", "{x:endIf}"],
    "else_if" => ["{x:if}", "One", "{x:elseIf}", "Two", "{x:endIf}"],
    "unless" => ["{x:unless}", "Hidden", "{x:endUnless}"],
    "endif_lowercase" => ["{x:if}", "One", "{x:endif}"],
    "bare" => ["PAN: {investor_kyc.PAN}"],
    "no_switch" => ["Quantity: {raw:MERGEFIELD Qty_in_words}"],
    "space_name" => ["Collected: {raw:MERGEFIELD \"=collected amount\" \\* MERGEFORMAT}"],
    "typed" => ["Fund: «=fund.name»"],
    "stray_end" => ["Before", "{x:endIf}", "After"],
    "crossed" => ["{a:if}", "A", "{b:if}", "B", "{a:endIf}", "{b:endIf}"],
    "end_name_differs" => ["{x:if}", "X", "{y:endIf}"],
    # E62 — a branch of a condition whose name has "?": the engine never sees the :else (drift: both lost)
    "else_question" => ["Before", "{#{KYC_IF}:if}", "INDIVIDUAL TEXT", "{#{KYC_IF}:else}", "ELSE TEXT", "{#{KYC_IF}:endIf}", "After"],
    # E63 — "=x:if" with no end: a value field to the engine, so generation does not stop
    "equals_no_end" => ["Before", "{=x:if}", "STILL PRINTED"],
    # Generation (H5–H8, E27, E33): fields the commitment generator can fill, so only the check decides
    "gen_clean" => ["Commitment letter for {=capital_commitment.investor_name}", "Fund: {=fund.name}", "Thank you"],
    "gen_warning" => ["PAN: {investor_kyc.PAN}", "Fund: {fund.name}", "Folio: {capital_commitment.folio_id}",
                      "Investor: {capital_commitment.investor_name}"],
    "gen_warning_one" => ["Fund: {fund.name}", "Thank you"],
    "inline" => ["Dear {x:if}Mr {x:endIf}Rao"],
    "header" => ["header: Header text {=#{KYC_IF}:if}", "header: {=#{KYC_IF}:endIf}", "Body"],
    "table_row" => ["row: Total | {rows:each(r)}", "row: {=r.amount} | ", "row: {rows:endEach} | "],
    "markup" => ["<b>Total</b> {investor_kyc.PAN}"],
    "numbered" => ["{x:if}", "Body", "num: 5.2 Date: {x:endIf}"],
    "two_fields_text" => ["{a:if}", "A", "Date: Place: {a:endIf} {b:if}", "B", "{b:endIf}"],
    "unsafe_split" => ["{=a:if}", "A", "Place:{a:endIf}Mumbai"],
    "unless_and_equals" => ["{=a:if}", "A", "{=a:endIf}", "{x:unless}", "X", "{x:endUnless}"],
    "bare_and_space" => ["PAN: {investor_kyc.PAN}", "Collected: {raw:MERGEFIELD \"=collected amount\" \\* MERGEFORMAT}"],
    "equals_and_row" => ["{=a:if}", "A", "{=a:endIf}", "row: Total | {rows:each(r)}", "row: {=r.amount} | ", "row: {rows:endEach} | "],
    "split_code" => ["{split:=a:if}", "A", "{a:endIf}"],
    "every_fixable" => ["{=a:if}", "A", "{a:endIf}", "{b:if}", "B", "{b:elseIf}", "C", "{b:endIf}", "PAN: {investor_kyc.PAN}",
                        "Quantity: {raw:MERGEFIELD Qty_in_words}", "Fund: «=fund.name»", "{c:if}", "C", "{c:endIf} {d:if}", "D", "{d:endIf}",
                        "{e:if}", "E", "Date: {e:endIf}"],
    "partly_fixable" => ["{=a:if}", "A", "{=a:endIf}", "{#{KYC_IF}:if}", "No end"],
    "missing_field" => ["UBO: {=investor_kyc.custom_fields.ubo_nmbr}"],
    # E44 — a fund template's condition and value
    "fund_conditions" => ["{fund.capital_commitments:if(any?)}", "Commitments: {=fund.name}", "{fund.capital_commitments:endIf}"],
    # Review of PR 2005: one section ends and the next starts in the same table row (rule 9 in a row)
    "row_two_sections" => ["row: {x:if} | A", "row: {x:endIf} | {y:if}", "row: B | {y:endIf}"],
    # Review of PR 2005: two typed «…» in one run of text, and the same one twice
    "two_typed" => ["Name: «investor_name», PAN: «pan»", "Again: «pan» and «pan»"],
    # Review of PR 2005: a bare field whose name is an ordinary word
    "bare_date" => ["Signed on {date}", "Fund: {=fund.name}"],
    "writer_field" => ["Touched: {=capital_commitment.touch}"],
    "fifty" => (1..50).map { |i| "Field #{i}: {investor_kyc.field_#{i}}" },
    "fifty_one" => (1..51).map { |i| "Field #{i}: {investor_kyc.field_#{i}}" }
  }.freeze

  module_function

  # Writes the named template to `dir` and returns its path
  def write(name, dir)
    lines = TEMPLATES.fetch(name)
    DocxTemplateBuilder.write(File.join(dir, "#{name}.docx"), lines)
  end
end
