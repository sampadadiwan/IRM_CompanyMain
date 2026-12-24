# frozen_string_literal: true

module Dr
  # Reads the drill log (docs/operations/dr/dr_drills.md) for aws:dr_readiness.
  #
  # Rows written since 2026-11-08 carry an extra Teardown cell. The old inline parser accepted
  # exactly 7 cells, so every newer drill was silently ignored (openspec fix-dr-drill-safety).
  module DrillLog
    module_function

    # Time of the newest PASSED drill for this stack and variant, or nil if there is none.
    def last_passed(log_text, stack:, variant:)
      log_text.to_s.lines.filter_map do |line|
        # | Date | Stack | Variant | Region | Result | Rebuild | Branch | [Teardown] |
        date, row_stack, row_variant, _region, result = line.split("|").drop(1).map(&:strip)
        next unless result == "PASSED" && row_stack == stack && row_variant == variant

        begin
          Time.parse(date)
        rescue ArgumentError
          nil # a hand-edited date must not hide the other rows
        end
      end.max
    end
  end
end
