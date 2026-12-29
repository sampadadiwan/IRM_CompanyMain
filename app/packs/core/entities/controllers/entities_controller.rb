class EntitiesController < ApplicationController
  before_action :set_entity, only: %w[show update destroy edit kpi_reminder db_dump deactivate]
  after_action :verify_authorized, except: %i[dashboard search index investor_entities delete_attachment]

  # GET /entities or /entities.json
  def index
    @bread_crumbs = { Entities: entities_path }
    @entities = policy_scope(Entity)
    render "index", locals: { vc_view: false }
  end

  def dashboard
    @dashboard = current_user.custom_dashboard
    redirect_to @dashboard if @dashboard.present?
  end

  def investor_entities
    @entities = Entity.for_investor(current_user)
    render "index", locals: { vc_view: true }
  end

  # L12 — the stakeholder-name autocomplete. It listed every firm in the system to any signed-in user;
  # now it is for employees (EntityPolicy#search?) and names only firms already linked to the user's
  # firm as stakeholders. Tests L12-7, L12-H7 — features/security/security_review_2026_10_low.feature
  def search
    authorize Entity, :search?
    query = params[:query].presence || params[:term]
    # A blank search lists nothing (the view iterates @entities, which stayed nil and raised)
    @entities = []
    if query.present?
      query += "*"
      # The firms this user's firm has as stakeholders (deduplicated in SQL)
      linked_ids = Investor.where(entity_id: current_user.entity_id).where.not(investor_entity_id: nil)
                           .unscope(:order).distinct.pluck(:investor_entity_id)
      hits = if linked_ids.empty?
               []
             else
               # Searched among those firms only, and re-checked against them in case the index lags
               EntityIndex.filter(ids: { values: linked_ids })
                          .query(simple_query_string: { fields: %i[name entity_type category], query:, default_operator: 'and' })
                          .objects
             end
      @entities = hits.compact.select { |entity| linked_ids.include?(entity.id) }
    end

    render "index", locals: { vc_view: true }
  end

  # GET /entities/:id/investor_view: a leftover route + template with no action and no links; the template
  # rendered with no data and raised (500). Answer 404 until it is wired up or removed.
  def investor_view
    skip_authorization
    head :not_found
  end

  # GET /entities/1 or /entities/1.json
  def show
    @bread_crumbs = { Entities: entities_path, "#{@entity.name}": entity_path(@entity) }
  end

  # GET /entities/new
  def new
    @bread_crumbs = { Entities: entities_path, New: nil }
  end

  # GET /entities/1/edit
  def edit
    @bread_crumbs = { Entities: entities_path, "#{@entity.name}": entity_path(@entity), Edit: nil }
  end

  # POST /entities or /entities.json
  def create
    @entity = Entity.new(entity_params)
    @entity.created_by = current_user.id
    authorize @entity

    respond_to do |format|
      if @entity.save
        format.html { redirect_to entity_url(@entity), notice: "Entity was successfully created." }
        format.json { render :show, status: :created, location: @entity }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @entity.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /entities/1 or /entities/1.json
  def update
    respond_to do |format|
      if @entity.update(entity_params)
        format.html { redirect_to entity_url(@entity), notice: "Entity was successfully updated." }
        format.json { render :show, status: :ok, location: @entity }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @entity.errors, status: :unprocessable_entity }
      end
    end
  end

  def merge
    if request.get? || request.head?
      authorize Entity, :merge?
      render "merge"
    else
      defunct_entity = Entity.find(params[:old_entity_id])
      authorize defunct_entity, :merge?

      retained_entity = Entity.find(params[:new_entity_id])
      authorize retained_entity, :merge?

      Entity.merge_investor_entity(defunct_entity, retained_entity)
      redirect_to entity_url(retained_entity), notice: "Entity Merge Completed"
    end
  end

  # DELETE /entities/1 or /entities/1.json
  def destroy
    @entity.destroy

    respond_to do |format|
      format.html { redirect_to entities_url, notice: "Entity was successfully deleted." }
      format.json { head :no_content }
    end
  end

  def kpi_reminder
    EntityMailer.with(entity_id: @entity.id, requesting_entity_id: current_user.entity_id).kpi_reminder.deliver_later
    redirect_path = request.referer || kpi_reports_path
    redirect_to redirect_path, notice: "Reminder sent"
  end

  # PATCH /entities/1/deactivate
  # Support-only off-boarding switch. Flipping `active` is all this does — Entity#cascade_deactivation
  # takes it from there and revokes employee logins and investor access in the background.
  def deactivate
    # The modal's confirmation checkbox is re-checked here: it is the only acknowledgement of a
    # cascade that cannot be undone from the UI, so a stray or replayed PATCH must not perform it.
    unless params[:confirm_deactivate] == "1"
      return redirect_to entity_path(@entity), status: :see_other,
                                               alert: "Deactivation not confirmed. Please tick the confirmation box."
    end

    # Passed through to EntityDeactivationJob so the cascade can alert whoever triggered it.
    @entity.deactivated_by_id = current_user.id

    # update_attribute rather than update: validations on grandfathered entities (e.g. the
    # "FI code is required to enable CKYC" rule) must not block off-boarding the very clients
    # this button exists for. after_commit — and so the cascade — still fires.
    if @entity.update_attribute(:active, false)
      # M11 A6 / E22 — one event for the firm: EntityDeactivationJob flips the users with update_all, so no
      # per-user account.deactivated rows follow
      SecurityEvents.record("firm.deactivated", entity_id: @entity.id, details: { name: @entity.name })
      redirect_to entity_path(@entity), status: :see_other,
                                        notice: "#{@entity.name} has been deactivated. Employee logins and investor access are being revoked."
    else
      redirect_to entity_path(@entity), status: :see_other,
                                        alert: "Could not deactivate #{@entity.name}. Please try again or contact engineering."
    end
  end

  def db_dump
    # Trigger an adhoc DB dump. The job will still respect frequency settings
    # (e.g., skip if a daily dump was already taken) unless forced otherwise.
    EntityDbDumpJob.perform_later(entity_id: @entity.id, user_id: current_user.id, adhoc: true)
    # M11 D3 / E31 — a whole-firm data dump is an export of that firm's data
    SecurityEvents.record("data.exported", entity_id: @entity.id, details: { what: "entity_db_dump", name: @entity.name })
    redirect_to entity_path(@entity), notice: "Database dump generation started. You will be notified when it is ready."
  end

  # Special method to delete attachments for any model
  def delete_attachment
    attachment = ActiveStorage::Attachment.where(id: params[:attachment_id]).first
    record = attachment.record
    if policy(record).update?
      attachment.purge_later
      redirect_to record, notice: "Attachment Deleted"
    else
      redirect_to record, notice: "Attachment Deletion Failed: Access Denied"
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_entity
    @entity = Entity.find(params[:id])
    authorize @entity
  end

  # Only allow a list of trusted parameters through.
  def entity_params
    # E: the policy lists the fields this user may send (only support may send permissions)
    params.require(:entity).permit(policy(Entity).permitted_attributes)
  end
end
