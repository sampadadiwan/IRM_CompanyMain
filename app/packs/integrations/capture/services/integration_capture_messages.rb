# Every sentence a person sees when a capture is refused (slack-capture business rules). `%{system}`
# is the connector's label; a connector may word its own replies but keeps these meanings.
module IntegrationCaptureMessages
  TEXT = {
    not_connected: "This %{system} workspace isn't connected to CapHive.",
    capture_off: "Saving from %{system} isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations.",
    ambiguous_firm: "This %{system} workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support.",
    needs_attention: "CapHive's %{system} connection needs attention. Ask a CapHive company admin to check Settings › Integrations.",
    integrations_off: "CapHive integrations are switched off for your firm.",
    missing_permissions: "CapHive needs extra %{system} permissions to save messages. Ask a CapHive company admin to reconnect %{system}.",
    no_user: "Your %{system} email (%{email}) doesn't match an active CapHive user at %{firm}.",
    no_access: "You don't have access to that investor in CapHive.",
    unknown_kind: "That isn't something CapHive can save from %{system} yet.",
    kind_off: "Saving %{kind_plural} from %{system} isn't switched on for this workspace.",
    edited_since: "That %{kind} was edited in CapHive, so it wasn't changed.",
    busy: "%{system} is busy, try again in a moment.",
    failed: "Something went wrong saving to CapHive."
  }.freeze

  module_function

  def text(key, **values)
    format(TEXT.fetch(key), **values)
  end
end
