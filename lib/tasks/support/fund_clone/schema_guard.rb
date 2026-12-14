# Schema-only drift guard for FundClone, run before anything is copied (no data queries — safe on prod).
#
#   Outgoing: every column of every copyable table has a rule in Plan, and every plain reference
#             points at a table the clone copies (else it must be classified :null / :keep / :user).
#   Incoming: every other table that can point at a copyable table — by column name or through a
#             polymorphic pair — is either copied (Plan::CHILD / POLY_CHILD) or listed in
#             Plan::SKIP_INCOMING with a reason. A new table referencing, say, capital_commitments
#             therefore stops the task until someone decides whether a demo copy needs it.
module FundClone
  class SchemaGuard
    def initialize(copyable)
      @copyable = copyable
      @conn = ActiveRecord::Base.connection
    end

    def problems
      outgoing + incoming
    end

    def outgoing
      @copyable.flat_map do |t|
        next ["#{t}: table does not exist"] unless @conn.table_exists?(t)

        names = @conn.columns(t).map(&:name)
        names.filter_map do |c|
          r = Plan.rule_for(t, c, names, @copyable)
          if r.nil?
            "#{t}.#{c}: unclassified"
          elsif r.is_a?(Array) && r[0] == :ref && @copyable.exclude?(r[1])
            "#{t}.#{c}: points at #{r[1]}, which is not copied — classify it in plan.rb"
          end
        end
      end
    end

    def incoming
      skipped = Plan::SKIP_INCOMING.keys + Plan::SKIP_FUND_TABLES.keys
      (@conn.tables - @copyable - skipped).sort.filter_map do |t|
        next if t.match?(Plan::SKIP_FUND_TABLE_PATTERN)

        names = @conn.columns(t).map(&:name)
        refs = names.select do |c|
          # A polymorphic pair can point at anything, including copied rows
          poly = c.end_with?("_id") && names.include?(c.sub(/_id\z/, "_type"))
          target = Plan::ALIASES[c] || (c.end_with?("_id") && c.delete_suffix("_id").pluralize)
          poly || @copyable.include?(target)
        end
        "#{t} (#{refs.join(', ')}): refers to copied rows but is neither copied nor in Plan::SKIP_INCOMING" if refs.any?
      end
    end
  end
end
