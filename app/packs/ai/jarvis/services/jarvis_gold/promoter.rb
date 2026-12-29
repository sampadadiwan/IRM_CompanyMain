# frozen_string_literal: true

module JarvisGold
  # Promotes a question the CapHive team asked on staging to a draft gold item (owner decision 2026-12-18, source 3). The reviewer
  # names a Jarvis turn or a deep run; its question becomes a draft item with the route the router gave it, which a developer then
  # completes (scenario, facts) and sets ready. Demo firm only, so no client's question ever reaches the repo.
  module Promoter
    module_function

    # @param kind [String] "turn" or "run"
    # @param id [Integer]
    # @return [Item] the written draft
    # @raise [ArgumentError] not a demo firm's question, or not found
    def call(kind:, id:)
      record = (kind.to_s == "run" ? JarvisDeepRun : JarvisTurn).find_by(id: id)
      raise ArgumentError, "#{kind} #{id} not found" unless record

      raise ArgumentError, "only the demo firm's questions can become gold items" unless Scorer.demo_firm?(record.entity)

      question = (record.respond_to?(:question) ? record.question : record.heard_text).to_s.squish
      raise ArgumentError, "that #{kind} has no question text" if question.empty?

      type = (record.respond_to?(:question_type) && record.question_type.presence) || "A"
      write(question, type)
    end

    def write(question, type)
      existing = Item.all.find { |item| item.question == question }
      return existing if existing

      id = Item.next_id
      data = { "id" => id, "status" => "draft", "source" => "staging", "question" => question, "scenario" => "",
               "notes" => "Promoted from a staging question; add scenario and expect, then set status ready.", "expect" => { "type" => type } }
      File.write(Item.dir.join("#{id}.yml"), "# Gold item #{id} promoted from staging (design D50).\n#{data.to_yaml.delete_prefix("---\n")}")
      Item.find(id)
    end
  end
end
