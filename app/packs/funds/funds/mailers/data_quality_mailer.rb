# frozen_string_literal: true

# Sends the Data Quality Agent health-score and fix-it report for a single fund.
# Recipients must be explicitly configured — no fallback to all entity employees.
# Respects the entity sandbox setting: when sandbox is ON, redirects to sandbox_emails.
#
# @see DataQualityAgent#send_quality_report
class DataQualityMailer < ApplicationMailer
  helper SupportAgentEmailHelper

  # The quality email as HTML, rebuilt from a run's saved report (the agent saves health_score,
  # check_results and each check's issues on it), for the agent's Execution History. Same
  # template and layout as the email; nothing is sent and recipients don't matter.
  #
  # @param report [SupportAgentReport] a DataQualityAgent report on a Fund
  # @return [String] the email's HTML document
  def self.report_html(report)
    data = report.json_fields || {}
    mailer = new
    # The same instance variables #quality_report sets from the run's ctx
    mailer.instance_variable_set(:@support_agent, report.support_agent)
    mailer.instance_variable_set(:@fund, report.owner)
    # Read back from JSON, statuses are strings: the template compares symbols (:pass, :skipped)
    mailer.instance_variable_set(:@check_results, Array(data["check_results"]).map { |c| c.symbolize_keys.merge(status: c["status"].to_s.to_sym) })
    mailer.instance_variable_set(:@issues, %i[commitment_issues valuation_issues fx_issues].index_with { |key| Array(data[key.to_s]) })
    mailer.instance_variable_set(:@health_score, data["health_score"].to_i)
    mailer.render_to_string(template: "data_quality_mailer/quality_report", layout: "mailer")
  end

  # @param support_agent [SupportAgent] agent record with json_fields["email"] recipients
  # @param fund [Fund] the fund this report covers
  # @param ctx [Hash] contains :check_results, :issues, :health_score
  def quality_report(support_agent, fund, ctx)
    @support_agent = support_agent
    @fund          = fund
    @check_results = ctx[:check_results]
    @issues        = ctx[:issues]
    @health_score  = ctx[:health_score]

    # Redirect to sandbox_emails when entity is in sandbox mode
    to = if fund.entity.entity_setting&.sandbox
           fund.entity.entity_setting.sandbox_emails
         else
           support_agent.json_fields["email"]
         end

    if to.blank?
      Rails.logger.info("[DataQualityMailer] No recipients for quality report (fund #{fund.id}) — skipping send")
      return
    end

    mail(to:, subject: "Data Quality Report — #{fund.name} (#{@health_score}%)")
  end
end
