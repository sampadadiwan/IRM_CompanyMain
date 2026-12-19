# Jarvis voice spike tooling (openspec/changes/add-jarvis-voice-spike, tasks 5.1 and 5.2).
namespace :jarvis do
  desc "Create the made-up Demo Capital firm for the Jarvis spike (dev / staging only; refuses in production and on the prod-data copy)"
  task seed_demo: :environment do
    puts JarvisDemoSeed.call
  rescue JarvisDemoSeed::Refused => e
    abort e.message
  end

  desc "Score recorded Jarvis sessions against a question set: rake jarvis:score SESSION_IDS=1,2,3 [SET=spike|console|outbox] (reads stored rows only)"
  task score: :environment do
    set = ENV.fetch("SET", "spike")
    # X132 — an unknown set is refused before anything is read
    abort "unknown question set #{set} (known: #{JarvisSpikeScore::QUESTIONS_FILES.keys.join(', ')})" unless JarvisSpikeScore::QUESTIONS_FILES.key?(set)

    ids = ENV["SESSION_IDS"].to_s.split(",").map(&:strip).compact_blank
    abort "usage: rake jarvis:score SESSION_IDS=1,2,3 [SET=spike|console|outbox]" if ids.empty?

    puts JarvisSpikeScore.call(session_ids: ids, set: set).report
  end

  desc "Top Demo Capital up for the Agent Outbox demo (run after jarvis:seed_demo; dev / staging only)"
  task seed_outbox_demo: :environment do
    puts AgentOutboxDemoSeed.call
  rescue JarvisDemoSeed::Refused => e
    abort e.message
  end
end
