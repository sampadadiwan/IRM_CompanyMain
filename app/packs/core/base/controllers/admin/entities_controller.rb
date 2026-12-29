module Admin
  class EntitiesController < Admin::ApplicationController
    JARVIS_FIELDS = %w[jarvis_sessions_per_day jarvis_lookups_per_session jarvis_lookups_per_minute jarvis_retention_days].freeze
    JARVIS_SUPER_ONLY = "Only super admins can change Jarvis limits.".freeze
    # Agent outbox allowances (add-jarvis-outbox D37): the same commercial rule as Jarvis' - super admins only
    OUTBOX_FIELDS = %w[outbox_drafts_per_day outbox_sends_per_day].freeze
    OUTBOX_SUPER_ONLY = "Only super admins can change outbox limits.".freeze
    # Jarvis slow brain (add-jarvis-slow-brain D36, D47, X330): the front door, voice switch, pinned model and deep allowances are as commercial as
    # the other Jarvis limits - super admins only. Compared as text (a select, a switch and numbers), blank = unset.
    SLOW_BRAIN_FIELDS = %w[jarvis_front_door jarvis_voice_enabled jarvis_slow_brain_model jarvis_deep_runs_per_day jarvis_deep_lookups_per_run
                           support_questions_per_day jarvis_stage_allowed jarvis_changes_allowed].freeze
    SLOW_BRAIN_SUPER_ONLY = "Only super admins can change Jarvis settings.".freeze

    # X21 — a firm's Entity settings are edited here, nested in the entity form (Admin::EntitySettingsController has no
    # route). The admin area admits `support` as well as `super`, but Jarvis allowances are commercial: only a super
    # admin saves a change to them. Guarded here, not just hidden, so a hand-made request is refused too; a support user
    # saving other fields (Jarvis values unchanged) still works.
    def update
      return redirect_to(edit_admin_entity_path(requested_resource), alert: JARVIS_SUPER_ONLY) if jarvis_change_attempted? && !current_user.has_role?(:super)
      # X225 — a company admin (or support) posting an outbox allowance is refused, not silently ignored
      return redirect_to(edit_admin_entity_path(requested_resource), alert: OUTBOX_SUPER_ONLY) if setting_change_attempted?(OUTBOX_FIELDS) && !current_user.has_role?(:super)

      # X330 — the same refusal for the slow-brain settings: refused at the action, not just hidden in the form
      return redirect_to(edit_admin_entity_path(requested_resource), alert: SLOW_BRAIN_SUPER_ONLY) if slow_brain_change_attempted? && !current_user.has_role?(:super)

      super
    end

    private

    # @return [Boolean] true when a submitted Jarvis value differs from the stored one (blank = nil = the default)
    def jarvis_change_attempted?
      setting_change_attempted?(JARVIS_FIELDS)
    end

    # @return [Boolean] true when a submitted slow-brain value differs from the stored one (switch "0"/"1" and "" = nil compared as text)
    def slow_brain_change_attempted?
      submitted = params.dig(:entity, :entity_setting_attributes)
      return false unless submitted.respond_to?(:key?)

      stored = requested_resource.entity_setting
      SLOW_BRAIN_FIELDS.any? do |field|
        next false unless submitted.key?(field)

        current = stored&.public_send(field)
        current = (current ? "1" : "0") if [true, false].include?(current)
        submitted[field].to_s != current.to_s
      end
    end

    def setting_change_attempted?(fields)
      submitted = params.dig(:entity, :entity_setting_attributes)
      return false unless submitted.respond_to?(:key?)

      stored = requested_resource.entity_setting
      fields.any? do |field|
        submitted.key?(field) && submitted[field].presence&.to_i != stored&.public_send(field)
      end
    end
  end
end
