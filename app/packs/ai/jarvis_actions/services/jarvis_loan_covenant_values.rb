# frozen_string_literal: true

# A covenant of the loan by its name, as the loans lookup lists them (about one_loan)
module JarvisLoanCovenantValues
  private

  def covenants = @covenants ||= loan.loan_covenants.running.to_a

  def covenant = @covenant ||= covenants.select { |row| row.name.casecmp?(inputs["covenant"].to_s) }.then { |found| found.first if found.one? }

  def covenant_problem
    return if covenant
    return "#{loan.name} has no covenants being tested." if covenants.empty?
    return "Two covenants of #{loan.name} are called #{inputs['covenant']}. Record this one on the loan's page." if covenants.many? { |row| row.name.casecmp?(inputs["covenant"].to_s) }

    "#{loan.name} has no covenant called #{inputs['covenant']}. It has: #{names(covenants.map(&:name), 10)}."
  end
end
