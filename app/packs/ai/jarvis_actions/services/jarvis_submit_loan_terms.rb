# frozen_string_literal: true

# Sends a loan's draft terms for approval, as its Submit button does (LoanTermsAction.submit)
class JarvisSubmitLoanTerms < JarvisLoanTermsAction
  KEY = "submit_loan_terms"
  LABEL = "Send loan terms for approval"
  ABOUT = "sends a loan's draft terms to the approvers. The terms themselves are written on the loan's page."

  def problem
    return loan_problem if loan_problem
    return "#{loan.name} has no terms yet." unless version
    return "The terms of #{loan.name} are #{version.status_label.downcase}, so there is nothing to send." unless version.status == "draft"
    return "You can't send these terms." unless policy_allows?(version, :submit?)

    refused_by { LoanTermsAction.submit(LoanTermsVersion.find(version.id), user:) }
  end

  def preview
    { "icon" => "send", "tone" => "blue", "title" => "Send the terms of #{loan.name} for approval", "desc" => described,
      "notes" => [words, others_note, approvers_note].compact_blank, "sources" => [loan_source] }
  end

  def apply
    done!(LoanTermsAction.submit(version, user:))
    version
  end

  def figures = super.merge("approvers" => approvers.map(&:id).sort)
end
