# The "nothing in B points at A" check, run on the copied rows inside the clone's transaction (a
# problem rolls everything back). Independent of the copier's own bookkeeping: it reads the rows
# back from the database and joins every reference to what it actually points at.
#
#   1. every copied row with an entity_id is in B
#   2. no plain reference lands on a row of A
#   3. no user column holds a GP user of A
#   4. no polymorphic reference lands on a row of A, or on Entity A itself
#   5. no entity column (investor_entity_id…) holds A — else A's users would see the fund as LPs
module FundClone
  class IsolationCheck
    def initialize(cloner)
      @c = cloner
      @conn = ActiveRecord::Base.connection
      @a = cloner.source_entity_id
      @b = cloner.target_entity_id
    end

    def problems
      @c.created.flat_map do |table, ids|
        names = @c.column_names(table)
        ids.each_slice(Cloner::BATCH).flat_map { |slice| check(table, names, slice.join(",")) }
      end
    end

    private

    def check(table, names, ids)
      t = q(table)
      found = []

      # 1. the copied row itself
      if names.include?("entity_id")
        n = count("SELECT COUNT(*) FROM #{t} WHERE id IN (#{ids}) AND entity_id <> #{@b}")
        found << "#{table}: #{n} rows not in entity #{@b}" if n.positive?
      end

      names.each do |col|
        rule = @c.rule(table, col)
        c = q(col)
        case rule
        when :user, :lp_user
          # 3. A's GP users must all have become AS_USER
          n = count("SELECT COUNT(*) FROM #{t} x JOIN users u ON u.id = x.#{c} WHERE x.id IN (#{ids}) AND u.entity_id = #{@a}")
          found << "#{table}.#{col}: #{n} rows point at users of entity #{@a}" if n.positive?
        when :entity
          # 5. an LP entity column holding A
          n = count("SELECT COUNT(*) FROM #{t} WHERE id IN (#{ids}) AND #{c} = #{@a}")
          found << "#{table}.#{col}: #{n} rows hold entity #{@a}" if n.positive?
        when Array
          kind, arg = rule
          if kind == :ref
            # 2. a reference landing on A's row
            found.concat(ref_problems(table, col, arg, ids))
          else
            # 4. polymorphic: check each type present among the copied rows
            types = @conn.select_values("SELECT DISTINCT #{q(arg)} FROM #{t} WHERE id IN (#{ids}) AND #{c} IS NOT NULL").compact
            types.each do |type|
              if type == "Entity"
                n = count("SELECT COUNT(*) FROM #{t} WHERE id IN (#{ids}) AND #{q(arg)} = 'Entity' AND #{c} = #{@a}")
                found << "#{table}.#{col}: #{n} rows owned by entity #{@a}" if n.positive?
              elsif (target = type.safe_constantize&.table_name)
                found.concat(ref_problems(table, col, target, ids, "#{q(arg)} = #{@conn.quote(type)}"))
              end
            end
          end
        end
      end
      found
    end

    def ref_problems(table, col, target, ids, extra = nil)
      return [] unless @conn.table_exists?(target) && @c.column_names(target).include?("entity_id")

      cond = extra ? " AND x.#{extra}" : ""
      n = count("SELECT COUNT(*) FROM #{q(table)} x JOIN #{q(target)} r ON r.id = x.#{q(col)} " \
                "WHERE x.id IN (#{ids})#{cond} AND r.entity_id = #{@a}")
      n.positive? ? ["#{table}.#{col}: #{n} rows point at #{target} rows of entity #{@a}"] : []
    end

    def count(sql) = @conn.select_value(sql).to_i

    def q(name) = @conn.quote_column_name(name)
  end
end
