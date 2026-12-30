class AccessRightsController < ApplicationController
  include AccessRightsHelper

  # The row partials an access-rights list renders (the generic table row, or a
  # deal's). Edit's save redraws the row with the one its list uses; anything
  # else posted falls back to the generic row rather than naming a partial path.
  ROW_PARTIALS = %w[access_right deals/access_rights_row].freeze

  before_action :set_access_right, only: %w[show update destroy edit]

  # GET /access_rights or /access_rights.json
  def index
    if params[:investor_id].present?
      @investor = Investor.find(params[:investor_id])
      @bread_crumbs = { Investors: investors_path, @investor.investor_name => investor_path(@investor), 'Access Rights': nil }
    else
      @bread_crumbs = { 'Access Rights': access_rights_path }
    end

    # Step 1: Apply policy scope
    @access_rights = policy_scope(AccessRight)
    @access_rights = AccessRightSearch.search(@access_rights, params, current_user)
    # Step 2: Apply filters if specific deal or investor access is requested
    @access_rights = filter_params(@access_rights, :owner_type, :owner_id, :user_id, :access_to_investor_id)

    # Step 3: Investor-specific logic
    if params[:investor_id].present?
      # When filtering by investor, apply investor-specific scope
      # This ensures the correct behavior in investor details partial
      investor = Investor.find(params[:investor_id])
      @access_rights = @access_rights.for_investor(investor)
    else
      # Otherwise, include owner-level access rights
      @access_rights = with_owner_access(@access_rights)
    end

    # Step 4: Include soft-deleted records if requested
    @access_rights = @access_rights.with_deleted if params[:with_deleted].present?

    # Step 5: Apply pagination — includes here so filters don't strip the eager load
    @pagy, @access_rights = pagy(@access_rights.includes(:investor, :user))
  end

  # GET /access_rights/1 or /access_rights/1.json
  def show
    authorize @access_right
  end

  # GET /access_rights/new
  def new
    @access_right = AccessRight.new(access_right_params)
    authorize @access_right

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.append('new_access_right', partial: "access_rights/form", locals: { access_right: @access_right, partial_to_use: params[:partial_to_use] })
        ]
      end
      format.html
    end
  end

  # GET /access_rights/1/edit
  def edit
    authorize @access_right
  end

  # POST /access_rights or /access_rights.json
  def create
    @access_rights = initialize_from_params(access_right_params)
    @access_rights.each do |access_right|
      access_right.granted_by = current_user
      # A right on the folder alone grants nothing: Document.for_investor and
      # Folder.for_investor join the child's own access_rights, and only the
      # FolderAccessJob that Folder#access_rights_changed enqueues for cascade=true
      # creates those rows. So folder grants always cascade and the form no longer
      # asks - an unticked box used to leave the stakeholder with a data room they
      # could open and no files inside it.
      access_right.cascade = true if access_right.owner_type == "Folder"
    end
    @access_rights.each(&:save)
    @access_rights = AccessRight.includes(:investor, :owner).where(id: @access_rights.collect(&:id))
    @partial_to_use = params[:partial_to_use] || "access_right"
    respond_to do |format|
      format.turbo_stream { render :create }
      format.html { redirect_to access_right_url(@access_right), notice: "Access right was successfully created." }
      # H32: one request can create several rights; @access_right was never set, so the
      # JSON answer was a 500 after the rows were saved — answer with the rows created
      format.json { render :index, status: :created }
    end
  end

  # PATCH/PUT /access_rights/1 or /access_rights/1.json
  #
  # Edit changes the permissions (create / read / update / destroy) and nothing
  # else. Who has access and to what — owner, user, stakeholder, category, tags —
  # stay as granted: changing those is a new grant. So only permissions are read
  # here, whatever else is posted; before, update took every access_right param,
  # and a hand-made request could re-point a grant at another owner or user
  # after authorize had checked the old one.
  def update
    authorize @access_right

    # Only the four known flags; the form's blank entry (sent so "all off" is a
    # real answer) and anything unknown are dropped
    # Onboard is given and removed only on the fund's Onboarding Partners screen (with its security event): the generic
    # form keeps whatever Onboard bit the grant has and ignores one it posts
    kept_onboard = @access_right.permissions.set?(:onboard)
    @access_right.permissions = permitted_permissions
    @access_right.permissions.set(:onboard) if kept_onboard

    respond_to do |format|
      if @access_right.save
        # From the list's Edit popup (its body frame, AccessRightsHelper#
        # access_right_form_in_popup?): redraw the row in place and close the popup.
        # The standalone /edit page has no row to patch: it redirects (its form
        # targets _top, see access_rights/_edit_form).
        format.turbo_stream do
          if access_right_form_in_popup?
            @partial_to_use = row_partial_param
            render :update
          else
            redirect_to access_right_url(@access_right), notice: "Access right was successfully updated."
          end
        end
        format.html { redirect_to access_right_url(@access_right), notice: "Access right was successfully updated." }
        format.json { render :show, status: :ok, location: @access_right }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @access_right.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /access_rights/1 or /access_rights/1.json
  def destroy
    authorize @access_right
    @access_right.destroy
    redirect_to = params[:back_to] || access_rights_url
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.remove(@access_right)
        ]
      end
      format.html { redirect_to redirect_to, notice: "Access right was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_access_right
    @access_right = AccessRight.includes(:investor, :owner).find(params[:id])
    @bread_crumbs = if @access_right.investor
                      {
                        Investors: investors_path,
                        @access_right.investor.investor_name => investor_path(@access_right.investor),
                        'Access Rights': access_rights_path(investor_id: @access_right.access_to_investor_id),
                        @access_right.owner_type => nil
                      }
                    else
                      { 'Access Rights': access_rights_path, @access_right.owner_type => nil }
                    end
  end

  # The permission flags posted by the Edit form, limited to the ones AccessRight
  # defines (flag :permissions) — strings like "read", blanks dropped
  def permitted_permissions
    # By flag name: pairs is keyed by the label ("Onboard"), so leaving :onboard out by key removed nothing
    known = AccessRight.permissions.pairs.values.map(&:to_s) - ["onboard"]
    Array(params.dig(:access_right, :permissions)).map(&:to_s) & known
  end

  def row_partial_param
    params[:partial_to_use].presence_in(ROW_PARTIALS) || "access_right"
  end

  # Only allow a list of trusted parameters through.
  def access_right_params
    permitted = params.require(:access_right).permit(:owner_id, :owner_type, :access_type, :metadata, :notify, :tag_list,
                                                     :entity_id, :cascade, user_id: [], permissions: [], access_to_category: [], access_to_investor_id: [])
    # Never Onboard, as in #update: a posted one would let an advisor from another firm bring in clients with no
    # Onboarding Partners entry made and no security event
    permitted[:permissions] = permitted_permissions if permitted.key?(:permissions)
    permitted
  end
end
