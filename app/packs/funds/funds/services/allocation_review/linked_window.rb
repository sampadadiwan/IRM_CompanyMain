module AllocationReview
  # A feeder fund beside the folios through which it invests in its master fund, on one day. Answers the same
  # questions as a MoveWindow, so MoveInputs reads a rule the same way: here "moved" is how much more the feeder has.
  class LinkedWindow
    include EntryNames

    attr_reader :dates

    # @param feeder [RunFacts] the feeder's run of the period
    # @param master [RunFacts] the master's run of the period that ends on the same day
    # @param folio_ids [Array<Integer>] the feeder's commitments in the master fund
    def initialize(feeder, master, folio_ids)
      @feeder = feeder
      @master = master
      @folio_ids = folio_ids
      @dates = feeder.run.start_date..feeder.run.end_date
      @master_dates = master.run.start_date..master.run.end_date
    end

    def moved(name, measure)
      in_master, in_feeder = both(name, measure)
      in_feeder.to_d - in_master.to_d
    end

    # [in the master fund, in the feeder], nil where the fund has no such entry
    def both(name, measure = :change)
      (@both ||= {})[[key(name), measure]] ||=
        case measure
        when :running then [@master.running_total(@master_dates, name, folio_ids: @folio_ids), @feeder.running_total(@dates, name)]
        # A name totalled over time: all of it up to the day
        when :added then [@master.total_to(@dates.last, name, folio_ids: @folio_ids), @feeder.total_to(@dates.last, name)]
        else [masters[key(name)], feeders[key(name)]]
        end
    end

    def names_of_types(types) = types.empty? ? [] : @feeder.names_of_types(dates, types)

    # { portfolio company id => [in the master fund, in the feeder] } of a name
    def by_company(name, measure)
      running = measure == :running
      sums = [@master.amounts_by_company(@master_dates, name, running:, folio_ids: @folio_ids), @feeder.amounts_by_company(dates, name, running:)]
      (sums[0].keys | sums[1].keys).index_with { |id| sums.map { |side| side[id] } }
    end

    private

    def feeders = @feeders ||= noted(@feeder.totals_between(dates))
    def masters = @masters ||= noted(@master.totals_between(@master_dates, folio_ids: @folio_ids))
    def read_names = [feeders, masters]
  end
end
