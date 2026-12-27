# lib/tasks/fund_ratios_latest.rake
#
# Puts the `latest` mark back on funds whose real (Default scenario) ratios carry none, so they show again on the
# screens that read only the latest ratios (fund cards, dashboards, report widgets).
#
#   bin/rails fund_ratios:repair_latest                      # DRY RUN (default): lists the funds, writes nothing
#   EXECUTE=1 bin/rails fund_ratios:repair_latest            # marks them
#   FUND_ID=34 bin/rails fund_ratios:repair_latest           # one fund only
#   ENTITY_ID=12 bin/rails fund_ratios:repair_latest         # one firm only
#
# WHY THIS EXISTS
#   Publishing a what-if dated to its horizon used to clear the mark on the fund's real ratios (FundRatio.update_latest,
#   fixed with this task), and a fund with undated scenario ratios made that method fail before it marked anything.
#
# WHAT CHANGES
#   Only the `latest` column, only on Default rows no scenario or run wrote, and only on the newest date of a fund where
#   not one such row is marked. No ratio is recalculated. Funds with a mark on an older date, or on two dates, are listed
#   and left alone. Resumable: a repaired fund is not selected again.
#
# WHERE TO RUN IT
#   On an app box after the deploy. IN and US separately (independent environments). Read the dry run first.
namespace :fund_ratios do
  desc "Mark the newest real ratios as latest on funds where none are (dry run unless EXECUTE=1; FUND_ID, ENTITY_ID)"
  task repair_latest: :environment do
    execute = ENV["EXECUTE"] == "1"

    # The fund's real ratios: Default, dated, and not written by a scenario or a cross-fund run
    real = FundRatio.default.where(computation_context_type: nil).where.not(fund_id: nil).where.not(end_date: nil)
    real = real.where(fund_id: ENV["FUND_ID"]) if ENV["FUND_ID"].present?
    real = real.where(entity_id: ENV["ENTITY_ID"]) if ENV["ENTITY_ID"].present?

    # Two grouped reads for all funds: each one's newest date, and the dates that carry the mark
    newest = real.group(:fund_id).maximum(:end_date)
    marked = real.latest.distinct.pluck(:fund_id, :end_date).group_by(&:first).transform_values { |rows| rows.map(&:last) }
    names = Fund.where(id: newest.keys).pluck(:id, :name).to_h

    # Marked, but not on the newest date alone: only reported
    marked.each do |fund_id, dates|
      puts "LEFT ALONE  fund #{fund_id} #{names[fund_id]}: marked on #{dates.sort.join(', ')}, newest #{newest[fund_id]}" if dates != [newest[fund_id]]
    end

    unmarked = newest.except(*marked.keys)
    rows = unmarked.sum do |fund_id, date|
      scope = real.where(fund_id:, end_date: date)
      count = execute ? scope.update_all(latest: true) : scope.count
      puts "#{execute ? 'MARKED' : 'WOULD MARK'}  fund #{fund_id} #{names[fund_id]}: #{count} ratios of #{date}"
      count
    end

    puts "#{execute ? 'Done' : 'Dry run, nothing written'}: #{unmarked.size} of #{newest.size} funds, #{rows} ratios"
  end
end
