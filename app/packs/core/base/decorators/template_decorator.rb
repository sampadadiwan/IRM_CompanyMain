class TemplateDecorator < ApplicationDecorator
  include CurrencyHelper

  METHODS_START_WITH = %w[compare_ where_ money_ date_format_ date_as_ format_nd_ format_ rupees_ dollars_ list_ indian_words_ words_ sanitized_ address_format_ boolean_custom_field_ sum_amt_ sum_ amt_ doc_exists_ skip_ to_s_].freeze

  # The dates a date_as_ field can show on the document's dates. The date is always the last part of the field name, after the
  # style: date_as_legal_end_date, date_as_d_B_Y_today. A record shows its own date columns instead (date_as_ordinal_due_date).
  DATE_AS_ATTRIBUTES = %w[start_date end_date today].freeze

  # Codes for a custom style, joined by "_" in the field name and by a space in the output:
  # date_as_d_B_Y_today renders "%d %B %Y".
  DATE_AS_DSL_TOKENS = { "d" => "%d", "m" => "%m", "b" => "%b", "B" => "%B", "y" => "%y", "Y" => "%Y" }.freeze

  # Named styles that are a plain strftime pattern. us and global drop the day's leading zero
  # ("July 1, 2026"); ordinal and legal are built in render_date_as_style.
  DATE_AS_NAMED_FORMATS = {
    "us" => "%B %-d, %Y", "global" => "%-d %B %Y", "iso" => "%Y-%m-%d",
    "short" => "%d/%m/%Y", "banking" => "%d-%b-%y", "period" => "%B %Y"
  }.freeze

  # Splits what follows "date_as_" into [date, style], matching the date from the end, the longest name first so a
  # date that ends another (date, due_date) cannot take its place:
  # "legal_end_date" -> ["end_date", "legal"]. No style at all ("today") gives a nil style; an
  # underscore with nothing before it ("_today") gives "", which is not a style. nil when none of the dates ends it.
  def self.split_date_as(remainder, dates = DATE_AS_ATTRIBUTES)
    dates.sort_by { |attr| -attr.length }.each do |attr|
      return [attr, nil] if remainder == attr
      return [attr, remainder.delete_suffix("_#{attr}")] if remainder.end_with?("_#{attr}")
    end
    nil
  end

  # The dates a date_as_ field can show on this object: a record's own date and date-and-time columns (a column its model
  # declares, never a method), otherwise start_date, end_date and today.
  def date_as_names
    return DATE_AS_ATTRIBUTES unless object.is_a?(ActiveRecord::Base)

    object.class.columns_hash.filter_map { |name, column| name if %i[date datetime].include?(column.type) }
  end
  private :date_as_names

  # SECURITY (finding M10): the field segment of a where_/filter template call is interpolated into
  # SQL. Only allow it when it is a real column of the target relation, so a document-template author
  # cannot inject SQL via the method name (e.g. where_1=1)OR(1=1--_eq_x). Returns the column, or nil.
  def self.safe_filter_column(relation, field)
    klass = relation.respond_to?(:klass) ? relation.klass : relation
    cols  = klass.respond_to?(:column_names) ? klass.column_names : []
    return field.to_s if cols.include?(field.to_s)

    Rails.logger.error { "TemplateDecorator: rejected non-column filter field #{field.inspect} for #{klass}" }
    nil
  end

  # SECURITY (finding M27): a template field names a method that is called with no arguments. Only
  # plain reader names qualify: word characters (PAN is a column), optionally ending in "?", and not a persistence verb
  # (destroy, delete, save, update, touch, create, insert, upsert — alone or as the first word, so
  # updated_at / created_at still read). "!" and "=" methods never qualify. Rendering also runs with
  # writes refused (DocumentGeneratorBase#render_read_only), which stops a writing reader this list
  # does not know. Tests M27-1, M27-2, M27-H — features/security/security_review_2026_10_medium.feature
  PLAIN_READER_NAME = /\A[A-Za-z_][A-Za-z0-9_]*\??\z/
  WRITER_NAME = /\A(?:destroy|delete|save|update|touch|create|insert|upsert)(?:_|\z)/

  def self.template_reader!(name)
    name = name.to_s
    # A reader-shaped name that is not a persistence verb: callable
    return name if name.match?(PLAIN_READER_NAME) && !name.match?(WRITER_NAME)

    # Anything else is refused before it is called (M27-2)
    raise ArgumentError, "#{name.inspect} is not a readable template field"
  end

  # Calls a template-named reader on `receiver` (this decorator by default): public methods only, and
  # only names template_reader! accepts. Replaces every `send(attr)` this decorator used to make.
  def template_read(name, receiver = self)
    receiver.public_send(TemplateDecorator.template_reader!(name))
  end

  def add_filter_clause(association, filter_field, filter_value)
    # M27: the association name is a template-supplied reader
    relation = template_read(association, object)
    column = TemplateDecorator.safe_filter_column(relation, filter_field)
    return relation.none unless column

    relation.where("#{column}=?", filter_value.to_s.tr("_", " ").humanize.titleize)
  end

  def custom_fields
    TemplateDecorator.new(object.custom_fields)
  end

  def method_missing(method_name, *args, &)
    # us-spv-investor-onboarding D9 — a US template written with the KYC's PAN field prints its tax ID
    return object.tax_id if method_name == :PAN && object.is_a?(InvestorKyc) && InvestorKyc.us_tax_id?

    # This is used in the template to hide/show sections based on sablon if
    # compare_category_eq_LP:if
    # The the category should be eq to LP for this to be true
    if method_name.to_s.starts_with?("compare_")
      params = method_name.to_s.gsub("compare_", "")
      begin
        if params.include?("_noteq_")
          filter_field, filter_value = params.split("_noteq_")
          return template_read(filter_field)&.parameterize&.underscore != filter_value.downcase
        elsif params.include?("_eq_")
          filter_field, filter_value = params.split("_eq_")
          return template_read(filter_field)&.parameterize&.underscore == filter_value.downcase
        elsif params.include?("_gt_")
          filter_field, filter_value = params.split("_gt_")
          return template_read(filter_field)&.parameterize&.underscore&.> filter_value.downcase
        elsif params.include?("_gteq_")
          filter_field, filter_value = params.split("_gteq_")
          return template_read(filter_field)&.parameterize&.underscore&.>= filter_value.downcase
        elsif params.include?("_lt_")
          filter_field, filter_value = params.split("_lt_")
          return template_read(filter_field)&.parameterize&.underscore&.< filter_value.downcase
        elsif params.include?("_lteq_")
          filter_field, filter_value = params.split("_lteq_")
          return template_read(filter_field)&.parameterize&.underscore&.<= filter_value.downcase
        else
          raise ArgumentError, "Invalid comparison method name: #{method_name}"
        end
      rescue NoMethodError => e
        Rails.logger.error { "Undefined method error in TemplateDecorator for method: #{method_name}  - #{e.message}" }
        return false
      end
    # used in portfolio_company_cumulative_folio_entries when the account entry doesnt exist it doesnt give an error
    elsif method_name.to_s.starts_with?("skip_")
      underlying_method = method_name.to_s.sub(/^skip_/, "")
      begin
        return template_read(underlying_method)
      rescue StandardError => e
        Rails.logger.error { "Undefined method error in TemplateDecorator for method: #{method_name}  - #{e.message}" }
        return ""
      end
    elsif method_name.to_s.starts_with?("to_s_")
      underlying_method = method_name.to_s.sub(/^to_s_/, "")
      return template_read(underlying_method).to_s
    elsif method_name.to_s.starts_with?("where_")
      # This is used in the template to filter a collection based on a field
      # for example where_investor_name_eq_John
      # This will return a collection of objects where the investor_name is equal to John
      params = method_name.to_s.gsub("where_", "")
      filter_field, filter_value = params.split("_eq_")
      # SECURITY (finding M10): only interpolate a validated column name (see safe_filter_column).
      column = TemplateDecorator.safe_filter_column(object, filter_field)
      collection = column ? object.where("#{column}=?", filter_value.to_s.tr("_", " ").humanize) : object.none
      return TemplateDecorator.decorate_collection(collection)

    elsif method_name.to_s.starts_with?("money_")
      # This is used in the template to format a money attribute
      # for example money_investment_amount
      attr_name = method_name.to_s.gsub("money_", "")
      return money_to_currency(template_read(attr_name))

    elsif method_name.to_s.starts_with?("date_format_")
      # This is used in the template to format a date attribute
      # for example date_format_investment_date
      # It will return the date in the format of "dd Month yyyy"
      attr_name = method_name.to_s.gsub("date_format_", "")
      date_val = template_read(attr_name)
      return date_val ? I18n.l(date_val, format: :day_month_year) : nil

    elsif method_name.to_s.starts_with?("date_as_")
      # This is used in the template to show a date in a named or custom style, the date last
      # for example date_as_legal_end_date or date_as_d_B_Y_today. H2-H11, E1-E4; X1 an unknown date is refused here
      attr_name, style = TemplateDecorator.split_date_as(method_name.to_s.delete_prefix("date_as_"), date_as_names)
      raise ArgumentError, "Unrecognized date field in #{method_name}" unless attr_name

      date_val = template_read(attr_name)
      return date_val ? render_date_as_style(date_val, style) : nil

    elsif method_name.to_s.starts_with?("format_nd_")
      # This is used in the template to format a number attribute without decimal places
      # for example format_nd_investment_amount
      # It will return the number with no decimal places and with a comma as a delimiter
      attr_name = method_name.to_s.gsub("format_nd_", "")
      return number_doc_format(template_read(attr_name).to_d, precision: 0, delimiter: ",")

    # if method_name starts_with "sum_amt_" && method name contains and or sub
    # then split the method name by _and_ and _sub_ and call sum on each part
    # and return the difference
    elsif method_name.to_s.starts_with?("sum_amt_") && method_name.match?(/_and_|_sub_/)
      method_name = method_name.to_s.gsub("sum_amt_", "")

      add_parts, sub_parts = method_name.split("_sub_").map { |part| part.split('_and_') }

      Rails.logger.debug ["add #{add_parts}", "sub #{sub_parts}"]

      # if object is an ActiveRecord::Relation, we need to call sum on each part for each object in the relation
      # and return the difference
      if object.is_a?(ActiveRecord::Relation)
        # if relation is empty, return 0.0
        return 0.0 if object.empty?

        add_values = add_parts.map { |attr| sum(attr.to_sym) }
        sub_values = sub_parts&.map { |attr| sum(attr.to_sym) } || []
      else
        # if object is not an ActiveRecord::Relation it is a singular object, we need to call send on each part
        add_values = add_parts.map { |attr| template_read(attr) }
        sub_values = sub_parts&.map { |attr| template_read(attr) } || []
      end

      # Final calculation
      # We determine the subunit to divide by so we can return the result in amount and not cents
      # Necessary as some Currenncies dont have a 100 subunit ie 100 cents make a dollar but for yen the subunit is 1 as they dont have a subunit
      subunit_to_unit = if object.is_a?(ActiveRecord::Relation)
                          template_read(add_parts.first.gsub("_cents", ""), object.first).currency.subunit_to_unit.to_d
                        else
                          template_read(add_parts.first.gsub("_cents", ""), object).currency.subunit_to_unit.to_d
                        end

      # Divide by sububit to return the amount
      return (add_values.sum - sub_values.sum) / subunit_to_unit

    elsif method_name.to_s.starts_with?("sum_amt_")
      attr_name = method_name.to_s.gsub("sum_amt_", "")
      return 0.0 if object.empty?

      # We determine the subunit to divide by so we can return the result in amount and not cents
      # Necessary as some Currenncies dont have a 100 subunit ie 100 cents make a dollar but for yen the subunit is 1 as they dont have a subunit
      subunit_to_unit = if object.is_a?(ActiveRecord::Relation)
                          template_read(attr_name.gsub("_cents", ""), object.first).currency.subunit_to_unit.to_d
                        else
                          template_read(attr_name.gsub("_cents", ""), object).currency.subunit_to_unit.to_d
                        end

      # Divide by sububit to return the amount
      return sum(attr_name.to_sym) / subunit_to_unit

    elsif method_name.to_s.starts_with?("sum_")
      attr_name = method_name.to_s.gsub("sum_", "")
      return 0.0 if object.empty?

      return sum(attr_name.to_sym)

    elsif method_name.to_s.starts_with?("format_")
      # Check if specific precision is requested (e.g., format_2_amount)
      # Regex checks - starts with "format_"
      # then has one or more digits (captured in group 1) - this is the precision
      # then has an underscore _
      # then has one or more of any characters (captured in group 2) - this is the attribute name
      if (match_data = method_name.to_s.match(/^format_(\d+)_(.+)/))
        precision = match_data[1].to_i
        attr_name = match_data[2]
      else
        # Default to precision 2 (e.g., format_amount)
        attr_name = method_name.to_s.delete_prefix("format_")
        precision = 2
      end

      # Return the attribute formatted with the specified number of decimal places
      # using .to_d to handle nil values gracefully (nil becomes 0.0)
      return number_doc_format(template_read(attr_name).to_d, precision: precision, delimiter: ",")

    elsif method_name.to_s.starts_with?("rupees_")
      attr_name = method_name.to_s.gsub("rupees_", "")
      return template_read(attr_name).to_i.rupees.humanize

    elsif method_name.to_s.starts_with?("dollars_")
      attr_name = method_name.to_s.gsub("dollars_", "")
      return template_read(attr_name).to_i.to_words.humanize

    elsif method_name.to_s.starts_with?("list_")
      attr_name = method_name.to_s.gsub("list_", "")
      return template_read(attr_name)&.join("; ")

    elsif method_name.to_s.starts_with?("indian_words_")
      attr_name = method_name.to_s.gsub("indian_words_", "")
      return template_read(attr_name).to_i.rupees.humanize

    elsif method_name.to_s.starts_with?("words_")
      attr_name = method_name.to_s.gsub("words_", "")
      return template_read(attr_name).humanize

    elsif method_name.to_s.starts_with?("sanitized_")
      attr_name = method_name.to_s.gsub("sanitized_", "")
      return template_read(attr_name)&.gsub(/\r?\n/, ' ').to_s
    elsif method_name.to_s.starts_with?("address_format_")
      # This is used in the template to show an address with each word capitalised, the stored text is not changed
      # for example address_format_address or address_format_corr_address
      # "12 MG ROAD, PALI - 306116" is shown as "12 Mg Road, Pali - 306116"; hyphens stay as they are
      attr_name = method_name.to_s.gsub("address_format_", "")
      return template_read(attr_name).to_s.downcase.gsub(/(?<![[:alnum:]'’])[[:alpha:]]/, &:upcase)
    elsif method_name.to_s.starts_with?("boolean_custom_field_")
      attr_name = method_name.to_s.gsub("boolean_custom_field_", "")
      return %w[true yes 1].include? template_read(attr_name, custom_fields).to_s.downcase
    elsif method_name.to_s.starts_with?("doc_exists_")
      doc_name_underscored = method_name.to_s.gsub("doc_exists_", "")
      doc_name_humanized = doc_name_underscored.to_s.tr("_", " ").humanize
      return false unless object.respond_to?(:documents)

      return documents.exists?(name: doc_name_humanized)
    elsif (match_data = method_name.to_s.match(/^div_(\d+)_(.+)/))
      # This is used in the template to divide a number attribute by 10^N
      # for example div_7_committed_amount divides committed_amount by 10,000,000 (1 crore)
      divisor = 10**match_data[1].to_i
      attr_name = match_data[2]
      return template_read(attr_name).to_d / divisor
    elsif (match_data = method_name.to_s.match(/^mult_(\d+)_(.+)/))
      # This is used in the template to multiply a number attribute by 10^N
      # for example mult_2_irr multiplies irr by 100 (a fraction such as 0.12 shown as 12)
      multiplier = 10**match_data[1].to_i
      attr_name = match_data[2]
      return template_read(attr_name).to_d * multiplier
    end
    super
  rescue StandardError => e
    msg = "Error in TemplateDecorator #{method_name}: #{e.message}"
    Rails.logger.error { msg }
    raise msg
  end

  # No style is the same as date_format_. Custom codes are tried before named styles; a stray or doubled
  # underscore leaves an empty code, which is not one ("Y_", "d__B"). ordinal and legal differ only by the
  # comma before the year, so both are built here with the full month name.
  def render_date_as_style(date_val, style)
    return I18n.l(date_val, format: :day_month_year) if style.nil?

    tokens = style.split("_", -1)

    if tokens.any? && tokens.all? { |token| DATE_AS_DSL_TOKENS.key?(token) }
      date_val.strftime(tokens.map { |token| DATE_AS_DSL_TOKENS[token] }.join(" "))
    elsif style == "ordinal"
      "#{ApplicationController.helpers.ordinal(date_val.day)} #{date_val.strftime('%B')} #{date_val.year}"
    elsif style == "legal"
      "#{ApplicationController.helpers.ordinal(date_val.day)} #{date_val.strftime('%B')}, #{date_val.year}"
    elsif DATE_AS_NAMED_FORMATS.key?(style)
      date_val.strftime(DATE_AS_NAMED_FORMATS[style])
    else
      raise ArgumentError, "Unrecognized date style: #{style.presence || '(blank)'}" # X2, X3
    end
  end

  def number_doc_format(number, precision: 2, delimiter: ",")
    if number.positive?
      h.number_with_precision(number, precision: precision, delimiter: delimiter)
    elsif number.negative?
      abs_number = number.abs
      "(#{h.number_with_precision(abs_number, precision: precision, delimiter: delimiter)})"
    else
      "-"
    end
  end

  def respond_to_missing?(method_name, include_private = false)
    METHODS_START_WITH.any? { |prefix| method_name.to_s.starts_with?(prefix) } || super
  end
end
