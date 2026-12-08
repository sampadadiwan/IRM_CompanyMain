class FoldersController < ApplicationController
  include HasWorkflowable

  before_action :set_folder, only: %i[show edit update destroy download generate_report]
  before_action :set_workflowable, only: [:show]  # runs after set_folder so @folder is available
  after_action :verify_authorized, except: %i[index data_rooms]

  # GET /folders or /folders.json
  def index
    @bread_crumbs = { Folders: folders_path }
    # Search (q[full_path_cont]) and column sorts (q[s]) come through Ransack, like the notes list.
    # The full path holds the folder's name and its parent's path, so one search covers all three columns.
    @q = Folder.ransack(params[:q])
    # Default order: full path, so each subfolder sits under its parent
    @q.sorts = "full_path asc" if @q.sorts.empty?
    # No includes(:parent): ancestry's #parent ignores the association cache (and there is no parent_id column)
    @folders = policy_scope(@q.result)
    @folders = @folders.not_system if params[:all].blank?
    # The page pages on the server; the JSON list stays whole, as before, for anything that reads it
    @pagy, @folders = folders_page(@folders) if request.format.html?
    # Load the rows once and give each its parent from one query (the row partial and FolderPolicy read it)
    Folder.preload_parents(@folders.load)
  end

  # Returns a list of data_rooms for the current user
  def data_rooms; end

  # GET /folders/1 or /folders/1.json
  def show
    @bread_crumbs = { Folders: folders_path, "#{@folder.name}": folder_path(@folder) }
  end

  # GET /folders/new
  def new
    @bread_crumbs = { Folders: folders_path, New: nil }
    @folder = Folder.new(folder_params)
    authorize @folder
  end

  def download
    DocumentDownloadJob.perform_later(@folder.id, current_user.id)
    # M11 D2 / H27 — a whole folder's documents
    SecurityEvents.record("data.exported", user: current_user, entity_id: @folder.entity_id,
                                           details: { what: "folders#download", name: @folder.name })
    UserAlert.new(
      user: current_user,
      message: "You will be sent a download link for the documents in a few minutes.",
      level: "info"
    ).broadcast
    head :ok
  end

  def generate_report
    if request.post?
      report_template_name = params[:report_template_name]
      if report_template_name.present?
        FolderLlmReportJob.perform_later(@folder.id, current_user.id, report_template_name:)
        redirect_to @folder.owner, notice: "Report generation has been started. You will be notified when it is ready."
      else
        redirect_to request.referer, alert: "Report Template is required"
      end
    else
      render "generate_report"
    end
  end

  # GET /folders/1/edit
  def edit
    @bread_crumbs = { Folders: folders_path, "#{@folder.name}": folder_path(@folder), Edit: nil }
  end

  # POST /folders or /folders.json
  def create
    @folder = Folder.new(folder_params)
    @folder.entity_id = @folder.parent.entity_id
    authorize @folder

    # Strip workflow_template_id on create just as update does — any entity member
    # can POST folder[workflow_template_id] so we must enforce the permission here too
    @folder.workflow_template_id = nil if folder_params.key?(:workflow_template_id) && !policy(@folder).assign_workflow?

    setup_doc_user(@folder)

    respond_to do |format|
      if @folder.save
        format.html { redirect_to folder_url(@folder), notice: "Folder was successfully created." }
        format.json { render :show, status: :created, location: @folder }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @folder.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /folders/1 or /folders/1.json
  def update
    setup_doc_user(@folder)
    # Strip workflow_template_id if the user lacks assign_workflow? permission
    safe_params = folder_params
    if safe_params.key?(:workflow_template_id) && !policy(@folder).assign_workflow?
      safe_params = safe_params.except(:workflow_template_id)
    end
    # Changed: Strip nda_inheritance_mode from params for non-Data-Room folders.
    # Why: NDA inheritance only applies to Data Room folders. Without this guard, a crafted
    # PATCH could set nda_inheritance_mode on a regular folder, which has no meaning.
    safe_params = safe_params.except(:nda_inheritance_mode) if safe_params.key?(:nda_inheritance_mode) && !@folder.in_data_room?

    respond_to do |format|
      if @folder.update(safe_params)
        # Changed: Added turbo_stream format to folder update response.
        # Why: Opt-out and revert actions from the NDA Settings modal submit as PATCH to
        # FoldersController#update. The turbo_stream response dismisses the modal and
        # refreshes lock icons on the folder tree without a full page reload.
        format.turbo_stream do
          flash.now[:notice] = "NDA settings updated successfully."
        end
        format.html { redirect_to folder_url(@folder), notice: "Folder was successfully updated." }
        format.json { render :show, status: :ok, location: @folder }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @folder.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /folders/1 or /folders/1.json
  def destroy
    @folder.destroy

    respond_to do |format|
      format.html { redirect_to folders_url, notice: "Folder was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  # Pagy raises OverflowError for a page past the end (the overflow extra is off app-wide). A stale bookmark,
  # or a search that shrinks the list, shows the last page instead of a 500 - as ReportBuilderController clamps.
  def folders_page(folders)
    pagy(folders)
  rescue Pagy::OverflowError => e
    pagy(folders, page: e.pagy.last)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_folder
    @folder = Folder.find(params[:id])
    authorize @folder
  end

  # Only allow a list of trusted parameters through.
  def folder_params
    # Changed: Added :nda_inheritance_mode to permitted params.
    # Why: The NDA Settings modal sends opt-out and revert actions as folder updates,
    # which need nda_inheritance_mode in the permitted params to change the mode.
    params.require(:folder).permit(:name, :knowledge_base, :parent_id, :full_path, :level, :entity_id, :download, :printing, :orignal, :workflow_template_id, :nda_inheritance_mode, docs: [], documents_attributes: Document::NESTED_ATTRIBUTES)
  end
end
