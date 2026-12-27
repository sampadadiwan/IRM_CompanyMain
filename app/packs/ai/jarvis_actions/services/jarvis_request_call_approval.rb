# frozen_string_literal: true

# Asks the colleagues who can approve a call to do so, as its Request approval button does (E8, E9)
class JarvisRequestCallApproval < JarvisCallAction
  KEY = "request_call_approval"
  LABEL = "Request approval of a call"
  ABOUT = "asks a colleague to approve a call, where the firm requires a second approver."
  FIELDS = [CALL].freeze

  def problem
    return call_problem if call_problem
    return "#{call.name} is already approved." if call.approved
    return "Your firm doesn't require a second approver, so there is nobody to ask. Someone with the Approver role can approve it." unless call.maker_checker_on?
    return "You can approve #{call.name} yourself." if !promised_call? && policy_allows?(call, :approve?)
    return "The amounts of #{call.name} are still being worked out. Try again in a minute." if amounts_missing?

    asked = MakerCheckerNotices.last_request_at(call) unless promised_call?
    return "Approvers were asked #{ApplicationController.helpers.time_ago_in_words(asked)} ago. They can be asked again an hour after that." if asked && asked > MakerCheckerNotices::THROTTLE.ago

    "No one else can approve this call. Ask a company admin to give the Approver role to a colleague with access to this fund." if approvers.empty?
  end

  def preview
    { "icon" => "user-check", "tone" => "blue", "title" => "Ask for approval of #{call.name}",
      "desc" => "#{names(approvers.map(&:full_name))} #{approvers.one? ? 'gets' : 'get'} an email and an alert. #{call.fund.name}.",
      "sources" => [call_source] }
  end

  def apply
    result = MakerCheckerNotices.request(call, user)
    raise Failed, MakerCheckerNotices.request_flash(result, call).last unless result.sent?

    call
  end

  private

  # Whoever makes the call is never one of them, and for a call still to be made that is this person
  def approvers = @approvers ||= MakerCheckerNotices.checkers(call).reject { |approver| approver.id == user.id }
end
