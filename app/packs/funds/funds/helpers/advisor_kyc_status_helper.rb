# Badges for the Advisor KYC Status report
module AdvisorKycStatusHelper
  # Same colours as the KYC page's "KYC Status" badge (investor_kycs/_show)
  KYC_STATUS_BADGES = {
    "not_sent" => "bg-secondary", "link_sent" => "bg-info", "draft_saved" => "bg-warning text-dark",
    "completed" => "bg-success", "verified" => "bg-success"
  }.freeze

  # Same colours as the KYC agent dashboard (support_agents/_kyc_dashboard_table)
  AGENT_STATUS_BADGES = {
    "Successful" => "bg-success", "Failed" => "bg-danger", "Partially Failed" => "bg-warning text-dark", "Expired" => "bg-dark"
  }.freeze

  # Same colours as the Extraction Report tab (investor_kycs/_details)
  EXTRACTION_STATUS_BADGES = {
    "Invalid Doc" => "bg-danger", "Mismatch" => "bg-danger", "Partial Match" => "bg-warning text-dark",
    "Stale Doc" => "bg-warning text-dark", "No Issues" => "bg-success"
  }.freeze

  def advisor_kyc_status_badge(row)
    tag.span(row.kyc_status_label, class: "badge #{KYC_STATUS_BADGES.fetch(row.kyc_status, 'bg-secondary')}")
  end

  def advisor_kyc_agent_badge(status)
    return "—" if status.blank?

    tag.span(status, class: "badge #{AGENT_STATUS_BADGES.fetch(status, 'bg-secondary')}")
  end

  # For staff the badge opens the KYC's Extraction Report tab. An advisor has no such tab: plain badge.
  def advisor_kyc_extraction_badge(row, link:)
    return "—" if row.extraction.nil?

    badge = tag.span(row.extraction.status, class: "badge #{EXTRACTION_STATUS_BADGES.fetch(row.extraction.status, 'bg-secondary')}")
    link && row.extraction.run? ? link_to(badge, investor_kyc_path(row.kyc, tab: "extraction-report-tab")) : badge
  end

  # A column heading with an info icon saying where the column comes from
  def advisor_kyc_heading(label, help)
    safe_join([label, " ", tag.i(class: "ti ti-info-circle text-muted", data: { bs_toggle: "tooltip", bs_title: help }, aria: { label: help })])
  end
end
