# Builds an empty SPV from a template (design ②): the fund, its SPV facts, the unit class and fee terms, account
# numbering and copies of the source fund's investor document templates. Runs inside the caller's transaction;
# the caller rolls back when the result has errors.
class SpvFactory
  # The source fund's templates investors are served from (Commitment, Call, Statement, Distribution)
  DOCUMENT_TAGS = ["Commitment Template", "Call Template", "SOA Template", "Investor Statement Template", "Distribution Template"].freeze

  Result = Struct.new(:fund, :errors) do
    def success?
      errors.empty?
    end
  end

  # The message of X3 and the preview blocker, or nil when the name is free. Snapshots don't count.
  def self.name_taken_message(entity_id, name)
    normalized = name.to_s.strip.squeeze(" ")
    return nil unless Fund.exists?(entity_id:, name: normalized, snapshot: false)

    "A fund called #{normalized} already exists."
  end

  # The source fund's signatories, who sign for the new SPV too; nil when there are none, or one is not an email address
  def self.fund_signatory_emails(template)
    source = template&.source_fund
    return nil if source.nil? || source.entity_id != template.entity_id

    usable_emails(source.esign_emails)
  end

  # A list saved before addresses were checked would stop the new record from saving
  def self.usable_emails(emails)
    list = emails.to_s.split(",").map(&:strip).compact_blank
    list.join(",") if list.any? && list.all?(URI::MailTo::EMAIL_REGEXP)
  end

  def self.call(template:, name:, currency:, user:, target_company: nil, ein: nil)
    new(template, user).call(name:, currency:, target_company:, ein:)
  end

  def initialize(template, user)
    @template = template
    @user = user
  end

  def call(name:, currency:, target_company:, ein:)
    # X3 — a clear message rather than the model's generic uniqueness error
    taken = self.class.name_taken_message(@template.entity_id, name)
    return Result.new(nil, [taken]) if taken

    fund = build_fund(name, currency)
    return Result.new(fund, fund.errors.full_messages) unless fund.save

    errors = create_setting(fund, target_company, ein) + create_unit_setting(fund)
    errors += copy_documents(fund) if errors.empty?
    Result.new(fund, errors)
  end

  private

  def build_fund(name, currency)
    # entity first, so the new fund gets the firm's feature defaults
    fund = Fund.new(entity_id: @template.entity_id)
    fund.assign_attributes(name:, currency:, vehicle_type: "spv", market: @template.market,
                           unit_types: @template.default_unit_type, folio_id_prefix: @template.folio_id_prefix,
                           esign_emails: self.class.fund_signatory_emails(@template))
    # H2 — investor account numbers are assigned automatically (F-0001, F-0002…)
    fund.features.set(:auto_folio_id)
    fund
  end

  # Template values are copied, never referenced, so a later template edit leaves this SPV alone (E2). The declaration
  # settings too (us-spv-investor-onboarding H20); a database without their columns yet simply has none to copy
  def create_setting(fund, target_company, ein)
    copied = @template.attributes.slice("structure", "formation_state", "exemption", "ic_exemption", "max_investors",
                                        "default_unit_type", "fund_close_name", *SpvDeclarationRules::COLUMNS)
    setting = SpvSetting.new(copied.merge(entity_id: fund.entity_id, fund:, spv_template: @template,
                                          target_company: target_company.presence, ein: ein.presence))
    setting.save ? [] : setting.errors.full_messages
  end

  # H2 — the unit class carries the fee terms, as on any fund
  def create_unit_setting(fund)
    unit = FundUnitSetting.new(entity_id: fund.entity_id, fund:, name: @template.default_unit_type,
                               management_fee: @template.management_fee, setup_fee: @template.setup_fee, carry: @template.carry)
    unit.save ? [] : unit.errors.full_messages
  end

  # H2 / E3 — copies, never shared files: editing the SPV's template leaves the source fund's alone
  def copy_documents(fund)
    source = @template.source_fund
    # Only the firm's own fund, whatever the template says now
    return [] if source.nil? || source.entity_id != fund.entity_id

    source.documents.templates.where(owner_tag: DOCUMENT_TAGS).order(:id).filter_map { |doc| copy_document(doc, fund) }
  end

  # Returns an error message, or nil when copied
  def copy_document(doc, fund)
    copy = doc.dup
    copy.assign_attributes(owner: fund, folder: fund.document_folder, entity_id: fund.entity_id, user: @user,
                           from_template_id: nil, file_data: nil)
    # Signature placeholders travel with the template
    copy.e_signatures = doc.e_signatures.map(&:dup)
    original_name = doc.file&.original_filename
    doc.file.download { |io| copy.file_attacher.assign(io, metadata: { "filename" => original_name }) }
    return nil if copy.save

    "#{doc.name}: #{copy.errors.full_messages.to_sentence}"
  end
end
