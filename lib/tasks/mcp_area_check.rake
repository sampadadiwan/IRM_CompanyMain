# frozen_string_literal: true

# MCP area check (openspec/changes/add-support-assistant-coverage, post-deploy step area-check).
#
# Every MCP lookup is offered only when its area of CapHive is open to the user (config/mcp_areas.yml).
# This report lists the firms that use AI clients (MCP or the Support Assistant) and hold records in an
# area whose FIRM switch is off — those firms lost that area's lookups when the gate shipped. Send the
# list to the PM; CS switches the feature on where the firm should have it.
#
#   bundle exec rake mcp:area_check
#
# Read-only (no EXECUTE): one `LIMIT 1` probe per firm and area. Per-user module access is not reported —
# it varies per user by design. Run per environment (production.in and production.us are independent).
namespace :mcp do
  desc "Report firms with records in an MCP area whose firm switch is off (read-only)"
  task area_check: :environment do
    # Area → the table whose rows show the firm uses it. Areas gated only by a user flag are left out.
    probes = {
      "account_entries" => AccountEntry, "units" => FundUnit, "workflows" => WorkflowInstance,
      "evergreen" => FundNav, "fund_ledger" => FundLedgerJournal, "statements" => FinancialStatement,
      "side_letters" => SideLetter
    }
    firms = Entity.find_each.select { |e| e.permissions.enable_mcp? || e.permissions.enable_support_assistant? }
    puts "Firms using MCP or the Support Assistant: #{firms.size}"

    probes.each do |area, model|
      spec = McpAreas.config.fetch(area)
      closed = firms.select do |entity|
        Array(spec["entity_flags"]).any? { |flag| !entity.permissions.public_send("#{flag}?") } ||
          (spec["support_agent_flag"] && !entity.support_agents.public_send("#{spec['support_agent_flag']}?"))
      end
      # exists? issues SELECT 1 … LIMIT 1 — never loads the (possibly very large) table
      hit = closed.select { |entity| model.exists?(entity_id: entity.id) }
      puts "#{area}: #{hit.size} firm(s) with records but the switch off"
      hit.each { |entity| puts "  #{entity.id}  #{entity.name}" }
    end
  end
end
