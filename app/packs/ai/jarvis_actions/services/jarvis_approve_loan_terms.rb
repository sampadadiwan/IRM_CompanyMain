# frozen_string_literal: true

# Approves a loan's terms, as the Approve button does (LoanTermsAction.approve): its payments are worked out from them
class JarvisApproveLoanTerms < JarvisLoanTermsAction
  KEY = "approve_loan_terms"
  LABEL = "Approve loan terms"
  ABOUT = "approves terms that are waiting for approval."
  def self.risk = "approves loan terms"

  def problem
    return loan_problem if loan_problem
    return "No terms of #{loan.name} are waiting for approval." unless version&.submitted?
    return "You need the Approver role to approve the terms of #{loan.name}." unless policy_allows?(version, :approve?)

    refused_by { LoanTermsAction.approve(LoanTermsVersion.find(version.id), user:) }
  end

  def preview
    { "icon" => "circle-check", "tone" => "green", "title" => "Approve the terms of #{loan.name}", "desc" => described,
      "notes" => [words, others_note, effect, told, "The borrower is not emailed."].compact_blank, "sources" => [loan_source] }
  end

  def apply
    done!(LoanTermsAction.approve(version, user:))
    version
  end

  private

  # As LoanApprovalNotifier: never the person who approves
  def told
    people = version.preparers.select(&:active?).reject { |person| person.id == user.id }.select { |person| loans.any? { |row| LoanPolicy.new(person, row).show? } }
    "#{names(people.map(&:full_name))} #{people.one? ? 'is' : 'are'} told." if people.any?
  end

  def effect
    return "The loan can then be lent." if version.version_no == 1

    "They replace the terms in force from #{day(version.effective_from)}, and the payments after that are worked out again."
  end
end
