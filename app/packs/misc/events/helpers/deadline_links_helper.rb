# Where a FundDeadlines::Deadline links to - one place for the calendar chips, the breadcrumb
# menu, the subscription feed and the weekly digest email.
#
# A compliance duty has no page of its own: it links to the duties list narrowed to that duty
# and period (duty_key / period_key are ransackable; a fund_id condition would be silently ignored).
module DeadlineLinksHelper
  def fund_deadline_path(deadline, **)
    fund_deadline_route(deadline, :path, **)
  end

  # @param options e.g. sub_domain: for emails
  def fund_deadline_url(deadline, **)
    fund_deadline_route(deadline, :url, **)
  end

  private

  def fund_deadline_route(deadline, suffix, **)
    record = deadline.record
    case deadline.kind
    when :capital_call then public_send(:"capital_call_#{suffix}", record, **)
    when :distribution then public_send(:"capital_distribution_#{suffix}", record, **)
    when :obligation then public_send(:"side_letter_obligation_#{suffix}", record, **)
    when :register_item then public_send(:"compliance_register_item_#{suffix}", record, **)
    when :spv_filing then public_send(:"spv_filing_#{suffix}", record, **)
    when :compliance_duty
      public_send(:"compliance_duties_#{suffix}",
                  **, q: { duty_key_eq: record.duty_key, period_key_eq: record.period_key })
    end
  end
end
