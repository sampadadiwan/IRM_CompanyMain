# Form builder for the Administrate admin screens (admin/application/_form.html.erb).
#
# Administrate's field partials - the gem's own and ours in app/packs/core/base/views/fields - call
# f.text_field / f.select / f.check_box without a class. They used to be styled by Administrate's
# stylesheet; that is no longer loaded (the admin screens use the app's look only), so this builder
# adds the Bootstrap input class each helper needs instead of overriding every field partial.
# A class the partial passes itself is kept; the Bootstrap one is added alongside it.
#
# Inherits LocaleDateFormBuilder (the app-wide default builder) so date fields keep the
# locale-formatted input.
class AdminFormBuilder < LocaleDateFormBuilder
  CONTROL_FIELDS = %i[
    text_field email_field number_field password_field url_field telephone_field search_field
    datetime_field datetime_local_field time_field month_field week_field file_field text_area
  ].freeze

  CONTROL_FIELDS.each do |helper|
    define_method(helper) do |method, options = {}|
      super(method, with_css_class(options, "form-control"))
    end
  end

  # .select2: the app's select2 handler (custom/select2_handler.js) converts these on every Turbo load,
  # as it does for the app's own forms.
  def select(method, choices = nil, options = {}, html_options = {}, &)
    super(method, choices, options, with_css_class(html_options, "form-select", "select2"), &)
  end

  def collection_select(method, collection, value_method, text_method, options = {}, html_options = {})
    super(method, collection, value_method, text_method, options, with_css_class(html_options, "form-select", "select2"))
  end

  def check_box(method, options = {}, checked_value = "1", unchecked_value = "0")
    super(method, with_css_class(options, "form-check-input"), checked_value, unchecked_value)
  end

  private

  def with_css_class(options, *css_classes)
    options = (options || {}).dup
    classes = Array(options[:class]).flat_map { |c| c.to_s.split }
    options[:class] = (classes | css_classes).join(" ")
    options
  end
end
