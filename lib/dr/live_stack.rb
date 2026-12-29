# frozen_string_literal: true

module Dr
  # Refuses to run a DR drill or rebuild against the stack that is serving users
  # (openspec fix-dr-drill-safety).
  #
  # aws:dr_drill and aws:setup_infra take the region as an argument. Given the LIVE region they
  # would run `pulumi up` on the live stack, the restore would delete the live database's files,
  # and TEARDOWN=true would then destroy the stack. Two independent signs say "this is live":
  # - the region is the environment's home region (AWS_REGION in its .env);
  # - the app's DNS record points at this stack's load balancer - which is also true of the DR
  #   region after a real failover, when the home region in .env no longer tells the truth.
  #
  # Pure: callers look up DNS and the stack's load balancer (AwsUtils#dr_live_stack_guard!).
  module LiveStack
    # allowed: may the run proceed? message: the operator-facing reason.
    Result = Data.define(:allowed, :message)

    module_function

    # dns_target / stack_alb: a load balancer's DNS name, nil when there is none, or :unknown when
    # the lookup failed. override: ALLOW_LIVE_STACK, which must name the exact stack.
    def check(stack_name:, region:, home_region:, dns_target:, stack_alb:, drill:, override: nil)
      reasons = []
      # X1 - the environment's own region
      reasons << "#{region} is this environment's live region (AWS_REGION)" if region.to_s == home_region.to_s
      # X2 - users are being sent to this stack right now, whatever the region is called
      reasons << "users are being sent to this stack: the app's DNS points at its load balancer" if same_lb?(dns_target, stack_alb)

      return refuse_or_override(stack_name, reasons, drill, override) if reasons.any?
      # H1 - looked, and it is not live
      return Result.new(true, "#{stack_name} is not serving users") unless [dns_target, stack_alb].include?(:unknown)

      # X3 - a drill can always wait until we can tell
      return Result.new(false, "could not tell whether #{stack_name} is serving users (DNS or stack lookup failed) - a drill does not guess") if drill

      # E2 - a real disaster is when lookups fail; never block the recovery on one
      Result.new(true, "⚠️  could not tell whether #{stack_name} is serving users (DNS or stack lookup failed) - continuing, this is a recovery")
    end

    # Route 53 stores an alias as "dualstack.<name>." in any case; Pulumi reports "<name>".
    def same_lb?(one, other)
      names = [one, other].map { |n| n.is_a?(String) ? n.strip.downcase.delete_suffix(".").delete_prefix("dualstack.") : "" }
      !names.first.empty? && names.uniq.one?
    end

    def refuse_or_override(stack_name, reasons, drill, override)
      why = reasons.join("; ")
      # A drill never has a reason to touch the live stack, so it has no override
      return Result.new(false, "refusing to drill #{stack_name}: #{why}. This would delete the live database") if drill
      # E1 - rebuilding in place (US has no DR region) is legitimate, but must be said out loud
      return Result.new(true, "⚠️  ALLOW_LIVE_STACK=#{stack_name} - rebuilding although #{why}") if override.to_s == stack_name

      Result.new(false, "refusing to rebuild #{stack_name}: #{why}. This would delete the live database. " \
                        "If you really mean to rebuild it in place, set ALLOW_LIVE_STACK=#{stack_name}")
    end
  end
end
