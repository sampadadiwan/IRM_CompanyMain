# Delete confirmation on the Administrate admin screens (admin/application/_destroy_modal.html.erb,
# admin_destroy_controller.js). Destroy used to be a bare browser confirm(); the modal now spells out
# what a delete does to this kind of record, worked out from the model rather than written per screen:
# soft or permanent delete, what is deleted with it, what blocks it, and whether it is audited.
module AdminDestroyHelper
  # Options for the trigger button: data attributes the Stimulus controller copies into the modal.
  def admin_destroy_button(resource, label: t("administrate.actions.destroy"), css_class: "btn btn-outline-danger btn-sm")
    facts = admin_destroy_facts(resource.class)
    tag.button(label, type: "button", class: css_class,
                      data: {
                        action: "admin-destroy#open",
                        url: polymorphic_path([namespace, resource]),
                        name: resource_display_name(resource),
                        model: resource.class.model_name.human,
                        soft: facts[:soft],
                        audited: facts[:audited],
                        dependents: facts[:dependents].join(", "),
                        restricts: facts[:restricts].join(", ")
                      })
  end

  private

  # Per class, once per request: index pages call this for every row.
  def admin_destroy_facts(klass)
    @admin_destroy_facts ||= {}
    @admin_destroy_facts[klass] ||= begin
      reflections = klass.reflect_on_all_associations.reject { |a| a.macro == :belongs_to }
      by_dependent = ->(*kinds) { reflections.select { |a| kinds.include?(a.options[:dependent]) }.map { |a| a.name.to_s.humanize.downcase } }
      {
        soft: klass.respond_to?(:paranoid?) && klass.paranoid?,
        audited: klass.respond_to?(:auditing_enabled) && klass.auditing_enabled,
        dependents: by_dependent.call(:destroy, :delete_all, :destroy_async),
        restricts: by_dependent.call(:restrict_with_error, :restrict_with_exception)
      }
    end
  end

  def resource_display_name(resource)
    dashboard = "#{resource.class.name}Dashboard".safe_constantize
    dashboard ? dashboard.new.display_resource(resource) : "##{resource.id}"
  end
end
