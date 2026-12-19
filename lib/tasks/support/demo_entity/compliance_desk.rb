class DemoEntity
  # Fund compliance as the firm's compliance officer keeps it: the SEBI rules (India only) and the fund's own agreement (LPA)
  # attached to both funds, the signed investment committee (IC) notes, the app's nightly runs, and what a person has done about the findings.
  #
  # Nothing here writes a result: ComplianceRunOperation (the real nightly run) tests each rule against the calls, commitments,
  # purchases and documents the story created. Example: the LPA caps one company at 13% of investable funds. The follow-on in Kirana
  # took it to about 14.5%, so the run itself finds the breach and opens the register item.
  #
  # No AI is called: the facts in the IC notes are entered by hand, which the app offers beside AI reading.
  class ComplianceDesk
    NOTE = FundBook::NOTE
    IST = "Asia/Kolkata".freeze
    SEBI_PACK = "SEBI — AIF".freeze
    SEBI_FILES = %w[sebi_aif_v1 sebi_aif_v1_1].freeze
    SINGLE_COMPANY_PCT = 13
    # Figures the LPA rules take from the SEBI pack's own definitions
    SHARED_MEASURES = %w[corpus est_expenses investable_funds cost_per_investee].freeze

    # What happened to a purchase's IC note, by what the purchase was; everything else was signed in time
    #   late — signed ten days after the money left; unsigned — uploaded, never signed; missing — nobody wrote one
    LATE = "SkillSprout".freeze
    UNSIGNED = "CareFirst Bridge Note".freeze
    # Put in more than the committee had approved
    OVER_APPROVAL = "Tandoor".freeze
    # Signed, but nobody has entered what the note says yet
    UNREAD = "CareFirst Clinics Pvt Ltd Equity".freeze

    # costs: { fund => this year's running costs, in whole units of the currency }; a fund left out has not entered the figure, so its check cannot run
    def initialize(entity:, market:, owner:, approver:, funds:, since:, today:, costs:, say:)
      @entity = entity
      @market = market
      @owner = owner
      @approver = approver
      @funds = funds
      @since = since
      @today = today
      @costs = costs
      @say = say
    end

    def run
      sebi = sebi_pack if @market.india?
      lpa = lpa_pack
      # Packs apply from the version's own date, so a SEBI pack loaded earlier with a later date moves the start
      @attached_on = [@since, sebi&.versions&.select(&:published?)&.filter_map(&:effective_from)&.min].compact.max
      @attached = @funds.index_with { |fund| { sebi: sebi && attach(sebi, fund, "Category II"), lpa: attach(lpa, fund, "All funds") }.compact }
      set_up
      # One run before the IC notes were filed and one just after, then the last two nights: the history shows findings being cleared
      dates = run_dates
      run_on(dates.first)
      file_ic_notes
      dates.drop(1).each { |date| run_on(date) }
      work_the_register
      complete_duties
      @say.call("  Compliance: #{@attached.size} funds, #{dates.size} nightly runs, latest results #{outcomes.map { |o, n| "#{n} #{o.humanize.downcase}" }.join(', ')}")
      self
    end

    # [what, ok?] — the planted findings, found by the run itself
    def checks
      fund_one, fund_two = @funds
      [["every nightly run finished", ComplianceRun.where(entity: @entity).group(:status).count.keys == ["succeeded"]],
       *([["SEBI rules pass for Fund I", latest(fund_one, :sebi).values.uniq == ["pass"]]] if @market.india?),
       ["the run found the planted breaches", latest(fund_one, :lpa).values_at("lpa_single_company", "lpa_ic_note", "lpa_ic_amount").uniq == ["breach"]],
       ["exactly one IC note is late, one unsigned and one missing", note_problems(fund_one) == %w[missing not_signed signed_late]],
       ["the expense cap passes on the ledger's own costs, and cannot be checked for Fund II",
        [latest(fund_one, :lpa)["lpa_expense_cap"], latest(fund_two, :lpa)["lpa_expense_cap"]] == %w[pass could_not_check]],
       ["each breach has a register item, one waiting for approval",
        ComplianceRegisterItem.open_items.where(fund: fund_one).count == latest(fund_one, :lpa).values.count("breach") &&
          ComplianceRequest.pending.where(entity: @entity).one?]]
    end

    private

    # check key => outcome in the fund's newest run
    def latest(fund, pack)
      run = ComplianceRun.where(fund:, status: "succeeded").order(:run_date, :id).last
      ComplianceResult.where(compliance_run: run, fund_compliance_pack: @attached.fetch(fund)[pack]).pluck(:check_key, :outcome).to_h
    end

    # "missing", "not_signed", "signed_late" — as the app found them, worked out afresh
    def note_problems(fund)
      attachment = @attached.fetch(fund)[:lpa].reload
      context = ComplianceMeasureQuery.context(fund:, as_of: @today, setup: ComplianceEntitySetup.for(@entity), version: attachment.compliance_pack_version)
      ComplianceDocumentCheckQuery.call(attachment.compliance_pack_version.check("lpa_ic_note"), context).failing.pluck("code").sort
    end

    def outcomes = @attached.flat_map { |fund, packs| packs.keys.flat_map { |pack| latest(fund, pack).values } }.tally

    # ---------- The rules ----------

    # CapHive's own SEBI pack is shared by every firm in the database, so it is loaded only when missing. Its file waits for a real
    # counsel review; a demo says plainly that there was none.
    def sebi_pack
      SEBI_FILES.each_with_index do |file, i|
        pack = CompliancePack.caphive.find_by(name: SEBI_PACK)
        next if pack && pack.versions.count(&:published?) > i

        data = JSON.parse(Rails.root.join("db/seeds/compliance/#{file}.json").read)
        # The first version must already count when the first run happens; the next one keeps its own (later) date
        data["version"]["effective_from"] = @since.iso8601 if i.zero?
        data["version"].merge!("counsel_reviewer" => "DEMO ONLY — not counsel reviewed", "counsel_reviewed_on" => @today.iso8601)
        CompliancePackLoader.call(data, publish: true)
      end
      CompliancePack.caphive.find_by!(name: SEBI_PACK)
    end

    # The fund agreement's own limits, entered by the firm
    def lpa_pack
      pack = CompliancePack.create!(entity: @entity, name: "#{@entity.name} — LPA rules", regime: "Fund agreement", locked: false)
      version = pack.versions.create!(version_no: 1, definition: lpa_definition)
      version.mark_tested!(@owner)
      version.publish!(user: @owner, attrs: { effective_from: @since, applicability: "all" }) || raise("LPA pack: #{version.errors.full_messages.to_sentence}")
      pack.reload
    end

    def lpa_definition
      sebi = JSON.parse(Rails.root.join("db/seeds/compliance/sebi_aif_v1.json").read)["definition"]
      shared = sebi["measures"].select { |m| SHARED_MEASURES.include?(m["key"]) }
      limit = { "kind" => "limit", "applies_to" => "all", "compare" => "lte", "tested" => "continuous", "override" => "any", "severity" => "breach" }
      notes = { "applies_to" => "all", "source" => "portfolio_investments", "document_input" => "ic_note", "filters" => [%w[transaction eq buy]],
                "checks_from" => @funds.map(&:start_date).min.iso8601 }
      { "currency" => @market.currency, "period_basis" => @market.period_basis, "classifications" => ["All funds"],
        "inputs" => [{ "key" => "est_expenses", "type" => "fund_figure", "label" => "estimated expenses" },
                     { "key" => "fund_expenses", "type" => "fund_figure", "label" => "running costs (year to date)" },
                     { "key" => "ic_note", "type" => "document", "label" => "IC note",
                       "facts" => [{ "key" => "company", "label" => "Company", "type" => "text" },
                                   { "key" => "amount_approved", "label" => "Amount approved", "type" => "amount" }] }],
        "measures" => shared + [{ "key" => "fund_expenses", "label" => "Running costs (year to date)", "op" => "input", "input" => "fund_expenses" }],
        "checks" => [
          limit.merge("key" => "lpa_single_company", "name" => "Single-company limit", "figure" => ["/", "cost_per_investee", "investable_funds"],
                      "limit" => { "value" => SINGLE_COMPANY_PCT, "unit" => "pct" }, "time_to_fix_days" => 60, "citation" => "LPA cl. 8.1",
                      "description" => "The most invested in any one company, as a share of investable funds. #{"Stricter than SEBI's 25%. " if @market.india?}Usually broken by a follow-on."),
          limit.merge("key" => "lpa_expense_cap", "name" => "Running costs within 0.5% of corpus", "figure" => ["/", "fund_expenses", "corpus"],
                      "limit" => { "value" => 0.5, "unit" => "pct" }, "time_to_fix_days" => 30, "citation" => "LPA cl. 9.2",
                      "description" => "This year's running costs without the management fee, against the corpus. Cannot be checked until the figure is entered in Setup."),
          # Two days to put right, so what the first run finds is overdue, and passed up to the approvers, by today
          notes.merge("key" => "lpa_ic_note", "name" => "Signed IC note for every investment", "kind" => "record_document", "on_or_before_record" => true,
                      "time_to_fix_days" => 2, "citation" => "LPA cl. 6.3",
                      "description" => "Every investment needs an investment committee note signed on or before the day the money left."),
          notes.merge("key" => "lpa_ic_amount", "name" => "Invested within the IC approval", "kind" => "content", "rule" => "record_within_fact",
                      "field" => "cost", "fact" => "amount_approved", "words" => { "record" => "invested", "fact" => "approved" }, "severity" => "breach",
                      "tested" => "continuous", "override" => "any", "time_to_fix_days" => 30, "citation" => "LPA cl. 6.4",
                      "description" => "The amount invested must not be more than the committee approved in its signed note.")
        ],
        "duties" => [{ "key" => "lpa_quarterly_lp_report", "name" => "Quarterly report sent to investors", "trigger" => { "schedule" => "quarterly" },
                       "due" => { "days_after" => "period_end", "n" => 45 }, "evidence" => false, "applies_to" => "all" },
                     { "key" => "lpa_key_person", "name" => "Key-person event notified to investors", "trigger" => { "on_demand" => true },
                       "evidence" => true, "applies_to" => "all" }] }
    end

    def attach(pack, fund, classification)
      FundCompliancePack.create!(entity: @entity, fund:, compliance_pack: pack, classification:, attached_on: @attached_on)
    end

    def set_up
      setup = ComplianceEntitySetup.for(@entity)
      setup.set_mapping("sponsor", { "categories" => ["GP"] })
      setup.set_mapping("ic_note", { "tag" => "IC Note" })
      @funds.each_with_index { |fund, i| setup.set_fund_figure("est_expenses", fund, (i.zero? ? 15 : 12) * @market.unit) }
      @costs.each { |fund, amount| setup.set_fund_figure("fund_expenses", fund, amount) }
      setup.owner = @owner
      setup.monitoring_enabled = true
      # AI help is on for what comes next. "Swept now" means the notes filed below are not sent to it by tonight's job.
      setup.ai_settings = setup.ai_settings_hash.merge("drafting" => true, "reading" => { "ic_note" => true }, "reading_swept_at" => 1.hour.from_now.iso8601)
      setup.save!
    end

    # ---------- The nightly runs ----------

    # Just before the last quarter ended, so that quarter's duties exist; then the last nights up to today
    def run_dates = [[@today.beginning_of_quarter - 3.days, @attached_on].max, @today - 10, @today - 1, @today].uniq.sort

    def run_on(date)
      @funds.each do |fund|
        at = ActiveSupport::TimeZone[IST].local(date.year, date.month, date.day, 2, 0)
        ComplianceRunOperation.call_safely(fund_id: fund.id, run_date: date, trigger: "nightly", run_at: at)
        run = ComplianceRun.where(fund:, run_date: date).order(:id).last
        raise "Compliance run of #{fund.name} on #{date}: #{run&.status} #{run&.error_summary}" unless run&.status == "succeeded"
      end
    end

    # ---------- IC notes ----------

    def purchases
      PortfolioInvestment.where(fund: @funds).where("quantity > 0").includes(:investment_instrument).order(:investment_date, :id).to_a
    end

    def file_ic_notes
      seen = Set.new
      purchases.each do |purchase|
        first = seen.add?([purchase.fund_id, purchase.investment_instrument_id])
        # A follow-on in a company the fund already holds: the team forgot that it needs a note of its own. Shares that came from
        # converting the bridge note do have one (the committee approved the conversion).
        next unless first || purchase.conversion_date

        file_note(purchase)
      end
    end

    def file_note(purchase)
      instrument = purchase.investment_instrument.name
      invested = purchase.amount_cents.to_d / 100
      approved = invested * (about?(instrument, OVER_APPROVAL) ? 0.9.to_d : 1.1.to_d)
      # A committee approves a round figure: three digits that count, so it stays on the right side of the amount in any currency
      approved = approved.round(3 - approved.to_i.to_s.length).to_d
      document = note_document(purchase, instrument, approved)
      signed_on = purchase.investment_date + (about?(instrument, LATE) ? 10.days : -3.days)
      return if instrument == @market.local(UNSIGNED)

      if about?(instrument, LATE)
        # Signed on paper, scanned and marked as signed
        DocumentSignoff.create!(entity: @entity, document:, signed_on:, marked_by: @owner)
      else
        document.update_columns(esign_status: "completed", last_status_updated_at: signed_on.to_time)
      end
      return if instrument == @market.local(UNREAD)

      result = DocumentFactConfirm.manual(document:, input_key: "ic_note", user: @owner,
                                          values: { "company" => purchase.portfolio_company_name, "amount_approved" => approved.to_s("F") })
      raise "IC note #{instrument}: #{result.error}" if result.error
    end

    # Is this the company the story calls `short_name`? (It has another name outside India)
    def about?(instrument, short_name) = instrument.start_with?(@market.local(short_name))

    def note_document(purchase, instrument, approved)
      lines = ["Fund: #{purchase.fund.name}", "Company: #{purchase.portfolio_company_name}", "Instrument: #{instrument}",
               "Amount approved: up to #{@market.currency} #{approved.to_i.to_fs(:delimited)}", "Meeting date: #{(purchase.investment_date - 7.days).strftime('%d %b %Y')}",
               "Decision: approved, subject to final documents."]
      with_pdf("Investment Committee Note", lines) do |file|
        Document.create!(entity: @entity, owner: purchase, user: @owner, name: "IC Note — #{instrument}", tag_list: "IC Note", orignal: true, send_email: false, file:)
      end
    end

    # A one-page PDF, open for the length of the block. ASCII only: the built-in Helvetica has no rupee sign
    def with_pdf(title, lines, &)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "#{title.parameterize}.pdf")
        HexaPDF::Composer.create(path, page_size: :A4, margin: 48) do |pdf|
          pdf.style(:base, font: "Helvetica", font_size: 11, line_spacing: 1.5)
          pdf.text(title, font_size: 18)
          lines.each { |line| pdf.text(line) }
        end
        File.open(path, &)
      end
    end

    # ---------- What people have done about it ----------

    def work_the_register
      items = ComplianceRegisterItem.open_items.where(entity: @entity)
      ComplianceMaintenance.escalate_overdue(@entity, @today)
      items.find_by!(check_key: "lpa_ic_amount").update!(assignee: @owner, status: "in_progress")
      breach = items.find_by!(check_key: "lpa_single_company")
      done!(ComplianceRequestSubmit.call(user: @owner, kind: "explanation", target: breach, check_key: breach.check_key,
                                         reason: "Follow-on to protect our stake; advisory committee consent obtained. Falls under the limit after the planned sale.",
                                         payload: { "text" => "Follow-on with advisory committee consent" }), "Explanation")
    end

    # Last quarter's filings for Fund I are done: SEBI's on time with proof, the investors' report late. Fund II's are still open.
    def complete_duties
      packs = @attached.fetch(@funds.first)
      filed = due_by_now(packs[:sebi], "sebi_quarterly_report") if packs[:sebi]
      if filed
        with_pdf("Filing Acknowledgement (demo)", ["Fund: #{@funds.first.name}", "Report: quarterly AIF report, #{filed.period_key}", "Filed on: #{filed.due_on - 2.days}"]) do |proof|
          done!(ComplianceDutyComplete.call(duty: filed, user: @approver, note: "Filed on the SEBI portal", evidence: proof), "SEBI report")
        end
        filed.update_columns(done_on: filed.due_on - 2.days)
      end
      report = due_by_now(packs[:lpa], "lpa_quarterly_lp_report")
      done!(ComplianceDutyComplete.call(duty: report, user: @owner, note: "Sent with the quarterly statements"), "Investor report") if report
    end

    def due_by_now(attachment, key) = ComplianceDuty.not_done.where(fund_compliance_pack: attachment, duty_key: key, due_on: ..@today).order(:due_on).first

    def done!(result, what)
      raise "#{what}: #{result.error}" unless result.success?
    end
  end
end
