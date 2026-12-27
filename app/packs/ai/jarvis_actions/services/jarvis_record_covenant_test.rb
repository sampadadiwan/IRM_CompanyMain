# frozen_string_literal: true

# The result of a covenant test, as its popup saves it (LoanCovenantRecorder). The server decides pass or breach from the figure.
# A result already recorded is corrected on the loan's page, and so is one that needs a document chosen.
class JarvisRecordCovenantTest < JarvisLoanAction
  include JarvisLoanCovenantValues

  KEY = "record_covenant_test"
  LABEL = "Record a covenant result"
  ABOUT = "records the result of a covenant test that is due. Covenants that need a document accepted, and corrections, are done on the loan's page."
  ANSWERS = { "kept" => "kept", "broken" => "broken", "can't be tested" => "untestable" }.freeze
  FIELDS = [
    LOAN,
    Field.new(name: "covenant", type: "line", label: "Covenant", about: "its name, from the loans lookup (about one_loan)", required: true),
    Field.new(name: "test_date", type: "date", label: "Test date", about: "YYYY-MM-DD. Leave out for the one that is due"),
    Field.new(name: "figure", type: "number", label: "Figure", about: "for a covenant with a limit: the figure itself"),
    Field.new(name: "answer", type: "list", label: "Answer", about: "for a promise, or when it can't be tested", in: ANSWERS.keys),
    Field.new(name: "fix_by", type: "date", label: "Fix by", about: "YYYY-MM-DD, only for a breach"),
    Field.new(name: "note", type: "text", label: "Note", about: "how it is known, or why it can't be tested")
  ].freeze

  def problem
    return loan_problem || covenant_problem if loan_problem || covenant_problem
    return "#{covenant.name} asks for a document. Accept it on the loan's page." if covenant.kind == "document"
    return "Give the figure for #{covenant.name}, or say it can't be tested." if covenant.kind == "figure" && inputs["figure"].nil? && inputs["answer"] != "can't be tested"
    return "#{covenant.name} is a promise: say if it was kept or broken." if covenant.kind == "confirmation" && inputs["answer"].nil?
    return "#{day(test_on)} already has a result. Correct it on the loan's page." if answered.include?(test_on)

    refused_by { LoanCovenantRecorder.call(LoanCovenant.find(covenant.id), sent, user:) }
  end

  def preview
    outcome = LoanCovenantRecorder.preview(covenant, sent, user:)
    breach = outcome.result == "breach"
    { "icon" => "shield", "tone" => breach ? "amber" : "blue", "title" => "Record #{covenant.name}: #{LoanCovenantList::RESULTS.fetch(outcome.result).downcase}", "desc" => "#{loan.name}, tested on #{day(test_on)}",
      "notes" => [figure_words(outcome), ("To be fixed by #{day(on('fix_by'))}." if breach && inputs["fix_by"]), ("Your firm's loan team is emailed about the breach. The borrower is not." if breach), inputs["note"]&.truncate(300)].compact,
      "sources" => [loan_source, source(covenant.name, LOOKED_UP), heard("The result"), (source("The test date", "the one that is due") unless inputs["test_date"])].compact }
  end

  def apply
    result = LoanCovenantRecorder.call(covenant, sent, user:)
    done!(result)
    result.test
  end

  # The limit it is judged by, and the date it is for
  def figures
    outcome = LoanCovenantRecorder.preview(covenant, sent, user:)
    { "on" => test_on.to_s, "result" => outcome.result, "limit" => outcome.limit.to_s, "warning" => outcome.warning.to_s }
  end

  def subject = "LoanCovenant:#{inputs['loan_id']}:#{inputs['covenant'].to_s.downcase}"

  private

  def one_at_a_time? = false

  # "Can't be tested" is an answer too, though the loan's page goes on listing that date
  def answered = @answered ||= covenant.loan_covenant_tests.where(current: true).where.not(result: "missing").pluck(:test_on)

  def test_on = on("test_date") || (LoanCovenantRecorder.open_dates(covenant) - answered).first || covenant.next_test_on

  def sent
    # A date marked "missing" is filled in, never corrected here
    gap = covenant.loan_covenant_tests.find_by(test_on:, current: true, result: "missing")
    answer = covenant.kind == "figure" && inputs["figure"] ? "figure" : ANSWERS[inputs["answer"]]
    { test_on: test_on&.iso8601, answer:, value: inputs["figure"], fix_by: inputs["fix_by"], note: inputs["note"], replaces: gap&.id }
  end

  def figure_words(outcome)
    return unless outcome.value

    figure = ->(value) { LoanCovenantLimit.text(value, covenant.unit, loan.currency) }
    "#{figure.call(outcome.value)} against a limit of #{covenant.compare.humanize.downcase} #{figure.call(outcome.limit)}."
  end
end
