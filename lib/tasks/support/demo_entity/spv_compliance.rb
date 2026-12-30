class DemoEntity
  # What US law asks around an SPV, for SpvDesk: where members live, their eligibility answers and tax forms (openspec us-spv-investor-onboarding),
  # and the Form D and state filings (us-spv-filings).
  #
  # Both came after the SPVs and their tables arrive by separate migrations, so each part is added only where its tables are; #left_out says what
  # is missing and why. Running the seed again later adds it.
  module SpvCompliance
    include PdfPaper

    # basis, qp: the investor's answers. tax: [form, kind of number]. review: false leaves the answers for the user to accept
    ANSWERS = {
      harbor: { basis: "entity_assets", qp: "entity_investments", tax: %w[w9 EIN] },
      lena: { basis: "income", qp: "none", tax: %w[w9 SSN] },
      cedar: { basis: "all_owners_accredited", qp: "family_company", tax: %w[w9 EIN], look_through: 3 },
      marcus: { basis: "net_worth", qp: "none", tax: %w[w9 SSN], review: false },
      # Retirement money: a fifth of Northstar Robotics SPV, so its ERISA share is near the 25% line
      pinehurst: { basis: "entity_assets", qp: "none", tax: %w[w9 EIN], benefit_plan: true },
      # Signed four years ago, so it has run out
      oliver: { basis: "net_worth", qp: "none", tax: %w[w8ben foreign], years_ago: 4 },
      nadia: { basis: "professional_licence", qp: "individual_investments", tax: %w[w9 SSN] }
      # Juniper Row and Tidewater Angels have answered nothing
    }.freeze
    # What the demo SPVs ask, in place of CapHive's standard words: a statement, and boxes to tick for each SPV. The questions stay as they are
    STATEMENT = <<~TEXT.strip.freeze
      DEMO DATA. Specimen wording, not reviewed by a lawyer.

      Interests in this SPV are not registered under the US Securities Act of 1933. They are offered only to accredited investors, and cannot be freely resold. Read the offering documents before you answer.

      By sending this declaration you confirm that:
      1. your answers are true and complete on the date you send them;
      2. you are investing for your own account, and not to resell;
      3. you will tell the fund manager promptly if any answer changes before the SPV closes.
    TEXT
    CHECKBOXES = [{ "text" => "I have read the offering documents and understand that I may lose all of the money I invest.", "required" => true },
                  { "text" => "I understand that I may not be able to sell or transfer my interest for several years.", "required" => true },
                  { "text" => "I agree to receive tax forms and notices electronically.", "required" => false }].freeze
    # An SEC number has this shape; no filer is number 0
    ACCESSION = "0000000000-26-000001".freeze

    # What this database or site has no place for, in words
    def left_out
      [("members' country and state, and all SEC and state filings: the tables are not in this database yet (openspec/changes/us-spv-*/migrations)" unless places? && filings?),
       ("eligibility answers and tax forms: the tables are not in this database yet" unless eligibility?)].compact
    end

    private

    def places? = %w[country_code us_state_code].all? { |column| InvestorKyc.column_names.include?(column) }

    def eligibility?
      places? && [InvestorEligibilityDeclaration, InvestorTaxForm, SpvAcknowledgement].all?(&:table_exists?) && SpvSetting.column_names.include?("declaration_terms")
    end

    def filings? = SpvFilingAccess.ready?

    def add_eligibility
      @cast.each_value { |member| place(member) } if places?
      return unless eligibility?

      declaration_words([@direct, @converted].compact.map(&:spv_setting))
      ANSWERS.each { |key, answers| eligibility(@cast[key], answers) }
      [@direct, @converted].compact.each { |fund| tick_statements(fund) }
    end

    # The same words on every template and SPV, so one declaration serves both SPVs. Not once anybody has answered: an answer counts only for the
    # words it was given on. Never over words the user has written
    def declaration_words(owners)
      return if !eligibility? || InvestorEligibilityDeclaration.exists?(entity_id: @entity.id)

      words = DeclarationWording::DEFAULT.deep_dup.merge("intro" => STATEMENT, "checkboxes" => CHECKBOXES)
      owners.select { |owner| owner.declaration_terms.nil? }.each { |owner| owner.update!(declaration_terms: words) }
    end

    # Every member who has answered has ticked all the boxes of the SPV. Whoever has ticked or refused some already is left alone
    def tick_statements(fund)
      boxes = SpvDeclarationRule.new(fund.reload).wording.checkboxes
      ANSWERS.each_key do |key|
        kyc, user = @cast[key].values_at(:kyc, :user)
        next if boxes.empty? || SpvAcknowledgement.exists?(fund_id: fund.id, investor_kyc_id: kyc.id) || !fund.capital_commitments.exists?(investor_kyc_id: kyc.id)

        refused = SpvAcknowledgement.answer(fund:, investor_kyc: kyc, user:, checkboxes: boxes, ticked: boxes.map { |box| DeclarationWording.text_digest(box["text"]) })
        raise "Statements of #{fund.name}: #{refused}" if refused
      end
    end

    # The SPV a member answers for: the converted one, else the other. nil when in neither
    def spv_of(kyc)
      [@converted, @direct].compact.find { |fund| fund.capital_commitments.exists?(investor_kyc_id: kyc.id) }
    end

    def add_compliance
      file_with_regulators if places? && filings?
    end

    # Where the member lives. Never over what is there already, nor on a form that was never sent
    def place(member)
      kyc = member[:kyc]
      return if kyc.nil? || kyc.country_code.present? || member[:story][:kyc] == :not_sent

      kyc.country_code, kyc.us_state_code = member[:story][:place]
      kyc.save!(validate: false)
    end

    # ---------- Eligibility answers and tax forms ----------

    def eligibility(member, answers)
      kyc = member[:kyc]
      unless InvestorEligibilityDeclaration.exists?(investor_kyc_id: kyc.id)
        declaration = InvestorEligibilityDeclaration.new(investor_kyc: kyc, fund: spv_of(kyc), declared_by: member[:user], accredited_basis: answers[:basis], qp_basis: answers[:qp],
                                                         benefit_plan: answers[:benefit_plan] || false, look_through_count: answers[:look_through] || 1)
        with_specimen(declaration, "Eligibility evidence", member)
        declaration.review!(decision: "accepted", user: approver) if answers.fetch(:review, true)
      end
      return if InvestorTaxForm.exists?(investor_kyc_id: kyc.id)

      kind, tin_type = answers[:tax]
      form = InvestorTaxForm.new(investor_kyc: kyc, created_by: member[:user], form_kind: kind, tin_type:, signed_on: @today - (answers[:years_ago] || 0).years - 30.days,
                                 treaty_country: (member[:story][:place].first if kind == "w8ben"))
      with_specimen(form, form.kind_label, member)
    end

    # Saves the record with a page that says it is not a real document
    def with_specimen(record, name, member)
      record.entity_id = @entity.id
      with_pdf("SPECIMEN - #{name}", ["Demo data. Not a real document, and not a form of any authority.", "Investor: #{member[:investor].investor_name}"]) do |file|
        record.documents.build(name:, file:, entity_id: @entity.id, user: member[:user], orignal: true, send_email: false)
        record.save!
      end
    end

    # ---------- Form D and state notices ----------

    def file_with_regulators
      added = UsStateRuleSeed.call(execute: true)[:added]
      say("  #{added.size} default state filing rules added, for every firm; none has been checked by a lawyer") if added.any?
      # The commitments are dated on the day of the first sale. Northstar's Form D is filed and its state notices are late; Lakefront's are due soon
      [[@direct, SpvDesk::DIRECT], [@converted, SpvDesk::CONVERTED]].each { |fund, plan| filings_of(fund, @today - plan[:days]) if fund }
      form_d_filed(@converted) if @converted
    end

    def filings_of(fund, sold_on)
      return if fund.reload.first_sale_date

      offering = SpvOffering.for(fund)
      offering.fund = fund
      offering.update!(offering_amount_cents: fund.capital_commitments.sum(:committed_amount_cents))
      result = SpvFirstSale.confirm(fund, user: admin, date: sold_on, reason: NOTE, entered: true)
      raise "First sale of #{fund.name}: #{result.error}" unless result.success?

      say("  #{fund.name}: first sale #{sold_on}, #{SpvFiling.where(fund_id: fund.id).count} filings")
    end

    # Filed on time, with proof. The SEC number is made up and the issuer has none, so nobody asks the SEC about it
    def form_d_filed(fund)
      filing = SpvFiling.open_rows.find_by(fund_id: fund.id, kind: "form_d")
      return if filing.nil? || filing.fund.spv_offering&.cik.present?

      with_pdf("SPECIMEN - Form D receipt", ["Demo data. Nothing was filed with the SEC."]) do |pdf|
        # An upload from a browser arrives in a Tempfile, and is closed as one
        copy = Tempfile.new(["form_d_receipt", ".pdf"], binmode: true)
        IO.copy_stream(pdf, copy)
        copy.rewind
        file = ActionDispatch::Http::UploadedFile.new(tempfile: copy, filename: "form_d_receipt.pdf", type: "application/pdf")
        result = SpvFilingEvidence.call(filing:, user: admin, file:, filed_on: filing.triggered_on + 10, filed_by: "counsel", accession: ACCESSION)
        raise "Form D of #{fund.name}: #{result.error}" unless result.success?
      end
    end

    # ---------- Checks ----------

    def compliance_checks
      checks = []
      if places? && filings?
        checks += [@direct, @converted].compact.map do |fund|
          states = fund.capital_commitments.unscope(:order).joins(:investor_kyc).where(investor_kycs: { country_code: "US" }).distinct.pluck("investor_kycs.us_state_code")
          ["#{fund.name}: a Form D, and a row for each member's state (#{states.sort.join(', ')})",
           SpvFiling.exists?(fund_id: fund.id, kind: "form_d") && (states - SpvFiling.where(fund_id: fund.id, kind: "state_notice").pluck(:state)).empty?]
        end
      end
      if eligibility?
        kycs = ANSWERS.keys.map { |key| @cast[key][:kyc].id }
        checks << ["every member who answered has eligibility answers and a tax form", [InvestorEligibilityDeclaration, InvestorTaxForm].all? { |papers| papers.where(investor_kyc_id: kycs).distinct.count(:investor_kyc_id) == kycs.size }]
      end
      checks
    end
  end
end
