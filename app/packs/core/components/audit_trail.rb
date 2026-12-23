class AuditTrail < ViewComponent::Base
  def initialize(model, title: nil, css_class: "", state: "show", allow_toggle: true, only_keys: nil, graphical: false)
    super()
    @model = model
    @title = title
    @css_class = css_class
    @state = state
    @allow_toggle = allow_toggle
    @only_keys = only_keys
    @graphical = graphical
  end

  def filtered_changes(audit)
    changes = audit.audited_changes
    # An investor can open their own deal investor, and so its trail: leave out what only the firm may read
    changes = changes.except(*DealInvestor::FIRM_ONLY_FIELDS) if audit.auditable_type == "DealInvestor" && !firm_notes_visible?(audit)
    return changes if @only_keys.blank?

    changes = changes.slice(*@only_keys).deep_dup

    # Thoughtful: Humanize IDs
    changes.each do |k, v|
      next unless k.end_with?("_id") && v.is_a?(Array)

      # Try to find the record and its name
      begin
        model_name = k.chomp("_id").classify
        # Only do this if the model exists
        model = model_name.constantize
        v[0] = model.find_by(id: v[0])&.to_s if v[0]
        v[1] = model.find_by(id: v[1])&.to_s if v[1]
      rescue StandardError
        # Fail gracefully, leave as IDs
      end
    end
    changes
  end

  # A deleted record has no firm to check against, so its notes stay hidden
  def firm_notes_visible?(audit)
    audit.auditable.present? && helpers.policy(audit.auditable).crm?
  end

  def own_and_associated_audits
    @own_and_associated_audits ||= @model.own_and_associated_audits.includes(:associated, :auditable, :user).order(id: :desc)
  end

  # Bounded to this one record's (+ its associated records') history, so it's
  # safe to pivot in full — see AuditFieldHistory for the "why bounded" note.
  def field_history
    @field_history ||= AuditFieldHistory.new(own_and_associated_audits, changes_for: ->(audit) { filtered_changes(audit) })
  end
end
