# Controller side of the page alerts (layouts/_alerts.html.erb, FlashAlertsHelper).
#
#   redirect_to fund_path(@fund), success: "Fund saved."          # green, closes itself
#   redirect_to fund_path(@fund), warning: "Draft statements are out of date."
#
#   flash_action("View documents", documents_path)                # button on the message
#   redirect_to fund_path(@fund), notice: "Bulk approval started."
#
#   job_started_flash("Report generation", action: ["Go to Documents", investor_path(@investor, tab: "docs-tab")])
#   redirect_to investors_path
module WithFlashMessages
  extend ActiveSupport::Concern

  CRUD_NOTICE = /\bsuccessfully (created|updated|saved|destroyed|deleted)\b/i

  included do
    add_flash_types :success, :warning, :job_started
    # Scaffolded create/update/destroy notices ("Fund was successfully updated.") get the record's
    # name (linked when the redirect lands elsewhere) and, for a soft delete, an Undo button -
    # without editing each of the ~270 call sites. The notice text itself is unchanged.
    after_action :annotate_crud_flash, only: %i[create update destroy]
  end

  private

  # Attach one button to the page alert. `method:` other than :get renders a button_to form, with
  # `params:` as hidden fields; `turbo: false` for actions that must do a full page load (persona
  # switches, 2FA setup). `target:` pins it to a flash key; by default it goes on the most severe message.
  def flash_action(label, path, method: :get, params: nil, turbo: true, id: nil, target: nil, now: false)
    action = { "label" => label, "path" => path, "method" => method.to_s, "turbo" => turbo }
    action["params"] = params if params.present?
    action["id"] = id if id
    action["for"] = target.to_s if target
    (now ? flash.now : flash)[:action] = action
  end

  # A background job was queued. One wording everywhere, an hourglass icon, and an optional
  # link to where the result will show up (action: [label, path]).
  #   job_started_flash("Report generation")
  #   → "Report generation has started in the background. This can take a few minutes."
  def job_started_flash(what, detail: nil, action: nil, now: false)
    message = "#{what} has started in the background. This can take a few minutes."
    (now ? flash.now : flash)[:job_started] = [message, detail].compact.join(" ")
    flash_action(*action, target: :job_started, now:) if action
  end

  def annotate_crud_flash
    # Only a redirect carries the flash to the next page; a rendered turbo_stream already drew it.
    return if response.location.blank? || flash[:action].present?

    message = flash[:notice] || flash[:success]
    return unless message.is_a?(String) && message.match?(CRUD_NOTICE)

    record = instance_variable_get("@#{controller_name.singularize}")
    return unless record.is_a?(ApplicationRecord)

    label = flash_record_label(record)
    if action_name == "destroy"
      flash[:subject] = { "label" => label } if label
      flash_undo_action(record)
    elsif label
      flash[:subject] = { "label" => label, "path" => flash_record_path(record) }.compact
    end
  rescue StandardError => e
    Rails.logger.warn { "annotate_crud_flash: #{e.class}: #{e.message}" }
  end

  # The model's own to_s (94 models define one) - never Object#to_s's "#<Fund:0x...>".
  def flash_record_label(record)
    label = record.to_s
    label.presence&.truncate(80) unless label.start_with?("#<")
  end

  # Link to the record unless the redirect already lands on it.
  def flash_record_path(record)
    path = polymorphic_path(record)
    path unless URI.parse(response.location).path == path
  rescue StandardError
    nil
  end

  # Undo = the existing restore_deleted action, for a soft-deleted record whose resource routes it
  # and which the user may restore (restore_deleted authorizes destroy?, as here).
  def flash_undo_action(record)
    return unless record.respond_to?(:paranoia_destroyed?) && record.paranoia_destroyed?
    return unless policy(record).destroy?

    path = url_for(controller: controller_path, action: :restore_deleted, id: record.id, only_path: true)
    flash_action("Undo", path, method: :put, target: :notice, id: "flash_undo_button")
  rescue ActionController::UrlGenerationError
    nil
  end
end
