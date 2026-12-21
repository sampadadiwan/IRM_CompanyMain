# DEFUNCT: KPIs are uploaded as workbooks (KpiWorkbookReader). Unlike the workbook upload, this row-by-row import stores the value as it
# is in the sheet and does NOT multiply it by the mapping's denomination, while every reader takes the stored value as the full amount
# (KpiUnit). If it is ever brought back, it must multiply too.
class ImportKpi < ImportUtil
  STANDARD_HEADERS = ["Name", "Period", "Value", "As Of", "Notes"].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  def post_process(ctx, import_upload:, **)
    super
    # This recomputes the KPI percentage change for all KPIs of this entity
    KpiPercentageChangeJob.perform_later(import_upload.entity.investors.portfolio_companies.pluck(:id), import_upload.user_id)
    true
  end

  def save_row(user_data, import_upload, custom_field_headers, ctx)
    name, value, _, _, notes = get_data(user_data)
    import_upload.entity_id

    portfolio_company = nil
    if user_data['Portfolio Company'].present?
      portfolio_company = remember(ctx, :portfolio_company, user_data['Portfolio Company']) do
        import_upload.entity.investors.where(name: user_data['Portfolio Company'], category: "Portfolio Company").first
      end
      raise "Portfolio Company #{user_data['Portfolio Company']} not found" if portfolio_company.blank?
    elsif import_upload.owner_type == "KpiReport"
      portfolio_company = import_upload.owner.portfolio_company
    elsif import_upload.owner_type == "Investor"
      portfolio_company = import_upload.owner
    end

    # Every lookup below is scoped to the portfolio company, so it must be resolved
    # by now - a sheet with no Portfolio Company column uploaded against an owner
    # that is neither a KpiReport nor an Investor would otherwise fail on nil
    raise "Portfolio Company must be specified - add a 'Portfolio Company' column or upload against a portfolio company" if portfolio_company.blank?

    entity_id = import_upload.entity_id
    kpi_report = setup_kpi_report(entity_id, portfolio_company, user_data, import_upload)
    # The mapping lookup is scoped to this portfolio company (it used to be global, so a company
    # could silently pick up another company's mapping for the same reported name) and is now
    # REQUIRED: Kpi validates investor_kpi_mapping_id on new records, so importing without one
    # would create rows that can never be approved. Raising here fails just this row and surfaces
    # the missing mapping in the import results, telling the user to upload mappings first.
    investor_kpi_mapping = remember(ctx, :kpi_mapping, portfolio_company.id, name) do
      InvestorKpiMapping.find_by(investor_id: portfolio_company.id, reported_kpi_name: name)
    end
    raise "No KPI mapping found for '#{name}' in #{portfolio_company.name}. Upload the KPI mappings for this portfolio company first" if investor_kpi_mapping.blank?

    name = investor_kpi_mapping.standard_kpi_name || name

    # Look for existing approved KPI
    existing_approved = Kpi.approved.find_by(name:, entity_id:, kpi_report_id: kpi_report.id, portfolio_company:, investor_kpi_mapping_id: investor_kpi_mapping&.id)

    # Don't create anything if the value is the same as already approved
    if existing_approved && existing_approved.value.to_d.round(6) == value.to_d.round(6)
      Rails.logger.debug { "Kpi with name #{name} already exists and has same value" }
      return true
    end

    # Find or initialize an unapproved KPI
    kpi = Kpi.unapproved.where(name:, entity_id:, kpi_report_id: kpi_report.id, portfolio_company:, investor_kpi_mapping_id: investor_kpi_mapping&.id).first_or_initialize

    Rails.logger.debug user_data
    kpi.assign_attributes(notes:, value:, display_value: value, import_upload_id: import_upload.id, investor_kpi_mapping:)

    kpi.investor_kpi_mapping = investor_kpi_mapping if investor_kpi_mapping.present?
    # Objects already in hand, so validating the row doesn't fetch them again
    kpi.entity = import_upload.entity
    kpi.kpi_report = kpi_report
    setup_custom_fields(user_data, kpi, custom_field_headers - ["Tag"])

    Rails.logger.debug { "Saving unapproved kpi with name '#{kpi.name}'" }
    kpi.save!

    true
  end

  # Reference rows the sheet repeats (the import never writes them), read once per file instead of once per row
  def remember(ctx, *key)
    memo = (ctx[:kpi_lookups] ||= {})
    memo.key?(key) ? memo[key] : memo[key] = yield
  end

  def setup_kpi_report(entity_id, portfolio_company, user_data, import_upload)
    _, _, as_of, period, = get_data(user_data)
    tag = user_data['Tag'].presence || "Actual"

    kpi_report = KpiReport.find_or_initialize_by(as_of:, period:, entity_id:, portfolio_company:, tag_list: tag)
    if kpi_report.new_record?
      # Save it as a new record
      kpi_report.user_id = import_upload.user_id
      kpi_report.form_type = import_upload.entity.form_types.where(name: "KpiReport").first
      kpi_report.save!
    end
    # Attach the uploaded document to the KpiReport
    attach_uploaded_document(kpi_report, import_upload)

    kpi_report
  end

  def get_data(user_data)
    # Name drives the mapping lookup, so a blank cell must name the column
    name = cell(user_data, 'Name', required: true).strip
    value = user_data['Value']
    as_of = parse_date_cell(user_data, 'As Of', required: true)
    notes = user_data['Notes']
    period = user_data['Period']

    [name, value, as_of, period, notes]
  end

  def attach_uploaded_document(kpi_report, import_upload)
    name = "#{kpi_report} Uploaded"
    existing = kpi_report.documents.where(name:).first
    if existing.present?
      Rails.logger.debug "Uploaded Kpis Document already exists"
    else
      Document.create(name:, owner: kpi_report, user_id: import_upload.user_id, entity_id: kpi_report.entity_id, file_data: import_upload.import_file_data, import_upload_id: import_upload.id, orignal: true, send_email: false)
    end
  end
end
