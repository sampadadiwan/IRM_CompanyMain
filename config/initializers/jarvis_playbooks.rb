# frozen_string_literal: true

# X317 — a checklist (config/jarvis_playbooks.yml) naming a tool, argument or record attribute that does not exist stops the app at boot,
# rather than failing for the first user whose deep question picks it (add-jarvis-slow-brain D39). After initialize: needs the MCP tool
# classes and the ontology.
Rails.application.config.after_initialize do
  JarvisPlaybook.validate!
end
