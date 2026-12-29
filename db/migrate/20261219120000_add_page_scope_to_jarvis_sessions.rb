# The page record a Jarvis session is limited to ("This page: Fund 1"), held by the server: { type, id, label, on }.
# Set when the session starts (from the page the panel was opened on, re-checked as the user) and flipped by the pill.
# Nil for a session started on the dashboard or a list page. Nothing here is read from the browser at lookup time.
class AddPageScopeToJarvisSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :jarvis_sessions, :page_scope, :json
  end
end
