# The label / value lines of a record's card, taken from the same grid columns (Configure Grids) its grid row
# shows, so a card never disagrees with the grid. Used by the stakeholder page's Users tab cards
# (InvestorAccessesHelper#investor_user_fields) and KYC tab cards (InvestorKycsHelper#investor_kyc_card_fields).
module GridCardHelper
  # @param record [Draper::Decorator, ApplicationRecord] the record, decorated where its link/badge columns live
  # @param columns [Hash{String=>String}] "Label[; css]" => "attribute[; css]", as RansackTableHeader#columns
  # @param skip [Array<String>] attributes the card already shows elsewhere (its header), not listed again
  # @param icons [Hash{String=>String}] attribute => Tabler icon class; others get a plain dot
  # @return [Array<Array(String, String, Object)>] [label, icon class, value to print]
  def grid_card_fields(record, columns, skip: [], icons: {})
    # Reused only for its Yes/No parsing of Boolean-marked columns
    boolean_parser = RansackTableRow.new(model: record, columns: {})

    columns.filter_map do |label, spec|
      attribute, css_class = spec.split(";").map(&:strip)
      next if skip.include?(attribute)

      # Same read as RansackTableRow: custom fields from json_fields, others as a safe attribute path
      value = if attribute.start_with?("custom_fields.")
                record.json_fields&.dig(attribute.delete_prefix("custom_fields."))
              else
                SafeAttributePath.read(record, attribute, context: "grid column")
              end
      # Nothing to show: leave the line out (false stays, it prints "No"). Badge columns render HTML even when
      # empty (e.g. AML Status before any screening is an empty <span>), so judge strings by their text
      next if value.nil? || (value.is_a?(String) && strip_tags(value).strip.empty?)

      # Labels may carry the header's css ("Completed; text-col"): print only the words
      # kyc-registry-status-filters: a KYC's CKYC / KRA status is a badge on the card, as in the grid
      status_registry = RegistryStatusBadgeComponent::STATUS_KEYS[attribute.delete_prefix("custom_fields.")] if attribute.start_with?("custom_fields.")
      printed = if status_registry
                  render(RegistryStatusBadgeComponent.new(registry: status_registry, status: value))
                else
                  grid_card_field_value(value, css_class, boolean_parser)
                end
      [label.split(";").first.strip, icons.fetch(attribute, "ti-point"), printed]
    end
  end

  private

  # One card value, printed the way RansackTableRow prints the same grid cell
  def grid_card_field_value(value, css_class, boolean_parser)
    # Boolean-marked columns and real true/false print the Yes/No badge
    boolean_column = css_class.to_s.split.include?(GridViewPreference::BOOLEAN_CSS)
    bool = boolean_parser.boolean_value(value) if boolean_column
    return render(DisplayBooleanComponent.new(bool: bool.nil? ? value : bool)) if !bool.nil? || [true, false].include?(value)

    # Dates in the locale's format, money in the page's units; anything else as it is (ERB escapes plain text)
    return l(value) if value.is_a?(Date)
    return money_to_currency(value, params) if value.is_a?(Money)

    value
  end
end
