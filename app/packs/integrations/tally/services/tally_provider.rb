# The Tally connector (accounting-connectors ④). TallyPrime keeps a company's books on the company's own computer and
# has no cloud API, so there is no sign-in: an admin connects a portfolio company by naming its company in Tally (or the
# founder does, through a connect link), and the books arrive as Tally's own XML export (Masters + Day Book), uploaded
# on the connection page or the founder's link page. Each upload is one pass: the export is read into the same
# per-account monthly totals as Xero's, the accounts go to the Mapping tab, and the mapped KPIs go through the KPI
# import. Sync now applies the latest upload again (after a mapping change). Nothing is fetched on a schedule.
class TallyProvider < IntegrationProvider
  # Tally's primary group → the standard KPI it suggests (Mapping tab)
  SUGGESTIONS = { "Sales Accounts" => "Revenue", "Direct Incomes" => "Revenue", "Indirect Incomes" => "Revenue",
                  "Purchase Accounts" => "COGS", "Direct Expenses" => "COGS", "Indirect Expenses" => "Operating expenses",
                  "Bank Accounts" => "Cash", "Cash-in-Hand" => "Cash" }.freeze

  # The simulated company's ledgers: [name, name, group, nature, base amount]; "Travelling Expenses" sits in a
  # user-defined group (Office Expenses, under Indirect Expenses), as a real chart often does
  STANDARD_ACCOUNTS = [
    ["Sales", "Sales", "Sales Accounts", "Income", 1_190_000], ["Interest Received", "Interest Received", "Indirect Incomes", "Income", 50_000],
    ["Purchases", "Purchases", "Purchase Accounts", "Expense", 410_000], ["Salaries", "Salaries", "Indirect Expenses", "Expense", 320_000],
    ["Travelling Expenses", "Travelling Expenses", "Office Expenses", "Expense", 45_000], ["HDFC Bank", "HDFC Bank", "Bank Accounts", "Asset", 5_800_000]
  ].freeze
  SIMULATED_COMPANY = "Simulated Tally company".freeze
  MAX_FILES = 3

  def key = "tally"
  def label = "Tally"
  def organisation_word = "company"
  def description = "Portfolio company books into KPIs, from Tally's XML export"
  def capabilities = %i[pull]
  def owner_types = ["Investor"]
  def pass_interval = 24.hours
  def maps_accounts? = true
  def account_suggestions = SUGGESTIONS
  def uploads_exports? = true
  def scheduled_passes? = false

  # Needs no app registered with anyone, so it is connectable in every region
  def configured? = true

  def mapping_note = "Each upload of Tally's export (and Sync now, which applies the latest upload again) adds up each KPI's ledgers for every closed month in it and sends the figures through the KPI import as unapproved KPIs."
  def mapping_empty_note = "No ledgers yet. They appear after the first upload of Tally's export."

  # There is no sign-in: anything that tries one is refused
  def authorize_host = "tally.invalid"
  def authorize_url(**) = raise(ActiveRecord::RecordNotFound, "Tally has no sign-in")
  def exchange_code(**) = raise(IntegrationProvider::Rejected.new("no sign-in", plain: "Tally has no sign-in"))
  def exchange_code_for(**) = exchange_code

  def simulated_connection_name = "Tally · #{SIMULATED_COMPANY} (simulated)"

  # The company's name in Tally identifies it (an export names it; two companies of the firm can't share one)
  def self.company_id(name) = "tally:#{Digest::SHA256.hexdigest(name.to_s.squish.downcase).first(40)}"

  # [grant, nil] — IntegrationSimulation's form path
  def simulated_form_grant(owner) = [form_grant(SIMULATED_COMPANY, owner, simulated: true), nil]

  def form_grant(company_name, owner, simulated: false)
    name = company_name.to_s.squish.first(100)
    settings = { "company_name" => name }
    settings["simulated"] = true if simulated
    Grant.new(credentials: {}, expires_at: nil, external_account_id: self.class.company_id(name), external_account_name: name,
              name: "Tally · #{owner.investor_name}#{' (simulated)' if simulated}".truncate(100), settings:)
  end

  # IntegrationOrganisationChoice.connect! (the firm-wide "already connected" check) calls this with the company as tenant
  def grant_for(grant, _tenant, _owner) = grant

  # Connect a portfolio company's Tally company (an admin's form, or a founder's link). Raises
  # IntegrationOrganisationChoice::Taken when the firm has that company on another portfolio company.
  def connect!(owner:, company_name:, user:, simulated: false, link: nil)
    grant = form_grant(company_name, owner, simulated:)
    grant = grant.with(settings: grant.settings.merge("connected_via_link" => link.id)) if link
    IntegrationOrganisationChoice.connect!(provider: self, grant:, tenant: { "tenant_id" => grant.external_account_id, "name" => grant.external_account_name },
                                           owner:, user:)
  end

  # Starting data: the company, its groups and ledgers, and the last three closed months plus the current one
  def simulated_dynamic_seed(connection)
    months = IntegrationBooks.simulated_months
    rows = [{ "record_type" => "Company", "fields" => { "Name" => connection.external_account_name.to_s, "Currency" => connection.entity.currency.presence || "INR",
                                                        "BooksFrom" => months.last.iso8601 } },
            { "record_type" => "Group", "fields" => { "Name" => "Office Expenses", "Parent" => "Indirect Expenses" } },
            { "record_type" => "Ledger", "fields" => { "Name" => TallyMockApi::CONTRA, "Parent" => "Suspense A/c" } }]
    STANDARD_ACCOUNTS.each_with_index do |(name, _, group, _nature, base), i|
      rows << { "record_type" => "Ledger", "fields" => { "Name" => name, "Parent" => group } }
      months.each_with_index do |month, m|
        rows << { "record_type" => "MonthlyAmount", "fields" => { "Ledger" => name, "Month" => month.strftime("%Y-%m"),
                                                                  "Amount" => IntegrationBooks.simulated_amount(base, m, i).to_s } }
      end
    end
    rows
  end

  # The simulated company's export, as Tally writes it (UTF-16 with a byte-order mark): { file name => bytes }
  def sample_export(connection)
    raise ArgumentError, "only a simulated Tally has a sample export" unless connection.simulated?

    api = TallyClient.new(http: http_for(connection))
    company = connection.external_account_name.to_s
    from = connection.integration_simulated_records.live.of_type("Company").first&.fields&.dig("BooksFrom")
    from = from.present? ? Date.iso8601(from) : (Time.zone.today << 12).beginning_of_month
    { "Master.xml" => utf16(api.export_masters(company:)),
      "DayBook.xml" => utf16(api.export_day_book(company:, from:, to: Time.zone.today.end_of_month)) }
  end

  # Reads uploaded files (or raw strings) into a TallyExportParser::Result. Raises TallyExportParser::Invalid (plain
  # words) for too many or too large files, or an export CapHive can't use.
  def read_export(files)
    raise TallyExportParser::Invalid.new("too many files", plain: "Upload at most #{MAX_FILES} files") if files.size > MAX_FILES
    # Refused before reading a byte of an oversized file
    raise TallyExportParser::Invalid.new("too large", plain: "Each file must be under 20 MB") if files.any? { |f| f.respond_to?(:size) && f.size > TallyExportParser::MAX_BYTES }

    result = TallyExportParser.new(files.map { |f| f.respond_to?(:read) ? f.read : f.to_s }).call
    raise TallyExportParser::Invalid.new("no closed month", plain: "The export has no closed month yet (only this month's vouchers)") if result.months.empty?

    result
  end

  # An upload: the export (files, or a Result already read) must be this company's; it is kept on a queued pass (the
  # Activity entry) and the pass runs. @return [IntegrationSyncRun]
  # run_now: run the pass here rather than in a job (the showcase, whose steps show each result)
  def upload!(connection, files_or_result, user:, run_now: false)
    result = files_or_result.is_a?(TallyExportParser::Result) ? files_or_result : read_export(files_or_result)
    expected = connection.settings_hash["company_name"].to_s
    if result.company.present? && self.class.company_id(result.company) != connection.external_account_id
      raise TallyExportParser::Invalid.new("company #{result.company.truncate(60)}",
                                           plain: "This export is for #{result.company.truncate(60)}, not #{expected}. Export #{expected} from Tally.")
    end

    now = Time.current
    run = IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "pass", trigger: "manual",
                                     status: "queued", queued_at: now, created_by: user, payload: { "export" => result.to_export })
    connection.update_columns(settings: connection.settings_hash.merge("tally_export_run_id" => run.id, "tally_export_at" => now.iso8601),
                              updated_at: now)
    run_now ? IntegrationPassJob.perform_now(connection.id, "manual", user&.id, run.id) : IntegrationPassJob.perform_later(connection.id, "manual", user&.id, run.id)
    run
  end

  # The pass: this entry's upload, or (Sync now) the latest one
  def sync_pass(connection, run)
    export = run.payload.is_a?(Hash) ? run.payload["export"] : nil
    export ||= IntegrationSyncRun.where(integration_connection_id: connection.id, id: connection.settings_hash["tally_export_run_id"])
                                 .pick(:payload)&.dig("export")
    raise IntegrationProvider::Skip.new("no export", plain: "No Tally export uploaded yet") unless export

    accounts, totals, months = TallyExportParser.from_export(export)
    IntegrationBooks.finish_pass!(connection, run, accounts:, totals:, months:)
  end

  private

  def utf16(text) = "\xFF\xFE".b + text.encode(Encoding::UTF_16LE).b
end
