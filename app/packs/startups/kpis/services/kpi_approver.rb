class KpiApprover
  # What a bulk approval reads once for all its ids: the KPIs, and the approved rows they may overwrite.
  # E.g. approving 600 uploaded KPIs read each KPI, its twin, its entity and its report one at a time.
  class Batch
    PRELOADS = %i[entity kpi_report investor_kpi_mapping].freeze

    def initialize(kpi_ids)
      @kpis = Kpi.where(id: kpi_ids).preload(PRELOADS).index_by(&:id)
      @approved = {}
      Kpi.approved.where(kpi_report_id: @kpis.values.map(&:kpi_report_id).uniq).preload(PRELOADS)
         .order(:id).each { |kpi| @approved[key(kpi)] ||= kpi }
    end

    # Falls back to find, so an unknown id raises as before
    def kpi(kpi_id)
      loaded = @kpis[kpi_id.to_i]
      loaded && !loaded.destroyed? ? loaded : Kpi.find(kpi_id)
    end

    def approved_twin(kpi)
      twin = @approved[key(kpi)]
      # An earlier approval's RAG cascade may have rewritten this row's status behind our copy
      twin.reload if twin&.investor_kpi_mapping&.rag_configured?
      twin
    end

    # A later id for the same metric must overwrite the row just approved
    def approved!(kpi)
      @approved[key(kpi)] = kpi
    end

    private

    # Names compared without case, as MySQL's collation compared them
    def key(kpi)
      [kpi.name.to_s.downcase, kpi.kpi_report_id, kpi.portfolio_company_id, kpi.entity_id]
    end
  end

  def self.call(kpi_id, user_id, batch: Batch.new([kpi_id]))
    kpi = batch.kpi(kpi_id)
    raise "KPI is already approved" if kpi.approved?

    # The existing approved KPI for the same metric/report/company
    existing_approved = batch.approved_twin(kpi)

    Kpi.transaction do
      if existing_approved
        # Overwrite the approved record with the unapproved data
        existing_approved.update!(
          value: kpi.value,
          display_value: kpi.display_value,
          notes: kpi.notes,
          investor_kpi_mapping_id: kpi.investor_kpi_mapping_id,
          # Blank included: an upload over a calculated row must not keep the calculated marker (E30)
          source: kpi.source,
          approved_by_user_id: user_id,
          approved_at: Time.zone.now
        )
        # Destroy the unapproved staging record
        kpi.destroy!
        @result_kpi = existing_approved
      else
        # No approved record existed, so just approve this one
        kpi.update!(status: :approved, approved_by_user_id: user_id, approved_at: Time.zone.now)
        @result_kpi = kpi
      end
    end

    batch.approved!(@result_kpi)
    @result_kpi
  end
end
