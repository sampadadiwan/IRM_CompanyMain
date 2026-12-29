# frozen_string_literal: true

# New documents inside the window (a count, in SQL - documents is large) and the documents waiting for a signature (low).
module JarvisBrief
  class Documents
    WAITING = %w[requested sent sequenced].freeze

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      added = @ctx.scoped(Document).where(created_at: @ctx.window_start..).count
      @ctx.tile(:documents, "New documents", added.to_s, sub: @ctx.week? ? "this week" : "since last brief") if added.positive?
      waiting = @ctx.scoped(ESignature).where(status: WAITING).distinct.count(:document_id)
      return if waiting.zero?

      @ctx.flag("low", "Needs you", "#{waiting} #{'document'.pluralize(waiting)} #{waiting == 1 ? 'is' : 'are'} waiting for a signature.",
                short: "#{waiting} #{'document'.pluralize(waiting)} waiting for a signature", who: "investor",
                actions: [["Open e-signatures", @ctx.paths.e_signatures_path]], key: "esign_waiting")
    end
  end
end
