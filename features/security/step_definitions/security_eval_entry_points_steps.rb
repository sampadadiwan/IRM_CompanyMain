# EV2, EV3, EV4 — stored formulas that run as Ruby (docs/security/eval_entry_points_fixes.md).
# EV2 / EV3 scenarios: features/security/owasp_review_2026_11.feature (beside C1).
# EV4 scenarios: features/api/import_upload_edit_api.feature (bearer-token JSON).
# EV1 has its own steps: call_fee_formula_support_only_steps.rb.

module EvalEntryPointsHelpers
  KOSHER_FORMULA = "You cannot do CRUD operations in a formula".freeze
  KOSHER_FEE = "You cannot do CRUD or system operations in a fee formula".freeze

  # The save checks the text meets (FundFormula#formula_kosher?, CallFee#notes_kosher?), run on their own: the
  # rest of each model's validations need a fund, call and dates that are not what EV2 tests
  def ev2_save_errors(text)
    fund_formula = FundFormula.new(formula: text)
    fund_formula.formula_kosher?
    call_fee = CallFee.new(notes: text, formula: true)
    call_fee.notes_kosher?
    fund_formula.errors[:formula] + call_fee.errors[:notes]
  end
end
World(EvalEntryPointsHelpers)

##############################################################################
# EV2 — the word list
##############################################################################

# EV2-X1 — refused by the save check and by the evaluation guard. The evaluation path is only tried once the guard
# is known to refuse the text, so a miss fails the step instead of running the payload (exit!, sleep, …)
Then(/^the formula guard refuses on save and at evaluation: (.+)$/) do |text|
  expect(ev2_save_errors(text)).to include(EvalEntryPointsHelpers::KOSHER_FORMULA, EvalEntryPointsHelpers::KOSHER_FEE)
  expect { ApplicationRecord.safe_eval!(text, context: "EV2-X1") }.to raise_error(ApplicationRecord::UnsafeEvalError)
  expect { FormulaSandbox.evaluate(text, binding, profile: "call_fee", context: "EV2-X1") }
    .to raise_error(ApplicationRecord::UnsafeEvalError)
end

# EV2-H1 — real production formula shapes: no save error, and evaluation is not refused. They run against stand-in
# locals, so a NameError / NoMethodError from the stand-ins is fine: only a refusal by the guard fails the step
Then("these production formula shapes save and are not refused at evaluation:") do |table|
  table.hashes.each do |row|
    text = row["formula"]
    expect(ev2_save_errors(text)).to be_empty, "#{text} was refused on save"
    commitment = Struct.new(:committed_amount_cents, :percentage, :collected_amount_cents).new(100_000, 10, 50_000)
    begin
      FormulaSandbox.evaluate(text, binding.tap { |b| b.local_variable_set(:capital_commitment, commitment) },
                              profile: "call_fee", context: "EV2-H1")
    rescue ApplicationRecord::UnsafeEvalError => e
      raise "#{text} was refused at evaluation: #{e.message}"
    rescue StandardError, SyntaxError
      # The stand-in locals do not answer every call a real formula makes; the guard let it through, which is the test
      nil
    end
  end
end

# EV2-H1 — a free-text fee note (not a formula) still saves
Then("these fee notes still save:") do |table|
  table.hashes.each do |row|
    expect(ev2_save_errors(row["notes"])).to be_empty, "#{row['notes']} was refused on save"
  end
end

##############################################################################
# EV3 — the scope named in a formula's meta_data
##############################################################################

Given("the fund has {int} account entries") do |count|
  count.times do |index|
    FactoryBot.create(:account_entry, entity: @fund.entity, fund: @fund, name: "EV3 entry #{index}", entry_type: "Expense",
                                      reporting_date: Time.zone.today, amount: 10, cumulative: false)
  end
end

# The allocation step's own guard (AllocateMasterFundAccountEntries.apply_meta_data_scope), on the fund's entries
When("fund formula {int} with the meta_data {string} narrows the fund's account entries") do |id, meta_data|
  fund_formula = FundFormula.new(id:, meta_data:)
  @ev3_error = nil
  @ev3_relation = AccountEntryAllocation::AllocateMasterFundAccountEntries.apply_meta_data_scope(@fund.account_entries, fund_formula)
rescue StandardError => e
  @ev3_error = e
end

Then("the run stops with {string}") do |message|
  expect(@ev3_error&.message).to eq(message)
end

Then("the fund still has {int} account entries") do |count|
  expect(AccountEntry.where(fund_id: @fund.id).count).to eq(count)
end

Then("the narrowed account entries join {string}") do |table|
  expect(@ev3_error).to be_nil
  expect(@ev3_relation.to_sql).to include("INNER JOIN #{table}")
  # The relation still runs
  expect(@ev3_relation.count).to eq(0)
end

# EV3-X2 — the save-time check alone (FundFormula#meta_data_scope_allowed): the rest of a formula's validations need
# a fund and a rule type that are not what EV3 tests
Then("a fund formula with the meta_data {string} is refused with {string}") do |meta_data, message|
  fund_formula = FundFormula.new(meta_data:)
  fund_formula.meta_data_scope_allowed
  expect(fund_formula.errors[:meta_data].join).to include(message)
end

Then("a fund formula with the meta_data {string} saves") do |meta_data|
  fund_formula = FundFormula.new(meta_data:)
  fund_formula.meta_data_scope_allowed
  expect(fund_formula.errors[:meta_data]).to be_empty
end

# A row stored before the check (written past validations, as an old import could have): the check runs only when
# meta_data changes, so editing anything else still saves
Then("a stored fund formula with the meta_data {string} still saves when only its description changes") do |meta_data|
  fund_formula = FundFormula.new(meta_data:, formula: "0") # a stored formula always has a formula
  fund_formula.clear_changes_information # as if loaded from the database
  fund_formula.description = "Edited"
  expect(fund_formula.meta_data_changed?).to be(false)
  fund_formula.valid?
  expect(fund_formula.errors[:meta_data]).to be_empty
end

##############################################################################
# EV4 — editing an import upload
##############################################################################

Given("the fund has a completed {string} upload {string}") do |import_type, name|
  @import_upload = ImportUpload.create!(entity: @fund.entity, owner: @fund, import_type:, name:, user_id: @user.id,
                                        status: "Completed",
                                        import_file: File.open(File.absolute_path("./public/sample_uploads/fund_units.xlsx")))
  api_ids[:import_upload] = @import_upload.id
end

Then("the upload {string} still has the type {string} and the status {string}") do |name, import_type, status|
  upload = @import_upload.reload
  expect([upload.name, upload.import_type, upload.status]).to eq([name, import_type, status])
end
