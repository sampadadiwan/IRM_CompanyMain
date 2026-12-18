# Jarvis voice spike tooling (openspec/changes/add-jarvis-voice-spike, tasks 5.1 and 5.2).
namespace :jarvis do
  desc "Create the made-up Demo Capital firm for the Jarvis spike (dev / staging only; refuses in production and on the prod-data copy)"
  task seed_demo: :environment do
    puts JarvisDemoSeed.call
  rescue JarvisDemoSeed::Refused => e
    abort e.message
  end

  desc "Score recorded Jarvis sessions against the 30 spike questions: rake jarvis:score SESSION_IDS=1,2,3 (reads stored rows only)"
  task score: :environment do
    ids = ENV["SESSION_IDS"].to_s.split(",").map(&:strip).compact_blank
    abort "usage: rake jarvis:score SESSION_IDS=1,2,3" if ids.empty?

    puts JarvisSpikeScore.call(session_ids: ids).report
  end
end
