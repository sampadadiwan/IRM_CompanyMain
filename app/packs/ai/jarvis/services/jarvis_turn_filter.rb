# frozen_string_literal: true

# The Jarvis activity screen's filter (design D21), modelled on SecurityEventFilter: only the keys below are read, a date is a date or it
# is ignored, and it only ever NARROWS the scope it is given (the policy scope), never widens it.
#
#   from, to      — the period; the last 7 days by default; never earlier than the firm's retention (the records are deleted then),
#                   and the screen says so (E170)
#   user_id       — one person; honoured only for a company admin, and only inside the scope (X129)
#   figure_check  — mismatch / ok / none
#   lookups       — "refused_or_failed": turns that had a lookup the server refused or that failed
#   input_mode    — voice / text
#   q             — words in what was heard or said (at most 100 characters, LIKE wildcards escaped)
class JarvisTurnFilter
  DEFAULT_DAYS = 7
  KEYS = %i[from to user_id figure_check lookups input_mode q].freeze
  LOOKUP_FILTERS = %w[refused_or_failed].freeze
  Q_MAX = 100

  attr_reader :from, :to, :user_id, :figure_check, :lookups, :input_mode, :q, :retention_days

  # @param params [Hash, ActionController::Parameters]
  # @param viewer [User] decides whether user_id counts
  def initialize(params, viewer:)
    params = params.to_h.with_indifferent_access
    @retention_days = JarvisLimits.for(viewer.entity).retention_days
    @to = parse_date(params[:to]) || Time.zone.today
    @from = parse_date(params[:from]) || (@to - DEFAULT_DAYS.days)
    cut_off = Time.zone.today - retention_days.days
    @clamped = @from < cut_off
    @from = cut_off if @clamped
    @user_id = params[:user_id].to_s[/\A\d+\z/]&.to_i if viewer.has_cached_role?(:company_admin)
    @figure_check = params[:figure_check].presence_in(JarvisTurn::FIGURE_CHECKS)
    @lookups = params[:lookups].presence_in(LOOKUP_FILTERS)
    @input_mode = params[:input_mode].presence_in(JarvisTurn::INPUT_MODES)
    @q = params[:q].to_s.strip.first(Q_MAX).presence
  end

  # A turn's lookups are the server's rows for the same session and turn number (JarvisTurn#lookups); this turn had one the server
  # refused or that failed
  # @return [String] SQL for a WHERE or a CASE
  def self.refused_or_failed_condition
    bad = JarvisLookup.reads.where.not(outcome: "ok")
                      .where("jarvis_lookups.jarvis_session_id = jarvis_turns.jarvis_session_id AND jarvis_lookups.turn_seq = jarvis_turns.turn_seq")
    "EXISTS (#{bad.select('1').to_sql})"
  end

  # E170 — the period asked for began before the records are kept
  def clamped?
    @clamped
  end

  # @return [String] E170 — the notice
  def clamped_notice
    "Jarvis keeps records for #{retention_days} days; showing from #{I18n.l(from)}."
  end

  # True when something beyond the default period is chosen (the filter opens so the person sees why the list is short)
  def narrowed?
    [user_id, figure_check, lookups, input_mode, q].any?
  end

  # @param scope [ActiveRecord::Relation] the policy scope
  # @return [ActiveRecord::Relation]
  def apply(scope)
    scope = scope.where(created_at: from.beginning_of_day..to.end_of_day)
    scope = scope.where(user_id:) if user_id
    scope = scope.where(figure_check:) if figure_check
    scope = scope.where(input_mode:) if input_mode
    scope = scope.where(self.class.refused_or_failed_condition) if lookups == "refused_or_failed"
    scope = scope.where("jarvis_turns.heard_text LIKE :term OR jarvis_turns.spoken_text LIKE :term", term: "%#{JarvisTurn.sanitize_sql_like(q)}%") if q
    scope
  end

  private

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end
end
