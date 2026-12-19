# frozen_string_literal: true

# Stage mode (add-jarvis-wow card ⑧, D70): the Jarvis panel full screen, for demos, and only for firms CapHive has allowed on stage
# (entity_settings.jarvis_stage_allowed). Same user, same permissions, same tools minus navigation. A firm that is not allowed gets
# the standard alert card with the plain message, never a redirect that hides why (X409).
#
#   GET /jarvis/stage   show   H411, X409
class JarvisStageController < ApplicationController
  def show
    # The policy is asked directly (not authorize) because a refusal here is the explaining page, not the app's redirect
    skip_authorization
    policy = policy(JarvisSession)
    return render(:refused, status: :forbidden, locals: { message: refusal_message(policy) }) unless policy.stage?

    @bread_crumbs = { Jarvis: nil, Stage: nil }
  end

  private

  # Stage adds one more reason on top of the normal gate; when the normal gate is closed, its own message is the more useful one
  def refusal_message(policy)
    policy.refusal || JarvisSessionPolicy::NOT_ON_STAGE
  end
end
