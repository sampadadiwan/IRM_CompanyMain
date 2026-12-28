class DemoEntity
  # The papers a lender keeps, so the loan agents have something real to read:
  #   Loan agreement         on every loan lent   Loan > Credit > Read a document (Loan Covenants agent)
  #   Compliance certificate on Tapti             the same popup: it holds the result that is still missing
  #   Term sheet             on the draft loan    Describe in words > choose a term sheet (Loan Setup agent)
  #   Bank statement         on Kaveri            Dues > Read bank statement (Loan Receipts agent)
  #
  # All of them hang on loans, the bank statement too: a fund's own documents can be opened to investors, and these name
  # borrowers who are late. The wording of the terms is the app's own, so a paper never disagrees with the screen.
  class LoanPapers
    include PdfPaper

    AGREEMENT = "Loan Agreement".freeze
    CERTIFICATE = "Compliance Certificate".freeze
    TERM_SHEET = "Term Sheet".freeze
    STATEMENT = "Bank Statement".freeze
    # Promises written in the agreement. Mira's are not recorded in the app, so the agent finds something new
    PROMISES = {
      nila: ["The Borrower shall keep Interest Cover at 2.0 times or more, tested at the end of every quarter.", "The Borrower shall send its audited accounts to the Lender every year."],
      tapti: ["The Borrower shall keep the ratio of Debt to EBITDA at or below 4.0 times, tested at the end of every quarter."],
      mira: ["The Borrower shall keep Interest Cover at 1.75 times or more, tested at the end of every quarter.",
             "The Borrower shall send its audited accounts to the Lender within 120 days of the end of every financial year."]
    }.freeze
    # Tapti's newest quarter: debt and yearly earnings in crores. 25.2 / 6 = 4.2 times, over the limit of 4
    DEBT = "25.2".to_d
    EBITDA = "6".to_d

    # loans: { key => Loan }, lent already; draft: the loan with nothing agreed; tested_on: the test without a result
    def initialize(fund:, loans:, draft:, market:, maker:, today:, tested_on:, covenants: CreditDesk::COVENANTS)
      @fund = fund
      @loans = loans
      @draft = draft
      @market = market
      @maker = maker
      @today = today
      @tested_on = tested_on
      # The story's own certificate and unrecorded promises go with its own figures only
      @standard = covenants.equal?(CreditDesk::COVENANTS)
      @covenants = covenants
    end

    def file_all
      @loans.each { |key, loan| paper(loan, AGREEMENT, agreement(key, loan)) }
      paper(@loans.fetch(:tapti), CERTIFICATE, certificate) if @standard
      paper(@draft, TERM_SHEET, term_sheet)
      statement
    end

    # Everything that must hold, as [what, ok?]. Read with the agents' own readers, but without asking the AI
    def checks
      agreements = Document.where(owner_type: "Loan", owner_id: @loans.values.map(&:id), name: AGREEMENT).to_a
      sheet = document(@loans.fetch(:kaveri), STATEMENT)
      rows = sheet.file.download { |file| LoanStatementReader.call(file.path, extension: ".xlsx") }
      [["every loan lent has its agreement, which the covenant agent can read", agreements.size == @loans.size && agreements.all? { |paper| LoanDocumentPages.readable?(paper) }],
       ["the missing covenant result is in a certificate, and the draft loan has a term sheet", [@standard ? document(@loans.fetch(:tapti), CERTIFICATE) : true, document(@draft, TERM_SHEET)].all?],
       ["the bank statement can be read: #{2 + owing.size} amounts came in", rows.size == 2 + owing.size]]
    end

    private

    def document(loan, name) = Document.find_by(owner: loan, name:)

    def paper(loan, name, lines) = with_pdf(name, lines) { |file| attach(loan, name, file) }

    def attach(loan, name, file)
      Document.create!(entity: loan.entity, owner: loan, user: @maker, name:, tag_list: name, orignal: true, send_email: false, file:)
    end

    # ---------- What each paper says ----------

    def agreement(key, loan)
      ["Lender: #{@fund.name}", "Borrower: #{loan.borrower_name}", "Loan: #{loan.name}", "Terms", *in_words(loan),
       *(["Covenants", *promises(key)] if promises(key).any?), "Made-up document for a demo."]
    end

    def certificate
      period = @tested_on.strftime("%d %B %Y")
      ["To: #{@fund.name}", "From: #{@loans.fetch(:tapti).borrower_name}", "Test date: #{period}", "We certify the following for the twelve months ended #{period}.",
       "Total debt was #{amount(DEBT)}.", "EBITDA was #{amount(EBITDA)}.", "The ratio of Debt to EBITDA was #{(DEBT / EBITDA).round(1).to_s('F')} times.",
       "Signed: Chief Financial Officer. Made-up document for a demo."]
    end

    def term_sheet
      ["Lender: #{@fund.name}", "Borrower: #{@draft.borrower_name}", *in_words(@draft), "An upfront fee of 1% of the loan is paid on the first day.",
       "Late amounts are charged 2% a year more.", "Made-up document for a demo."]
    end

    def in_words(loan) = LoanTermsDescriber.call(loan.latest_version.terms, currency: loan.currency).map { |sentence| ascii(sentence) }

    # "\u20B95,00,00,000.00" as "INR 5,00,00,000.00"
    def ascii(text) = text.gsub("\u20B9", "INR ").encode("US-ASCII", undef: :replace, replace: " ")

    def amount(crores) = "#{@market.currency} #{(crores * @market.unit_cents / 100).to_i.to_fs(:delimited)}"

    # One row for each answer the agent can give: already recorded, pays in full, pays one of several, and not a loan
    def statement
      nila = @loans.fetch(:nila)
      last = nila.loan_receipts.live.order(:received_on).last
      rows = [[last.received_on, "NEFT #{nila.borrower_name.upcase} INTEREST", last.reference, nil, last.cash_cents],
              *owing.each_with_index.map { |(borrower, line, cents), i| [@today - 1, "#{line} #{borrower.upcase}#{i.zero? ? ' BALANCE OF LAST DUES' : ' PART PAYMENT'}", "BNK10020#{i + 1}", nil, cents] },
              [@today - 1, "FACILITY CHARGES", "BNK100203", @market.unit_cents / 1000, nil],
              [@today, "SAVINGS ACCOUNT INTEREST", "BNK100204", nil, @market.unit_cents / 250]]
      Tempfile.create(["bank-statement", ".xlsx"]) do |file|
        file.close
        workbook(rows).serialize(file.path)
        File.open(file.path) { |saved| attach(@loans.fetch(:kaveri), STATEMENT, saved) }
      end
    end

    # As the agreement words them: this story's own, or made from the covenants the loan has
    def promises(key)
      return PROMISES.fetch(key, []) if @standard

      @covenants.select { |plan| plan[:loan] == key }.map { |plan| "#{plan[:name]}: #{plan[:plain_words]}." }
    end

    # The first two borrowers who owe something: one pays all of it, the other only its oldest amount. [borrower, how it was sent, cents]
    def owing
      @owing ||= [:kaveri, :orion, *@loans.keys].uniq.select { |key| @loans.key?(key) && unpaid(key).any? }.first(2).map.with_index do |key, i|
        due = unpaid(key)
        [@loans.fetch(key).borrower_name, i.zero? ? "NEFT" : "RTGS", i.zero? ? due.sum(&:unpaid_cents) : due.first.unpaid_cents]
      end
    end

    def unpaid(key) = @loans.fetch(key).loan_dues.live.unpaid.where(due_on: ..@today).order(:due_on, :id).to_a

    def workbook(rows)
      Axlsx::Package.new.tap do |book|
        book.workbook.add_worksheet(name: "Statement") do |sheet|
          sheet.add_row(%w[Date Narration Reference Debit Credit])
          rows.each { |date, narration, reference, debit, credit| sheet.add_row([date.strftime("%d/%m/%Y"), narration, reference, debit && (debit.to_d / 100).to_f, credit && (credit.to_d / 100).to_f], types: [:string, :string, :string, nil, nil]) }
        end
      end
    end
  end
end
