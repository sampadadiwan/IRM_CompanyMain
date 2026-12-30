class DealInvestorsController < ApplicationController
  # Turbo frame the stakeholder page's Deals tab loads into (investors/_stakeholder_details)
  STAKEHOLDER_DEALS_FRAME = "stakeholder_deals_frame".freeze

  before_action :set_deal_investor, only: %w[show update destroy edit]
  after_action :verify_authorized, except: %i[kanban_search index]
  # GET /deal_investors or /deal_investors.json
  def index
    if params[:deal_id].present?
      @deal = Deal.find(params[:deal_id])
      authorize @deal, :show?
      skip_policy_scope
      @q = @deal.deal_investors.ransack(params[:q])
      @deal_investors = @q.result
    else
      @q = DealInvestor.ransack(params[:q])
      @deal_investors = policy_scope(@q.result)
    end

    # The stakeholder page's Deals tab: every deal this stakeholder is in, drawn as step-bar cards.
    # investor_id is a plain param inside policy_scope (like entity_id below), not a ransack attribute,
    # so the MCP ontology's ransack surface is unchanged.
    return render_stakeholder_deals if params[:turbo_frame] == STAKEHOLDER_DEALS_FRAME

    @deal_investors = @deal_investors.includes(:deal, :rich_text_notes, investor: :investor_entity, deal_activities: :rich_text_details)
    # preload :entity - a grid column reads deal_investor.entity on every row (one load per row, from the
    # query cache). preload, not includes, so the list's own query is unchanged.
    @deal_investors = @deal_investors.preload(:entity)
    @deal_investors = @deal_investors.not_declined if [nil, "", "false", false].include?(params[:all])
    @deal_investors = @deal_investors.where(entity_id: params[:entity_id]) if params[:entity_id].present?
    # Default ordering is by last_interaction_date desc — the date a user asserted on a
    # note or on completing a task — unless the query specifies an order or a sort param.
    # MySQL and SQLite both rank NULL lowest, so never-interacted rows fall to the bottom
    # and updated_at breaks ties among them.
    @deal_investors = @deal_investors.order(last_interaction_date: :desc, updated_at: :desc, created_at: :desc) if @deal_investors.arel.orders.blank? && !ransack_has_attr?(params[:q], 's')

    if params[:turbo] && params[:boards] && params[:board_id].present?
      # M12 — the filtered board is rendered with all its columns, so it must be one the user may open,
      # checked before its cards are looked up (M12-3)
      kanban_board = KanbanBoard.find(params["board_id"])
      authorize kanban_board, :show?
      @kanban_cards = KanbanCard.where(data_source_type: "DealInvestor", data_source_id: @deal_investors.pluck(:id))
      @filtered_results = false
      render turbo_stream: [
        turbo_stream.replace("board_#{kanban_board.id}", partial: "/boards/kanban", locals: { kanban_cards: @kanban_cards, kanban_board:, filtered_results: @filtered_results })
      ]
    end
  end

  def search
    @entity = current_user.entity
    skip_authorization

    query = params[:query]
    if query.present?
      hits = DealInvestorIndex.filter(term: { entity_id: @entity.id })
                              .query(simple_query_string: { fields: DealInvestorIndex::SEARCH_FIELDS,
                                                            query:, default_operator: 'and' }).objects
      # B4-4: only the hits this user's list would show (PolicyScopedSearch).
      @deal_investors = PolicyScopedSearch.restrict(current_user, DealInvestor, hits)

      render "index"
    else
      redirect_to deal_investors_path
    end
  end

  def kanban_search
    @entity = current_user.entity
    skip_authorization

    @deal_investors = if params[:query].blank?
                        @entity.deal_investors
                      else
                        deal_investor_ids = DealInvestorIndex.filter(term: { entity_id: @entity.id })
                                                             .query(simple_query_string: { fields: DealInvestorIndex::SEARCH_FIELDS,
                                                                                           query: "*#{params[:query]}*", default_operator: 'and' }).objects.pluck(:id)
                        DealInvestor.where(id: deal_investor_ids)
                      end

    @deal = if params[:deal].present?
              Deal.find(params[:deal])
            else
              @deal_investors.first&.deal
            end

    return head :no_content unless @deal

    render turbo_stream: [
      turbo_stream.replace("kanban_#{@deal.id}", partial: "/deals/kanban", locals: { deal_investors: @deal_investors, deal_activities: DealActivity.templates(@deal) })
    ]
  end

  # GET /deal_investors/1 or /deal_investors/1.json
  def show
    authorize @deal_investor

    respond_to do |format|
      format.turbo_stream do
        frame = params[:turbo_frame] || "deal_investor_show_#{params[:id]}"
        render turbo_stream: [
          turbo_stream.replace(frame, partial: "deal_investors/deal_show", locals: { deal_investor: @deal_investor, update_allowed: policy(@deal_investor).update?, belongs_to_entity: current_user.entity_id == @deal_investor.entity_id, turbo_tag: frame })
        ]
      end
      format.html do
        if params[:turbo_frame] == "deal_investor_frame"
          render partial: "deal_investors/deal_show", locals: {
            deal_investor: @deal_investor,
            update_allowed: policy(@deal_investor).update?,
            belongs_to_entity: current_user.entity_id == @deal_investor.entity_id,
            turbo_tag: "deal_investor_frame"
          }
        end
      end
      format.json { render :show, status: :ok, location: @deal_investor }
    end
  end

  # GET /deal_investors/new
  def new
    @deal_investor = DealInvestor.new(params[:deal_investor] ? deal_investor_params : {})
    @deal_investor.deal_id ||= params[:deal_id]

    # Load deal early for entity and authorization
    @deal_investor.deal ||= Deal.find_by(id: @deal_investor.deal_id) if @deal_investor.deal_id

    # Set entity_id to the Deal's entity if available, otherwise current user's entity
    @deal_investor.entity_id = @deal_investor.deal&.entity_id || current_user.entity_id

    # Not in the deal yet, where that needs a verified KYC
    @deal_investor.status = @deal_investor.deal.waiting_status if @deal_investor.deal&.asks_for_kyc? && params.dig(:deal_investor, :status).blank?

    authorize @deal_investor
    setup_custom_fields(@deal_investor)

    @frame = params[:turbo_frame] || "new_deal_investor"
    @partial = @frame == "deal_investor_frame" ? "deal_investors/offcanvas_form" : "deal_investors/deal_form"

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace(@frame, partial: @partial, locals: { deal_investor: @deal_investor, turbo_tag: @frame })
        ]
      end
      format.html do
        if @frame == "deal_investor_frame"
          render inline: "<%= turbo_frame_tag @frame do %><%= render @partial, deal_investor: @deal_investor, turbo_tag: @frame %><% end %>", layout: false
        else
          render :new
        end
      end
    end
  end

  # GET /deal_investors/1/edit
  def edit
    authorize @deal_investor
    setup_custom_fields(@deal_investor)
    @kanban_card = KanbanCard.find_by(data_source_id: @deal_investor.id, data_source_type: @deal_investor.class.name)
    @kanban_column = @kanban_card&.kanban_column

    respond_to do |format|
      format.turbo_stream do
        frame = params[:turbo_frame] || "deal_investor_show_#{params[:id]}"
        render turbo_stream: [
          turbo_stream.replace(frame, partial: "deal_investors/offcanvas_form", locals: { deal_investor: @deal_investor, belongs_to_entity: current_user.entity_id == @deal_investor.entity_id, update_allowed: DealInvestorPolicy.new(current_user, @deal_investor).update?, turbo_tag: frame, doc_owner_tag: @kanban_column&.name })
        ]
      end
      format.html do
        # Lets the deals grid row menu open the offcanvas straight into the form,
        # the same way #show serves the read-only panel.
        if params[:turbo_frame] == "deal_investor_frame"
          render partial: "deal_investors/offcanvas_form", locals: {
            deal_investor: @deal_investor,
            belongs_to_entity: current_user.entity_id == @deal_investor.entity_id,
            update_allowed: DealInvestorPolicy.new(current_user, @deal_investor).update?,
            turbo_tag: "deal_investor_frame",
            doc_owner_tag: @kanban_column&.name
          }
        end
      end
    end
  end

  # POST /deal_investors or /deal_investors.json
  def create
    @deal_investor = DealInvestor.new(deal_investor_params)
    # Capture the current user for tracking who created the investor
    @deal_investor.created_by_user_id = current_user.id
    @deal_investor.require_decline_reason = deal_investor_params.key?(:decline_reason)
    @deal_investor.entity_id = @deal_investor.deal.entity_id
    # This is required after the money gem was installed
    @deal_investor.primary_amount = deal_investor_params[:primary_amount].to_d
    @deal_investor.secondary_investment = deal_investor_params[:secondary_investment].to_d
    @deal_investor.pre_money_valuation = deal_investor_params[:pre_money_valuation].to_d

    authorize @deal_investor.deal
    authorize @deal_investor

    setup_doc_user(@deal_investor)

    @current_user = current_user
    @frame = params[:turbo_frame] || params[:deal_investor][:turbo_frame] || "new_deal_investor"

    respond_to do |format|
      if DealInvestorCreate.call(deal_investor: @deal_investor).success?
        format.html { redirect_to deal_investor_url(@deal_investor), notice: "Deal Investor was successfully created." }
        format.json { render :show, status: :created, location: @deal_investor }
        format.turbo_stream do
          UserAlert.new(user_id: current_user.id, message: "Deal Investor was successfully created!", level: "success").broadcast
          render :create
        end
      else
        @alert = "Deal Investor could not be created!"
        format.html do
          render :new, status: :unprocessable_entity
        end
        format.json { render json: @deal_investor.errors, status: :unprocessable_entity }
        @alert += " #{@deal_investor.errors.full_messages.join(', ')}"
        format.turbo_stream { render :create_failure, alert: @alert }
      end
    end
  end

  # PATCH/PUT /deal_investors/1 or /deal_investors/1.json
  def update
    authorize @deal_investor
    setup_doc_user(@deal_investor)
    @deal_investor.assign_attributes(deal_investor_params)
    # The screens that show the decline fields must give a reason (DealInvestor#require_decline_reason)
    @deal_investor.require_decline_reason = deal_investor_params.key?(:decline_reason)
    @current_user = current_user
    @frame = params[:deal_investor][:turbo_frame] || "deal_investor_form_offcanvas#{@deal_investor.id}"
    @result = DealInvestorUpdate.call(deal_investor: @deal_investor)
    respond_to do |format|
      if @result.success?
        @message = "Deal investor was successfully updated."
        @deal_investor.deal.broadcast_message(@message)
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(@frame, partial: "deal_investors/deal_show", locals: {
                                                      deal_investor: @deal_investor,
                                                      update_allowed: policy(@deal_investor).update?,
                                                      turbo_tag: @frame,
                                                      belongs_to_entity: current_user.entity_id == @deal_investor.entity_id
                                                    })
        end
        format.html { redirect_to deal_investor_url(@deal_investor), notice: "Deal investor was successfully updated." }
        format.json { render :show, status: :ok, location: @deal_investor }
      else
        @deal_investor.deal.broadcast_message("Failed to update Deal Investor #{@deal_investor&.investor_name}")
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(@frame, partial: "deal_investors/offcanvas_form", locals: { deal_investor: @deal_investor, current_user: @current_user, turbo_tag: @frame })
        end
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @deal_investor.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /deal_investors/1 or /deal_investors/1.json
  def destroy
    authorize @deal_investor
    DealInvestorDestroy.call(deal_investor: @deal_investor)

    respond_to do |format|
      @message = "Deal investor was successfully destroyed."
      @status = "success"
      format.turbo_stream do
        UserAlert.new(user_id: current_user.id, message: @message, level: "info").broadcast
      end
      format.html { redirect_to deal_investors_url, notice: @message }
      format.json { head :no_content }
    end
  end

  # PATCH /deal_investors/bulk_update_status
  def bulk_update_status
    ids = params[:ids].to_a.map(&:to_i)
    new_status = params[:status]

    @deal_investors = policy_scope(DealInvestor).where(id: ids)
    return render json: { success: false, error: "No records found" }, status: :not_found if @deal_investors.empty?

    @deal = @deal_investors.first.deal
    authorize @deal, :update?

    # update_all asks the models nothing, so those held up by their KYC are taken out first; the rest go through
    waiting = @deal_investors.preload(:deal, :investor_kyc).select do |deal_investor|
      deal_investor.status = new_status
      deal_investor.moves_forward? && deal_investor.waiting_for_kyc?
    end
    policy_scope(DealInvestor).where(id: ids - waiting.map(&:id)).update_all(status: new_status)

    render json: { success: true, updated_count: @deal_investors.size - waiting.size, status: new_status,
                   errors: waiting.map { |deal_investor| "#{deal_investor.investor_name}: #{deal_investor.kyc_wait_message}" } }
  rescue Pundit::NotAuthorizedError
    render json: { success: false, error: "Not authorized" }, status: :forbidden
  end

  # PATCH /deal_investors/bulk_advance_activity
  def bulk_advance_activity
    ids = params[:ids].to_a.map(&:to_i)

    @deal_investors = policy_scope(DealInvestor).where(id: ids)
                                                .includes(:deal, :deal_activity, :deal_activities)
    return render json: { success: false, error: "No records found" }, status: :not_found if @deal_investors.empty?

    @deal = @deal_investors.first.deal
    authorize @deal, :update?

    advanced_count = 0
    errors = []

    @deal_investors.each do |deal_investor|
      # deal_investor.deal_activity points to the template; find the investor-specific instance
      current_activity = deal_investor.deal_activities
                                      .find_by(template_id: deal_investor.deal_activity_id) ||
                         deal_investor.deal_activity

      next unless current_activity

      next_activity = deal_investor.deal_activities
                                   .where(status: "incomplete")
                                   .where("sequence > ?", current_activity.sequence)
                                   .order(:sequence)
                                   .first

      unless next_activity
        errors << "#{deal_investor.investor_name}: already at last activity"
        next
      end

      result = PerformActivityAction.call(
        deal_investor: deal_investor,
        deal_activity: current_activity,
        initial_deal_activity_id: deal_investor.deal_activity_id,
        target_deal_activity_id: next_activity.id,
        user_id: current_user.id
      )

      if result.success?
        advanced_count += 1
      else
        errors << "#{deal_investor.investor_name}: #{result[:errors]}"
      end
    end

    render json: { success: true, advanced_count: advanced_count, errors: errors }
  rescue Pundit::NotAuthorizedError
    render json: { success: false, error: "Not authorized" }, status: :forbidden
  end

  # POST /deal_investors/nudge_preview — the Bulk Nudge popup: who will be emailed, and the message to edit
  def nudge_preview
    set_nudge
    render partial: "deal_investors/nudge_form", locals: { nudge: @nudge }, formats: [:html]
  end

  # POST /deal_investors/bulk_nudge — send it
  def bulk_nudge
    set_nudge
    blank = params[:subject].blank? || params[:message].blank?
    return render json: { success: false, error: "Subject and message can't be blank." }, status: :unprocessable_entity if blank

    sent = @nudge.deliver(subject: params[:subject], message: params[:message])
    render json: { success: true, sent:, skipped: @nudge.rows.size - sent }
  end

  private

  # The ticked investors of one deal, limited to those this user may see; nudging needs the right to update the deal
  def set_nudge
    deal = Deal.find(params[:deal_id])
    authorize deal, :update?

    deal_investors = policy_scope(DealInvestor).where(deal_id: deal.id, id: Array(params[:ids]).map(&:to_s))
                                               .includes(:investor).order(:investor_name).to_a
    @nudge = DealInvestorNudge.new(deal:, deal_investors:, user: current_user)
  end

  # The Deals tab on the stakeholder page: one step-bar card per deal this stakeholder is in.
  # @deal_investors is already policy-scoped, so a user only sees deals they could open anyway.
  # Query budget: deal investors + their deals + their steps (3), plus one COUNT for declined ones.
  def render_stakeholder_deals
    # An absent investor_id means "no stakeholder", never "every deal investor in scope"
    in_deals = @deal_investors.where(investor_id: params[:investor_id].presence || 0)

    # Declined deals are hidden unless asked for, as on the Deal Investors list (params[:all])
    @declined_count = in_deals.where(status: "Declined").count
    @show_declined = params[:all] == "true"
    in_deals = in_deals.where.not(status: "Declined") unless @show_declined

    # preload, not includes: the steps feed the rail and health_score, the deal gives the currency and
    # name — no rich text (notes/step details) is drawn here, so none is loaded
    deal_investors = in_deals.preload(:deal, :deal_activities)
                             .reorder(last_interaction_date: :desc, updated_at: :desc)
                             .to_a
    # Declined ones (when shown) go last; sort_by with the index keeps the SQL order otherwise.
    # Done in Ruby, not an ORDER BY CASE: policy scopes may add DISTINCT, which MySQL refuses to
    # combine with an ORDER BY expression that is not selected.
    @deal_investors = deal_investors.each_with_index.sort_by { |di, i| [di.status == "Declined" ? 1 : 0, i] }.map(&:first)

    render partial: "deal_investors/stakeholder_deals",
           locals: { deal_investors: @deal_investors, investor_id: params[:investor_id],
                     declined_count: @declined_count, show_declined: @show_declined }
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_deal_investor
    @deal_investor = DealInvestor.includes(deal_activities: :rich_text_details).find(params[:id])
    @bread_crumbs = { Deals: deals_path, "#{@deal_investor.deal.name || '-'}": deal_path(@deal_investor.deal), "#{@deal_investor.investor_name || '-'}": deal_investor_path(@deal_investor) }
  end

  # Only allow a list of trusted parameters through.
  def deal_investor_params
    params.require(:deal_investor).permit(:deal_id, :investor_id, :investor_kyc_id, :status, :primary_amount, :notes, :tags, :source, :deal_lead,
                                          :secondary_investment, :entity_id, :investor_advisor, :company_advisor, :pre_money_valuation, :tier, :fee, :deal_activity_id, :kanban_column_id, :form_type_id,
                                          :decline_reason, :decline_comment, properties: {}, documents_attributes: Document::NESTED_ATTRIBUTES)
  end
end
