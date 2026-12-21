# frozen_string_literal: true

# The browser's report of one turn: what Jarvis heard and said, and how long it took (POST /jarvis_sessions/:id/turns).
# The text is client-reported and may be forged (design R6): it is stored for review and never decides which lookups
# are linked to the turn; those are the server's own rows for the same session and turn number (D6, E10). A report sent
# twice is stored once (E13). Accepted for an open session, and for one that ended within the last minute (the last turn
# is reported as the sitting closes).
#
# The same controller serves Settings › Jarvis activity (add-jarvis-console, card ⑧): a company admin reads the firm's turns, any other
# GP user their own (JarvisTurnPolicy). GET is the screen (HTML); POST is the browser's report (JSON).
#
#   GET  /jarvis_turns       index   H115, E165–E174, X126, X127, X129, X130
#   GET  /jarvis_turns/:id   show    H116, X125, X128
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑦ Turn record and score report)
# @see openspec/changes/add-jarvis-console/design.md (card ⑧, D21)
class JarvisTurnsController < ApplicationController
  GRACE = 1.minute
  ROWS_PER_PAGE = 25

  # The browser's report answers in JSON; the screen refuses the way every other screen does
  rescue_from Pundit::NotAuthorizedError do |exception|
    next deny_access(exception) unless action_name == "create"

    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    next head(:not_found) unless action_name == "create"

    render json: { error: "Not found" }, status: :not_found
  end

  # H115 — the list, its filter and four cards over exactly the filtered turns
  def index
    authorize JarvisTurn
    @bread_crumbs = { Settings: nil, 'Jarvis activity': nil }
    @filter = JarvisTurnFilter.new(params.permit(*JarvisTurnFilter::KEYS), viewer: current_user)
    flash.now[:notice] = @filter.clamped_notice if @filter.clamped?
    rows = @filter.apply(policy_scope(JarvisTurn))
    @cards = cards_for(rows)
    @pagy, @turns = pagy(rows.includes(:user).order(created_at: :desc, id: :desc), limit: ROWS_PER_PAGE)
    # The lookups of the page's turns, counted in one grouped query (never one per row)
    @lookup_counts = JarvisLookup.reads.where(jarvis_session_id: @turns.map(&:jarvis_session_id).uniq).group(:jarvis_session_id, :turn_seq).count
    @people = admin? ? User.where(id: policy_scope(JarvisTurn).select(:user_id)).order(:first_name, :last_name) : nil
  end

  # H116 — one turn: what was heard and said, the timings, what was looked up and what the figure check found
  def show
    authorize JarvisTurn, :index?
    @turn = policy_scope(JarvisTurn).includes(:user, :jarvis_session).find(params[:id])
    authorize @turn
    @bread_crumbs = { Settings: nil, 'Jarvis activity': jarvis_turns_path, "Turn #{@turn.turn_seq}": nil }
    # The whole sitting this turn belongs to, in order (owner, 2026-12-18: "doesn't allow me to view the actual conversation").
    # Same policy scope as the turn itself, so an admin sees a colleague's sitting and anyone else only their own.
    @conversation = policy_scope(JarvisTurn).where(jarvis_session_id: @turn.jarvis_session_id).order(:turn_seq, :id).to_a
    # The sitting's lookups in one query (a session is capped at its lookup limit): this turn's for its table, and the names per
    # turn for the conversation, so the page costs the same however many turns or lookups there are
    session_lookups = JarvisLookup.where(jarvis_session_id: @turn.jarvis_session_id).order(:id).to_a.group_by(&:turn_seq)
    @lookups = session_lookups.fetch(@turn.turn_seq, [])
    @conversation_lookups = session_lookups.transform_values { |rows| rows.map(&:tool_name) }
    # The reviews and deep answers the sitting's turns started, in one query and through the viewer's own scope (a run they may not open is
    # simply not linked): the turn page shows what the review was and opens it as written
    @deep_runs = policy_scope(JarvisDeepRun).where(id: @conversation.filter_map(&:jarvis_deep_run_id)).index_by(&:id)
  end

  def create
    session = policy_scope(JarvisSession).find(params[:jarvis_session_id])
    authorize session, :create?
    return render(json: { error: JarvisSessionsController::SESSION_ENDED }, status: :gone) unless reportable?(session)

    # E13 — a retried report: still one row. A later report of the same turn with MORE spoken text is the tail of its answer (Gemini
    # kept talking after the panel reported it): the longer text is kept, the figure check run again (E201).
    existing = JarvisTurn.find_by(jarvis_session_id: session.id, turn_seq: turn_params[:turn_seq])
    return extend_with_tail(existing) if existing

    turn = JarvisTurn.new(turn_params.merge(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id))
    copy_route(turn, session)
    return render(json: { error: turn.errors.full_messages.to_sentence }, status: :unprocessable_content) unless turn.valid?

    # X124 — the verdict and its notes are the server's own, whatever the browser sent
    # The tables and charts the server drew in this turn (JarvisScreenSnapshot): the server's own copy, never the report's
    turn.screen_snapshot = JarvisScreenSnapshot.for_turn(session, turn.turn_seq)
    guard = check_figures(turn)
    turn.save!
    render json: { id: turn.id, figure_check: turn.figure_check, look_again: guard.look_again }.compact, status: :created
  rescue ActiveRecord::RecordNotUnique
    # Two reports of one turn raced: the first stored it
    head :ok
  end

  private

  def extend_with_tail(turn)
    longer = turn_params[:spoken_text].to_s
    if longer.length > turn.spoken_text.to_s.length && longer.start_with?(turn.spoken_text.to_s)
      turn.assign_attributes(spoken_text: longer, total_ms: turn_params[:total_ms].presence || turn.total_ms, outcome: nil)
      if turn.valid?
        guard = check_figures(turn)
        turn.save!
        return render(json: { id: turn.id, figure_check: turn.figure_check, look_again: guard.look_again }.compact) if guard.look_again
      end
    end
    head :ok
  end

  # The spoken figures against the lookups, and whether the answer was looked up at all. The same for a whole answer and for one that carried on
  # after a pause: a made-up figure in the second half was let through
  def check_figures(turn)
    verdict = JarvisFigureCheck.call(turn)
    # An answer nobody looked up is flagged here and sent back to be looked up (the browser passes look_again on to the model)
    guard = JarvisAnswerGuard.call(turn)
    turn.assign_attributes(figure_check: verdict.check, figure_notes: verdict.notes)
    turn.assign_attributes(figure_check: "mismatch", figure_notes: (guard.notes + Array(verdict.notes)).uniq.first(JarvisFigureCheck::MAX_NOTES)) if guard.notes.any?
    guard
  end

  # add-jarvis-slow-brain E325 — the type of the turn is the server's: the route the router stored for this turn, and the deep run it started.
  # Nothing about it is read from the report, so a forged question_type is ignored.
  def copy_route(turn, session)
    route = JarvisRoute.read(session, turn.turn_seq)
    return unless route

    turn.question_type = route[:type]
    turn.route_source = route[:source]
    turn.jarvis_deep_run_id = JarvisDeepRun.where(jarvis_session_id: session.id, turn_seq: turn.turn_seq).pick(:id)
  end

  def admin?
    current_user.has_cached_role?(:company_admin)
  end

  # The four cards, from one aggregate over the filtered turns plus the median first word (an OFFSET into the ordered values):
  # [turns, flagged figures, lookups refused or failed, median first word in ms or nil]
  def cards_for(rows)
    flagged = "SUM(CASE WHEN jarvis_turns.figure_check = 'mismatch' THEN 1 ELSE 0 END)"
    # Brakeman flags this interpolation; it is safe: refused_or_failed_condition is the .to_sql of a fixed relation, no request input
    refused = "SUM(CASE WHEN #{JarvisTurnFilter.refused_or_failed_condition} THEN 1 ELSE 0 END)"
    turns, flagged, refused, timed = rows.unscope(:order).pick(Arel.sql("COUNT(*)"), Arel.sql(flagged), Arel.sql(refused),
                                                               Arel.sql("COUNT(jarvis_turns.first_word_ms)"))
    median = timed.to_i.positive? ? rows.where.not(first_word_ms: nil).reorder(:first_word_ms).offset(timed.to_i / 2).limit(1).pick(:first_word_ms) : nil
    { turns: turns.to_i, flagged: flagged.to_i, refused: refused.to_i, median: median }
  end

  # @return [Boolean] open, or ended / expired no more than a minute ago
  def reportable?(session)
    session.open? || [session.ended_at, session.expires_at].compact.max > GRACE.ago
  end

  # entity_id, user_id, figure_check, figure_notes and the browser's own list of lookups are not permitted, so they are ignored (X124).
  # The three marks the browser takes between the question and the answer (D20): first lookup asked, lookups done, answer began.
  def turn_params
    @turn_params ||= params.permit(:turn_seq, :heard_text, :spoken_text, :first_word_ms, :total_ms, :input_mode,
                                   :first_tool_ms, :tools_ms, :after_tools_ms, :outcome)
  end
end
