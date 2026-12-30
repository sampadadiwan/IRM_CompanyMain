class ApplicationController < ActionController::Base
  # A Turbo frame request (a lazy tab, a frame link) only keeps the matching <turbo-frame> from the
  # response, so rendering the full page around it (sidebar, topbar, favourites, notification counts)
  # is wasted work. Give those requests a bare frame layout (layouts/turbo_frame - turbo-rails' own
  # default, which a plain `layout 'modernize'` overrides, plus the flash read). Full pages unchanged.
  # A named method, NOT a proc: Rails compiles every proc layout into the same method name
  # (_layout_from_proc), so a subclass's proc layout (Evergreen::BaseController's
  # `"evergreen_frame" if turbo_frame_request?`) would replace ours, and its nil for a full page
  # would fall through to the stale implied layouts/application.html.erb.
  layout :app_layout
  include Pagy::Backend
  include Pundit::Authorization

  include WithAuthentication
  # After WithAuthentication (needs current_user): holds approves and deletes until a passkey window is open (opt-in per firm)
  include WithPasskeySudo
  include WithFilterParams
  include WithBulkActions
  include WithEmailPreview
  include WithLocale
  include WithSetupCustomFields
  include WithTurboFlash
  include WithFlashMessages
  include ApiPaging
  include UserGuideHelper
  # H4 (OWASP 2026-11): PDF assets load only from our own hosts, never from X-Forwarded-Host
  include WithTrustedPdfHost

  # tasks/_filter_bar (and the list partial around it) renders from several
  # controllers outside the tasks pack — a side letter, an obligation, an event —
  # so its helper is declared here rather than relying on include_all_helpers.
  helper TaskFiltersHelper
  helper FlashAlertsHelper
  # The shared "nothing here" block, used by views in every pack
  helper EmptyStateHelper
  # layouts/_breadcrumbs renders the Quick menu on every page, whatever the controller
  helper QuickCaptureHelper

  # Folder foreign keys the deleted-records list may need to resolve; see
  # #referenced_folders_for.
  FOLDER_REFERENCE_COLUMNS = %w[document_folder_id data_room_folder_id folder_id].freeze

  # One request = one unit of work: per-record reference lookups (validation rules, form types) are
  # read once per action, however many records it saves (UnitOfWorkCache). Prepended so it wraps
  # every other callback.
  prepend_around_action :with_unit_of_work_cache

  before_action :prepare_exception_notifier
  before_action :validate_page_limit
  # M11 (OWASP 2026-11) K6 / D1 — every spreadsheet download, from any of the ~30 controllers that answer xlsx,
  # is recorded as data.exported. An after_action does not run when the action raised, so a refused download
  # (Pundit → deny_access) records nothing (E30).
  after_action :record_security_export, if: -> { request.format.xlsx? }

  # H26 / E32 — "capital_calls#index (xlsx)": what was exported, never the filters' values. Only a 2xx/3xx answer
  # (a file, or the "you will receive an email" redirect).
  def record_security_export
    return unless response.status.between?(200, 399) && current_user

    SecurityEvents.record("data.exported", user: current_user, details: { what: "#{controller_path}##{action_name} (xlsx)" })
  end
  # A callback, never an action
  private :record_security_export

  def validate_page_limit
    return unless params.key?(:per_page)

    per_page = params[:per_page].to_i

    if per_page <= 0
      params[:per_page] = 10
    elsif per_page > 1000
      params[:per_page] = 1000
    end
  end

  # Override current_user to support signed_id access in policies
  def current_user
    return @signed_id_user if @signed_id_user

    super
  end

  def restore_deleted
    model_class = controller_name.classify.constantize
    record = model_class.only_deleted.find(params[:id])
    authorize record, :destroy?

    # Check for associated folders that might also be deleted
    %w[document_folder_id data_room_folder_id].each do |folder_attr|
      if record.respond_to?(folder_attr) && record.send(folder_attr).present?
        folder = Folder.only_deleted.find_by(id: record.send(folder_attr))
        folder&.restore(recursive: true)
      end
    end

    record.restore(recursive: true)
    fix_counter_culture_counts_after_restore(record)
    redirect_to record, notice: "#{model_class.model_name.human} was successfully restored."
  end

  def show_deleted
    authorize controller_name.classify.constantize, :index?
    model_class = controller_name.classify.constantize
    # Some resources get the show_deleted route but their model isn't soft-deletable (no
    # paranoia, so no only_deleted): there is nothing to list - answer 404, not a NoMethodError 500
    return head(:not_found) unless model_class.respond_to?(:only_deleted)

    @q = model_class.only_deleted.ransack(params[:q])
    deleted = policy_scope(@q.result)
    # The filters the list_deleted_documents tool links with (folder incl. subfolders, owner, deleted by/between):
    # only for the models that tool covers, so every other deleted-records screen is unchanged
    deleted = DeletedRecordFilters.apply(deleted, params.slice(*DeletedRecordFilters::PARAMS).permit(*DeletedRecordFilters::PARAMS)) if [Document, Folder].include?(model_class)
    @pagy, @records = pagy(deleted)
    @deletion_users = deletion_users_for(model_class, @records)
    @referenced_folders = referenced_folders_for(@records)

    render "layouts/deleted_index"
  end

  private

  # The `layout :app_layout` above: Turbo frame requests get the bare frame layout, everything else
  # the full app layout. Subclasses with their own layout rule (Evergreen, Events, FundScenarios…)
  # override this entirely, or - when theirs returns nil - fall back to it.
  def app_layout
    # layouts/turbo_frame = turbo-rails' frame layout + the flash read modernize's _alerts did (see the file)
    turbo_frame_request? ? "turbo_frame" : "modernize"
  end

  def with_unit_of_work_cache(&)
    UnitOfWorkCache.around(&)
  end

  # Folders referenced by the rows on this page, resolved in one query. The
  # Actions cell has to decide between "Restore", "Restore Record & Folder" and
  # "Restore Folder & All Docs", which it used to do with a `Folder.find_by` per
  # row — ~22 queries for a page of 20 deleted Documents.
  #
  # with_deleted rather than only_deleted: the cell needs to tell "no such folder"
  # apart from "folder exists and is deleted", so it checks `deleted?` on the hit.
  def referenced_folders_for(records)
    ids = records.flat_map do |record|
      FOLDER_REFERENCE_COLUMNS.filter_map { |column| record.send(column) if record.respond_to?(column) }
    end.uniq
    return {} if ids.empty?

    Folder.with_deleted.where(id: ids).index_by(&:id)
  rescue StandardError => e
    Rails.logger.warn("[show_deleted] could not preload folders: #{e.message}")
    {}
  end

  # Who deleted each row on the current page, for the "Deleted By" column: DeletionAudit, the same
  # one bounded `audits` query the list_deleted_documents tool (MCP + Jarvis) answers from.
  # Rows with no recorded user are absent, and the view prints "System" for them.
  def deletion_users_for(model_class, records)
    DeletionAudit.user_map(model_class, records.map(&:id))
  end

  # counter_culture's before_restore hook already applies a +1 delta to each
  # counter as restore(recursive: true) cascades — that part works. What it
  # can't fix is a count that had already drifted before this record was
  # deleted (e.g. from a bulk update_all/import that bypassed callbacks), so
  # re-derive the true count here for the restored record and its immediate
  # dependent: :destroy children, scoped by foreign key to avoid a full-table
  # recount on the large tables (account_entries, capital_remittance_payments, ...).
  def fix_counter_culture_counts_after_restore(record)
    model_class = record.class
    model_class.counter_culture_fix_counts(where: { model_class.primary_key => record.id }) if model_class.after_commit_counter_cache.any?

    model_class.reflect_on_all_associations.each do |assoc|
      next unless assoc.options[:dependent] == :destroy

      begin
        klass = assoc.klass
        next unless klass.after_commit_counter_cache.any?

        klass.counter_culture_fix_counts(where: { assoc.foreign_key => record.id })
      rescue StandardError => e
        Rails.logger.warn("[restore_deleted] counter_culture_fix_counts failed for #{klass || assoc.name}##{record.id}: #{e.message}")
      end
    end
  rescue StandardError => e
    Rails.logger.warn("[restore_deleted] counter_culture_fix_counts failed for #{record.class}##{record.id}: #{e.message}")
  end

  def rss_kb
    # RSS in KB for current process
    `ps -o rss= -p #{Process.pid}`.to_i
  end

  def log_memory_delta
    before = rss_kb
    yield
  ensure
    after = rss_kb
    delta_mb = (after - before) / 1024.0
    Rails.logger.info("[mem] #{request.request_method} #{request.fullpath} pid=#{Process.pid} ΔRSS=#{delta_mb.round(1)}MB (#{before / 1024}→#{after / 1024}MB)")
  end

  # Finds a record and user from a signed ID and sets up the session for guest access.
  # This is used for public/shared links where a user might not be logged in.
  #
  # @param signed_id [String] The signed ID containing record and user information.
  # @return [void] Sets instance variables @[model_name] and @signed_id_user if successful.
  #
  # @example
  #   find_by_signed_id_for_user(params[:signed_id])
  #   # Sets @kpi_report and @signed_id_user if the signed ID is for a KpiReport.

  # Resolves the ordered list of named dashboards and the active dashboard name for a given
  # dashboard_type. User preferences can override alphabetical order and the default selection.
  #
  # Returns [dashboard_names, name] where:
  #   dashboard_names - ordered array of distinct dashboard names for the dropdown
  #   name            - the active dashboard name (from params, then preference, then "Default")
  def resolve_dashboard(dashboard_type, requested_name)
    raw_names = DashboardWidget.enabled
                               .where(dashboard_name: dashboard_type, entity_id: current_user.entity_id)
                               .distinct.pluck(:name)

    sequence = current_user.dashboard_sequence(dashboard_type)
    ordered = if sequence.any?
                (sequence & raw_names) + (raw_names - sequence).sort
              else
                raw_names.sort
              end

    name = requested_name || sequence.first || "Default"
    [ordered, name]
  end

  # rubocop:disable-next Rails/DynamicFindBy
  def find_by_signed_id_for_user(signed_id)
    return if signed_id.blank?

    record, user = ApplicationRecord.find_by_signed_id_for_user(signed_id)
    return unless record && user

    # Mark the user as having signed ID access for policy authorization.
    # This allows Pundit policies to check if access was granted via a shared link.
    user.define_singleton_method(:signed_id_access?) { true }
    # L1 / L6: the page's direct uploads and live-update socket are open to this user for
    # UploadAccess::UPLOAD_WINDOW from now, without signing in
    UploadAccess.remember_signed_id_user(session, user)

    # An advisor opening a client's KYC link works as that client from here on (H1, H3)
    switch_advisor_into_link_investor(record, user) if record.is_a?(InvestorKyc)

    # Dynamically set the instance variable based on the record's base class name.
    # Using base_class handles STI subclasses (e.g., IndividualKyc → @investor_kyc).
    instance_variable_set("@#{record.class.base_class.name.underscore}", record)
    @signed_id_user = user
  end

  # The page for a refused "Fill in KYC" / "Fill KPI Report" link. It says why: the reader's access is
  # switched off (the same link works again once it is back on), or the link itself is expired or altered.
  #
  # @param access_off [Boolean] from ApplicationRecord.shared_link_access_off?
  # @param record_label [String] what the link opens, as the reader knows it ("KYC", "KPI report")
  def render_shared_link_refused(access_off:, record_label:)
    if access_off
      render_link_refused(heading: "Your access to this #{record_label} is switched off",
                          what_to_do: "Please contact your fund manager.",
                          hint: "Once they switch your access back on, this same link will work again.",
                          icon: "ti-lock", colour: "info", status: :gone)
    else
      render_link_refused(what_to_do: "Please contact your fund manager to request a new invitation link.", status: :gone)
    end
  end

  # The one page for every emailed link that is refused. The defaults are for an expired or altered link; the
  # caller says who to contact.
  def render_link_refused(what_to_do:, status:, heading: "This link has expired or is invalid",
                          hint: "If you copied the link, check that the whole link was copied.",
                          icon: "ti-link-off", colour: "danger")
    # formats: a link step can be a Turbo Stream or JSON request, and this page is HTML only
    render "shared/link_refused", formats: [:html], layout: false, status:,
                                  locals: { heading:, what_to_do:, hint:, icon:, colour: }
  end

  # A KYC link for investor B, opened by an advisor who is switched into another client (or is at home):
  # switch them into B, exactly as picking B in the persona dropdown does (their own firm's KYC: back to
  # Self). The persona is saved on the user, not the session, so without this the link's pages ran as the
  # other persona whether signed in or not, and the KYC page after Submit refused them ("switch your
  # persona to B").
  # Scenarios H1, H2, H3, H4, H6 — features/kyc/kyc_link_advisor_switch.feature
  def switch_advisor_into_link_investor(investor_kyc, user)
    # Only an advisor who is not already in the KYC's investor entity (H2: already there, nothing to do)
    investor_entity_id = investor_kyc.investor&.investor_entity_id
    return unless investor_entity_id && user.entity_id != investor_entity_id && user.has_cached_role?(:investor_advisor)

    # H4 — their own firm's KYC while switched into a client: back to Self, as the dropdown's Self does
    # (InvestorAdvisorsController#switch without an id). There is no grant on one's own firm to switch into.
    if investor_entity_id == user.advisor_entity_id
      ActiveRecord::Base.connected_to(role: :writing) { InvestorAdvisor.revert(user, nil) }
      flash.now[:notice] = "You are now working as Self."
      return
    end

    # Their grant on that investor, from the same set the persona dropdown offers (active entities only),
    # passing the dropdown's own check. No grant, no switch.
    grant = InvestorAdvisor.joins(:entity).where(entities: { active: true })
                           .find_by(user_id: user.id, entity_id: investor_entity_id)
    return unless grant && InvestorAdvisorPolicy.new(user, grant).switch?

    # The link is a GET, served from the reading role where writes are refused (multi_db.rb), as in
    # UsersController#no_password_login
    ActiveRecord::Base.connected_to(role: :writing) { grant.switch(user) }
    flash.now[:notice] = "You are now working as the advisor for #{grant.entity.name}."
  rescue ActiveRecord::ActiveRecordError => e
    # A switch that fails (the grant removed a moment ago, a lock wait timed out) must not break the email link:
    # switch/revert roll back in one transaction, so reload the user as saved and carry on in that persona, as the
    # link behaved before this switch existed
    Rails.logger.error("[KYC link] advisor switch failed for user #{user.id}, KYC #{investor_kyc.id}: #{e.class}: #{e.message}")
    user.reload
  end
end
