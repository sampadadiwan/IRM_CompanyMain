require "administrate/base_dashboard"

class UserDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = {
    entity: Field::BelongsTo,
    advisor_entity: Field::BelongsTo.with_options(class_name: "Entity", searchable: false),
    advisor_entity_roles: Field::String,
    id: Field::Number,
    sign_in_count: Field::Number,
    last_sign_in_at: Field::DateTime,
    first_name: Field::String,
    last_name: Field::String,
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
    email: Field::String,
    entity_type: Field::String,
    permissions: ActiveFlagField,
    password: Field::String.with_options(searchable: false),
    password_confirmation: Field::String.with_options(searchable: false),
    phone: Field::String,
    active: Field::BooleanEmoji,
    enable_support: Field::BooleanEmoji,
    whatsapp_enabled: Field::BooleanEmoji,
    two_factor_enabled: Field::BooleanEmoji,
    roles: Field::HasMany,
    curr_role: Field::Select.with_options(collection: ["", "employee", "investor"]),
    regions: Field::String,
    primary_region: Field::Select.with_options(collection: %w[IN US SG])
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    first_name
    last_name
    email
    active
    sign_in_count
    last_sign_in_at
    created_at
    entity
    curr_role
    two_factor_enabled
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    entity
    id
    first_name
    last_name
    created_at
    updated_at
    regions
    primary_region
    email
    phone
    whatsapp_enabled
    two_factor_enabled
    active
    enable_support
    last_sign_in_at
    sign_in_count
    curr_role
    entity_type
    advisor_entity
    advisor_entity_roles
    roles
    permissions
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  #
  # LA2 — the admin form is super-only (UserPolicy#admin_update? / #admin_create?). Editing an
  # existing user never offers entity (S3: a user never moves firm from a form) or password: a
  # password set here signs someone into the account with no Login as allowlist and no
  # support.signed_in_as event. Roles stay on both forms for super users (decided 2026-12-11);
  # User#forbid_bad_role still refuses the super role. Administrate picks FORM_ATTRIBUTES_EDIT
  # for edit / update and FORM_ATTRIBUTES_NEW for new / create.
  FORM_ATTRIBUTES_EDIT = %i[
    first_name
    last_name
    email
    phone
    whatsapp_enabled
    two_factor_enabled
    active
    enable_support
    curr_role
    entity_type
    advisor_entity
    advisor_entity_roles
    roles
    regions
    primary_region
    permissions
  ].freeze

  # LA2 — a new user still needs a firm and a first password (Devise :validatable). Roles picked
  # here are added on top of the default role User#setup_defaults gives for the firm type.
  FORM_ATTRIBUTES_NEW = %i[
    entity
    first_name
    last_name
    email
    password
    password_confirmation
    phone
    whatsapp_enabled
    two_factor_enabled
    active
    enable_support
    curr_role
    entity_type
    advisor_entity
    advisor_entity_roles
    roles
    regions
    primary_region
    permissions
  ].freeze

  # Fallback for any other action Administrate asks about: the narrower edit list
  FORM_ATTRIBUTES = FORM_ATTRIBUTES_EDIT

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an options to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = {}.freeze

  # Overwrite this method to customize how users are displayed
  # across all pages of the admin dashboard.
  #
  def display_resource(user)
    user.name
  end

  def permitted_attributes(action = nil)
    # This is to enable the permissions field to be editable
    super + [{ permissions: [] }] # -- Adding our now removed field to the permitted list
  end
end
