class DemoEntity
  # The Word templates of the firm's funds: a contribution agreement, two drawdown notices and investor statements.
  # Why: without them "Generate" on a fund, call or folio has nothing to work from.
  #
  # The files (demo_entity/templates) came from CapHive's own demo fund. Names of firms, people, places and mailboxes were taken
  # out, also from the files' properties: the fund, the firm, its email and the currency are merge fields, so one file fits every
  # fund and every CURR. Keep it that way when you replace a file. Nothing is generated here.
  class TemplateDesk
    FOLDER = File.expand_path("templates", __dir__)

    # [name, file, tag the generators look for, only for a verified KYC?] — the last as it is on the fund they came from
    TEMPLATES = [
      ["Contribution Agreement", "commitment_agreement.docx", "Commitment Template", true],
      ["Drawdown Notice", "drawdown_notice.docx", "Call Template", false],
      ["ILPA Drawdown Notice", "ilpa_drawdown_notice.docx", "Call Template", true]
    ].freeze
    # Their figures come from StatementFormulas, at each quarter close
    STATEMENTS = [
      ["PCAP Statement", "pcap_statement.docx", "Investor Statement Template", true],
      ["ILPA Statement", "ilpa_statement.docx", "Investor Statement Template", false]
    ].freeze
    # The open-ended fund has no quarter close: its statement is about units, and the app has a sample of it
    OPEN_FUND_STATEMENTS = [
      ["Statement of Account", Rails.public_path.join("sample_uploads/Evergreen Statement Template.docx").to_s, "Investor Statement Template", true]
    ].freeze

    # open_fund: nil when the firm has none
    def initialize(entity:, funds:, open_fund:, user:, say:)
      @entity = entity
      # fund => its templates
      @plan = funds.index_with { [*TEMPLATES, *STATEMENTS] }
      @plan[open_fund] = [*TEMPLATES, *OPEN_FUND_STATEMENTS] if open_fund
      @user = user
      @say = say
    end

    def run
      @plan.each { |fund, templates| templates.each { |template| attach(fund, *template) } }
      @say.call("  #{@plan.values.sum(&:size)} document templates on #{@plan.size} funds")
      self
    end

    # [what, ok?], for DemoEntity#checks
    def checks
      [["every fund has its document templates", @plan.all? do |fund, templates|
        fund.documents.templates.pluck(:name, :owner_tag).sort == templates.map { |name, _file, tag, _verified| [name, tag] }.sort
      end]]
    end

    private

    # Saved the way an upload is, so the app's own Template Check refuses a file it could not fill in
    def attach(fund, name, file, tag, verified)
      File.open(File.expand_path(file, FOLDER), "rb") do |io|
        Document.create!(entity: @entity, owner: fund, user: @user, name:, owner_tag: tag, template: true, orignal: true, send_email: false,
                         require_kyc_verified: verified, folder: fund.document_folder, file: io)
      end
    end
  end
end
