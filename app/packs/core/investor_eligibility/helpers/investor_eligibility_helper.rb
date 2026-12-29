module InvestorEligibilityHelper
  # status => [theme colour, icon, words]
  ELIGIBILITY_BADGES = {
    "eligible" => %w[success ti-circle-check Eligible],
    "needs_review" => ["info", "ti-clock", "Needs review"],
    "blocked" => %w[danger ti-ban Blocked]
  }.freeze
  LIMIT_BADGES = { "near" => ["warning", "Near limit"], "over" => ["danger", "Over limit"] }.freeze

  def eligibility_badge(status)
    colour, icon, label = ELIGIBILITY_BADGES.fetch(status.to_s)
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour}") { tag.i(class: "ti #{icon} me-1") + label }
  end

  def limit_badge(level)
    colour, label = LIMIT_BADGES[level]
    tag.span(label, class: "badge bg-#{colour}-subtle text-#{colour}") if colour
  end

  # "Income" for income: tables show the fixed meaning, with the words the investor chose on hover
  def accredited_basis_cell(declaration)
    return if declaration.nil?

    tag.span(t("investor_eligibility.accredited_basis_short.#{declaration.accredited_basis}"), title: declaration.accredited_text,
                                                                                               data: { bs_toggle: "tooltip" })
  end

  # The ⓘ beside a question, when it has help
  def declaration_help(question)
    tag.i(class: "ti ti-info-circle text-muted", title: question["help"], data: { bs_toggle: "tooltip" }) if question["help"].present?
  end

  # What a choice does, from its meaning alone: shown beside its words in the editor
  # @return [ActiveSupport::SafeBuffer] a badge
  def choice_effect(list, meaning)
    colour, icon, label = if meaning != DeclarationWording::NONE then ["success", "ti-circle-check", "May pass"]
                          elsif list == "qp" then ["danger", "ti-ban", "Blocks in a 3(c)(7) SPV"]
                          else
                            %w[danger ti-ban Blocks]
                          end
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour}") { tag.i(class: "ti #{icon} me-1") + label }
  end

  # [["Income (may pass)", "income"], …] for the meaning of an added choice
  def choice_meaning_options(list)
    DeclarationWording::LISTS[list].map { |meaning| ["#{choice_meaning(list, meaning)} (#{meaning == DeclarationWording::NONE ? 'blocks' : 'may pass'})", meaning] }
  end

  def choice_meaning(list, meaning)
    t("investor_eligibility.#{list == 'qp' ? 'qp_basis_short' : 'accredited_basis_short'}.#{meaning}")
  end

  # "Standard wording, 12 months, 2 statements to tick": the settings of an SPV in one line
  def declaration_terms_summary(owner)
    wording = owner.declaration_wording
    [wording.standard? ? "CapHive's standard wording" : "Your own wording", "valid #{pluralize(owner.declaration_valid_months, 'month')}",
     owner.declaration_reuse ? "takes a declaration already on file" : "needs its own declaration",
     "#{pluralize(wording.checkboxes.size, 'statement')} to tick"].join(", ")
  end

  # What the investor does next in one SPV. The fund's own checks are not named to them
  def spv_next_step(result)
    steps = []
    steps << "Complete a declaration" if result.declaration_due?
    steps << "Tick #{pluralize(result.statements_due.size, 'required statement')}" if result.statements_due.any?
    return steps.join(", then ") if steps.any?
    return "Nothing: the fund is reviewing the declaration" if result.declaration&.pending_review?

    result.eligible? ? "Nothing: ready to sign" : "Nothing: the fund is finishing its checks"
  end

  # The one thing to do next about a member, for the fund: E8, E15 are recorded on the KYC page
  def eligibility_next_step(result)
    case result.status
    when :needs_review then result.declaration&.pending_review? ? "Accept or reject the declaration" : "Record the AML result on the KYC"
    when :blocked then blocked_next_step(result)
    else result.warnings.any? ? "Optional: clear the warnings" : "Nothing"
    end
  end

  # H19 — only the investor can tick the statements
  def blocked_next_step(result)
    return "Ask the investor for a new declaration, or record one" if result.statements_due.empty?

    result.declaration_due? ? "Ask the investor for a new declaration and to tick the statements" : "Ask the investor to tick the statements on their KYC page"
  end
end
