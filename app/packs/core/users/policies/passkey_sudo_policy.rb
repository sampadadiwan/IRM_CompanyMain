# frozen_string_literal: true

# The passkey sudo window belongs to the signed-in user's own session, and never exists while CapHive support is signed in
# as them: the passkey is the client user's, not support staff's (same reasoning as WebauthnCredentialPolicy).
class PasskeySudoPolicy < ApplicationPolicy
  def options? = user.support_user_id.blank?

  def create? = options?

  # Ending your own window is always allowed (it only makes things safer)
  def destroy? = true
end
