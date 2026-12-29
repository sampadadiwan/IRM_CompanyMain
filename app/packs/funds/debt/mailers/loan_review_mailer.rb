# ⑨ Mail for LoanReviewNotifier: the review's figures, for someone who can still read the report. No borrower or amount in
# the subject. Dates read "Mar 31, 2027" (CLAUDE.md).
# Worked example H-GE — openspec/changes/debt-fund-management/phase9-agents.md#10-notifications
class LoanReviewMailer < ApplicationMailer
  helper LoanReviewHelper

  def weekly
    @report = LoanAgentReportPolicy::Scope.new(@user, SupportAgentReport).resolve.find_by(id: params[:report_id])
    # Access was taken away while the email waited
    return if @report.nil? || !LoanAgentReportPolicy.new(@user, @report).show?

    @fund = @report.owner
    @figures = @report.json_fields["figures"].to_h
    return unless LoanReviewFigures.news?(@figures)

    send_mail(subject: "Loan review: #{@fund.name}, #{I18n.l(Date.iso8601(@figures['on']), format: :email, locale: :en)}")
  end
end
