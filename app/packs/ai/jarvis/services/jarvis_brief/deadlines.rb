# frozen_string_literal: true

# Side letter obligations and compliance register items past their date: high, one flag for each kind naming the most overdue. They come from
# FundDeadlines, the list behind the fund calendars, so a firm without side letters or compliance has none and only funds the user can open
# are read. Compliance duties are in the same list and are left to ComplianceDuties; what is still ahead goes to ComingUp.
module JarvisBrief
  class Deadlines
    NAMED = 3
    # kind => [what it is called, the question that lists them (nil: no lookup lists register items by themselves)]
    OVERDUE = { obligation: ["side letter obligation", "Which side letter obligations are overdue?"],
                register_item: ["compliance register item", nil] }.freeze

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      # A recurring obligation has a row for each date missed: it is one thing to do, so the earliest speaks for it
      late = @ctx.deadlines.select(&:overdue?).uniq { |deadline| [deadline.kind, deadline.record.id] }
      OVERDUE.each { |kind, (word, question)| flag(kind, word, question, late.select { |deadline| deadline.kind == kind }) }
    end

    private

    def flag(kind, word, question, list)
      return if list.empty?

      # Soonest first in the list, so the first is the longest overdue
      named = list.first(NAMED).map { |deadline| describe(deadline) }
      named << "#{list.size - NAMED} more" if list.size > NAMED
      @ctx.flag("high", "Needs you", "#{list.size} #{word.pluralize(list.size)} #{list.one? ? 'is' : 'are'} past the date: #{named.to_sentence}.",
                short: "#{list.size} #{word.pluralize(list.size)} #{list.one? ? 'is' : 'are'} overdue",
                actions: [["Open #{list.first.name.to_s.truncate(40)}", @ctx.deadline_path(list.first)]], key: "#{kind}_overdue")
      @ctx.ask(question) if question
    end

    # "Send the annual ESG statement to Bharat Pension Trust (Fund I, Dec 09, 2026)"
    def describe(deadline)
      "#{deadline.name.to_s.truncate(80)}#{" for #{deadline.detail}" if deadline.detail.present?} (#{deadline.fund&.name}, #{@ctx.date(deadline.date)})"
    end
  end
end
