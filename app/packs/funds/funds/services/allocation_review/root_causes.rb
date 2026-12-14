module AllocationReview
  # Hundreds of odd entries usually start at one formula or one blank field. Given which folios look wrong at
  # which formula, keeps only the formulas where the trouble starts, and says what those folios have in common.
  #
  # A formula is a ROOT for a folio when nothing it reads is also odd for that folio; otherwise it is a
  # KNOCK-ON of the formula it read. Example: Management Fees is zero for 3 folios, and Net Income, NAV and
  # Carry are out of line for the same 3. Only Management Fees is a root; the other three read it.
  class RootCauses
    # symptoms: { formula id => { commitment id => { kind: :zero, cents: money it is out by } } }
    def initialize(facts, symptoms)
      @facts = facts
      @symptoms = symptoms.reject { |_, folios| folios.empty? }
      @by_id = facts.formulas.index_by(&:id)
    end

    # How much two groups of folios must differ in a value for it to be named as the cause
    SEPARATES = 0.9
    SAMPLE = 50
    MAX_KNOCK_ON = 12
    MAX_FOLIOS = 5

    # @return [Array<Hash>] largest first
    def call
      roots = find_roots
      parts = roots.flat_map { |formula_id, folios| folios.group_by { |id| @symptoms[formula_id][id][:kind] }.map { |kind, ids| [formula_id, kind, ids.sort] } }
      # The same folios odd in the same way at several formulas have one explanation: said once, at the first of them
      parts.group_by { |_, kind, ids| [kind, ids] }.map { |(kind, ids), same| cause(same.map(&:first), kind, ids) }
           .sort_by { |cause| [-cause["cents"].to_d, -cause["folios_affected"], cause["sequence"].to_i] }
    end

    # { consumer formula id => producer formula ids }: what each rule reads of this run, this period
    def self.producers(facts)
      graph = FundFormulaDependencyGraph.new(facts.formulas)
      reads = Hash.new { |hash, id| hash[id] = Set.new }
      # "@field" reads
      graph.edges.each { |edge| reads[edge.consumer.id] << edge.producer.id }
      # Reads by entry name, inside helpers and filters
      facts.formulas.each do |formula|
        scan = FormulaReferenceScanner.new(formula.formula).call
        names = scan.helper_calls.filter_map(&:name) + scan.name_filters + scan.named_reads.select(&:same_period?).map(&:name)
        names.uniq.each do |name|
          producer = facts.formula_for(name)
          reads[formula.id] << producer.id if producer && producer.id != formula.id
        end
      end
      reads
    end

    private

    def find_roots
      reads = self.class.producers(@facts)
      @root_of = {}
      roots = Hash.new { |hash, id| hash[id] = [] }
      # In run order, so everything a formula reads has been placed before it
      @facts.formulas.each do |formula|
        (@symptoms[formula.id] || {}).each_key do |commitment_id|
          producer = reads[formula.id].select { |id| @root_of.key?([id, commitment_id]) }.min_by { |id| @by_id[id]&.sequence.to_i }
          if producer
            @root_of[[formula.id, commitment_id]] = @root_of[[producer, commitment_id]]
          else
            @root_of[[formula.id, commitment_id]] = formula.id
            roots[formula.id] << commitment_id
          end
        end
      end
      roots
    end

    def cause(formula_ids, kind, commitment_ids)
      formula = formula_ids.map { |id| @by_id[id] }.min_by { |candidate| candidate.sequence.to_i }
      formula_id = formula.id
      knock_on = @root_of.select { |(id, commitment_id), root| formula_ids.include?(root) && formula_ids.exclude?(id) && commitment_ids.include?(commitment_id) }
                         .keys.map(&:first).uniq
      # The largest one's: amounts of different figures do not add up to anything
      cents = formula_ids.map { |root| commitment_ids.sum { |id| @symptoms[root][id][:cents].to_d.abs } }.max
      { "kind" => kind.to_s, "formula_id" => formula_id, "sequence" => formula.sequence, "formula" => formula.name,
        "also_at" => (formula_ids - [formula_id]).map { |id| @by_id[id].name }.first(MAX_KNOCK_ON), "also_at_count" => formula_ids.size - 1,
        # How many had a normal figure of this name in the period before
        "normal_before" => commitment_ids.count { |id| @symptoms[formula_id][id][:normal_before] },
        "folios_affected" => commitment_ids.size, "folio_ids" => commitment_ids.first(MAX_FOLIOS),
        # Out by how much, against what the other folios' rate would give
        "cents" => cents.positive? ? cents.round(2).to_s : nil,
        "in_common" => in_common(formula, commitment_ids), "knock_on_count" => knock_on.size,
        "knock_on" => knock_on.filter_map { |id| @by_id[id]&.name }.first(MAX_KNOCK_ON) }
    end

    # What the affected folios have that the others do not: { "what" => "Fee rate pct", "theirs" => "blank",
    # "others" => "2.0" }, or nil when nothing separates them
    def in_common(formula, affected)
      others = @facts.folios.keys - (@symptoms[formula.id] || {}).keys
      return nil if others.empty?

      theirs = traits(formula, affected.first(SAMPLE))
      peers = traits(formula, others.first(SAMPLE))
      theirs.keys.union(peers.keys).filter_map { |trait| separates(trait, theirs[trait], peers[trait], affected, others) }.max_by { |found| found["score"] }
    end

    # One value held by nearly all the affected folios and hardly any of the others
    def separates(trait, theirs, peers, affected, others)
      value, count = (theirs || []).tally.max_by(&:last)
      return nil unless count

      share = count.to_f / [affected.size, SAMPLE].min
      elsewhere = (peers || []).count(value).to_f / [others.size, SAMPLE].min
      return nil if share < SEPARATES || elsewhere > 1 - SEPARATES

      { "what" => trait, "theirs" => value, "others" => (peers || []).tally.max_by(&:last)&.first, "score" => (share - elsewhere).round(3) }
    end

    # { trait => [value per folio] }. Custom fields only when this rule's text names them: that keeps the
    # comparison to inputs of the figure, and personal details out of it.
    def traits(formula, commitment_ids)
      fields = CapitalCommitment.where(id: commitment_ids).pluck(:id, :json_fields).to_h
      keys = fields.values.flat_map { |json| json.to_h.keys }.uniq.select { |key| formula.formula.to_s.match?(/\b#{Regexp.escape(key)}\b/) }
      result = Hash.new { |hash, trait| hash[trait] = [] }
      commitment_ids.each do |id|
        folio = @facts.folios[id]
        next unless folio

        result["Unit type"] << (folio.unit_type.presence || "blank")
        result["Joined during the period"] << (folio.commitment_date && folio.commitment_date > @facts.run.start_date ? "yes" : "no")
        result["Committed amount"] << (folio.committed_cents.to_d.zero? ? "zero" : "above zero")
        result["Invests through a feeder fund"] << (folio.feeder_fund_id ? "yes" : "no")
        keys.each { |key| result[RunFacts.words(key)] << (fields[id].to_h[key].to_s.truncate(40).presence || "blank") }
      end
      result
    end
  end
end
