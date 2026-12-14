# lib/tasks/aws_waf_health_check.rake
#
# Let uptime monitors (Better Stack) reach /health_check/* through the AWS WAF,
# by exempting those paths from the AnonymousIpList managed rule group ONLY.
#
#   bundle exec rake "aws:waf_health_check_exemption[production.us]"             # DRY RUN (default)
#   EXECUTE=1 bundle exec rake "aws:waf_health_check_exemption[production.us]"   # apply
#   REVERT=1 EXECUTE=1 bundle exec rake "aws:waf_health_check_exemption[production.us]"  # undo
#   REGIONS=us-east-1 bundle exec rake "aws:waf_health_check_exemption[production.us]"   # one region only
#
# WHY THIS EXISTS
#   Better Stack probes app.caphive.us from data-centre IPs (e.g. 172.104.157.4,
#   Linode/Akamai). US-Web-ACL runs AWS-AWSManagedRulesAnonymousIpList, whose
#   HostingProviderIPList sub-rule blocks EVERY request from a hosting provider,
#   so the probes got a WAF 403 before reaching nginx. Seen 2026-12-06 in
#   get-sampled-requests:
#     172.104.157.4  /health_check/db_check.json
#     AWS#AWSManagedRulesAnonymousIpList#HostingProviderIPList
#   The app logs on both US boxes had no Better Stack request since at least
#   September; browsers on home/office ISPs passed, which is why it "worked".
#   production.in's monitors are green, so IN does not need this.
#
# WHAT IT CHANGES
#   One thing: a scope-down statement on the AnonymousIpList rule, so the rule
#   only evaluates requests whose path does NOT start with /health_check/.
#     - The other managed rules (CommonRuleSet, KnownBadInputs, SQLi,
#       AmazonIpReputationList) still inspect /health_check/* requests.
#     - Rack::Attack's throttles and 404 blocklist still apply in the app.
#     - Everything else on the site stays blocked for hosting-provider IPs.
#   The path is URL-decoded and then path-normalised before the prefix test, so
#   "/health_check/../users/sign_in" or "/health_check/%2e%2e/..." is judged as
#   the path it really resolves to and is NOT exempted.
#   Not chosen: an IP-set allow rule for Better Stack's published IPs — tighter,
#   but it silently breaks again whenever Better Stack adds probe locations.
#   Not chosen: overriding HostingProviderIPList to Count — that lets the
#   scanners in the same sample (.env / phpinfo probes) through site-wide.
#
# SAFETY
#   - Dry run by default; the only mutating call (update_web_acl) goes through
#     .act, so without EXECUTE=1 nothing can be modified.
#   - env_name must be a known env and the STS account must match it.
#   - The ACL is read and written back whole (WAF has no per-rule update), with
#     its lock token: if anyone edits the ACL in between, AWS refuses the write
#     (WAFOptimisticLockException) and the task stops — re-run it.
#   - An existing scope-down that is NOT ours is never overwritten: the task
#     stops and prints it, for a human to merge.
#   - ACLs managed by Firewall Manager are refused (FMS would revert the edit).
#   - US-Web-ACL is not in IRM-Infra (Pulumi), so no pulumi up reverts this.
#   - Reversible: REVERT=1 removes the scope-down, only if it is exactly ours.
#
# AFTER RUNNING
#   Unpause the US monitors in Better Stack. Within a few minutes the US app
#   logs should show "Started GET \"/health_check/..." from non-office IPs, and
#   get-sampled-requests on AWS-AWSManagedRulesAnonymousIpList should stop
#   listing /health_check/ paths.

module AwsWafHealthCheck
  module_function

  # The managed rule group to exempt health checks from. Matched by the AWS
  # group name, not our rule name, so a renamed rule is still found.
  RULE_GROUP_NAME = "AWSManagedRulesAnonymousIpList".freeze

  # The path prefix the exemption covers — every route in config/routes/misc.rb
  # under /health_check/ (db, disk, replication, elastic, redis, xirr, ...).
  PATH_PREFIX = "/health_check/".freeze

  # Same env => account/regions map as aws_tls_policy.rake. us-east-2 is listed
  # for production.us so a DR ALB, if one exists, is covered; regions with no
  # ALB are a no-op.
  ENV_TARGETS = {
    "staging.in" => { account: "174852986003", regions: %w[ap-south-1 ap-south-2] },
    "production.in" => { account: "825199636520", regions: %w[ap-south-1 ap-south-2] },
    "production.us" => { account: "825199636520", regions: %w[us-east-1 us-east-2] }
  }.freeze

  def execute? = ENV["EXECUTE"].present?

  def revert? = ENV["REVERT"].present?

  # Every mutating call funnels through here so DRY RUN can't possibly mutate.
  def act(description)
    if execute?
      yield
      puts "  ✅ #{description}"
    else
      puts "  [dry-run] would #{description}"
    end
  end

  def guard!(env_name, account)
    abort "❌ env_name is required, e.g. rake \"aws:waf_health_check_exemption[production.us]\"" if env_name.blank?
    target = ENV_TARGETS[env_name]
    abort "❌ unknown env '#{env_name}' — expected one of #{ENV_TARGETS.keys.join(', ')}" if target.nil?
    return if target[:account] == account

    abort "❌ #{env_name} lives in account #{target[:account]} but these credentials are account #{account} — " \
          "export the right env's AWS keys before re-running"
  end

  def regions_for(env_name)
    # REGIONS narrows the sweep (e.g. primary only)
    return ENV["REGIONS"].split(",").map(&:strip) if ENV["REGIONS"].present?

    ENV_TARGETS.fetch(env_name)[:regions]
  end

  # The scope-down we add: "path does NOT start with /health_check/".
  # NOT, because a scope-down says which requests the rule group DOES evaluate.
  # URL_DECODE first, then NORMALIZE_PATH, so encoded or ../ paths that only
  # look like /health_check/ are compared as the path they really resolve to.
  def exemption_statement
    {
      not_statement: {
        statement: {
          byte_match_statement: {
            search_string: PATH_PREFIX,
            field_to_match: { uri_path: {} },
            text_transformations: [
              { priority: 0, type: "URL_DECODE" },
              { priority: 1, type: "NORMALIZE_PATH" }
            ],
            positional_constraint: "STARTS_WITH"
          }
        }
      }
    }
  end

  # True when a scope-down returned by AWS is the one we write. AWS echoes
  # search_string back as bytes, so compare it as a string; everything else
  # compares as plain hashes.
  def ours?(scope_down)
    return false if scope_down.nil?

    normalise = lambda do |h|
      bm = h.dig(:not_statement, :statement, :byte_match_statement)
      bm ? h.deep_merge(not_statement: { statement: { byte_match_statement: { search_string: bm[:search_string].to_s } } }) : h
    end
    normalise.call(scope_down.to_h) == normalise.call(exemption_statement)
  end

  # Web ACLs attached to the application load balancers in one region, deduped
  # (several ALBs can share one ACL). Returns [[acl_summary, [alb names]], ...].
  def acls_in_region(elb, waf)
    albs = elb.describe_load_balancers.load_balancers.select { |lb| lb.type == "application" }
    by_arn = {}
    albs.each do |lb|
      # nil web_acl means no WAF on this ALB — nothing to exempt there
      acl = waf.get_web_acl_for_resource(resource_arn: lb.load_balancer_arn).web_acl
      next if acl.nil?

      (by_arn[acl.arn] ||= [acl, []])[1] << lb.load_balancer_name
    end
    by_arn.values
  end

  # The parameters update_web_acl accepts, read from the SDK's own API model, so
  # read-only fields get_web_acl returns (arn, capacity, label_namespace, the
  # Firewall Manager fields, ...) are dropped and any field AWS adds later is
  # carried through instead of being silently wiped by our write.
  def update_params(web_acl, lock_token, rules)
    allowed = Aws::WAFV2::Client.api.operation(:update_web_acl).input.shape.member_names
    params = web_acl.to_h.merge(scope: "REGIONAL", rules: rules, lock_token: lock_token).slice(*allowed)
    # get_web_acl returns description: "" for an ACL with no description, but
    # update_web_acl rejects "" (min length 1) — seen on US-Web-ACL 2026-12-06.
    # Omitting the field is how "no description" is written back.
    drop_empty_strings(params)
  end

  # Remove "" values at any depth. Only empty STRINGS go: empty hashes are
  # meaningful in WAF (allow: {}, none: {}, uri_path: {}) and must stay.
  def drop_empty_strings(value)
    case value
    when Hash then value.each_with_object({}) { |(k, v), h| h[k] = drop_empty_strings(v) unless v == "" }
    when Array then value.map { |v| drop_empty_strings(v) }
    else value
    end
  end

  # Plan and (with EXECUTE=1) apply the change to one ACL. Returns a short
  # status symbol so the caller can report and fail on :refused.
  def apply_acl(waf, summary, alb_names)
    resp = waf.get_web_acl(name: summary.name, scope: "REGIONAL", id: summary.id)
    web_acl = resp.web_acl
    puts "  #{web_acl.name} (on #{alb_names.join(', ')})"

    # Firewall Manager owns these and would put its own copy back
    if web_acl.managed_by_firewall_manager
      puts "    ❌ managed by Firewall Manager — change it there, not here"
      return :refused
    end

    rules = web_acl.rules.map(&:to_h)
    rule = rules.find { |r| r.dig(:statement, :managed_rule_group_statement, :name) == RULE_GROUP_NAME }
    if rule.nil?
      puts "    (no #{RULE_GROUP_NAME} rule — nothing to exempt)"
      return :absent
    end

    group = rule[:statement][:managed_rule_group_statement]
    current = group[:scope_down_statement]
    puts "    rule #{rule[:name]} (priority #{rule[:priority]}): scope-down #{current ? 'present' : 'none'}"

    if revert?
      # Undo: remove the scope-down, but only one this task wrote
      return say(:no_change, "no scope-down — already reverted") if current.nil?

      unless ours?(current)
        puts "    ❌ the scope-down is not ours — refusing to remove it:\n#{JSON.pretty_generate(current)}"
        return :refused
      end
      group.delete(:scope_down_statement)
      description = "remove the #{PATH_PREFIX} exemption from #{rule[:name]} on #{web_acl.name}"
    else
      # Apply: add our scope-down, never overwrite someone else's
      return say(:no_change, "already exempts #{PATH_PREFIX} — no change") if ours?(current)

      if current
        puts "    ❌ a different scope-down already exists — merge by hand:\n#{JSON.pretty_generate(current)}"
        return :refused
      end
      group[:scope_down_statement] = exemption_statement
      description = "exempt #{PATH_PREFIX} from #{rule[:name]} on #{web_acl.name}"
    end

    act(description) do
      waf.update_web_acl(update_params(web_acl, resp.lock_token, rules))
    rescue Aws::WAFV2::Errors::WAFOptimisticLockException
      abort "❌ #{web_acl.name} changed while this task ran — nothing written, re-run it"
    end
    execute? ? verify!(waf, summary) : :planned
  end

  # Read the ACL back after the write and confirm the rule is in the state we
  # asked for, so a silent no-op cannot exit 0 looking like success.
  def verify!(waf, summary)
    rules = waf.get_web_acl(name: summary.name, scope: "REGIONAL", id: summary.id).web_acl.rules.map(&:to_h)
    rule = rules.find { |r| r.dig(:statement, :managed_rule_group_statement, :name) == RULE_GROUP_NAME }
    scope_down = rule.dig(:statement, :managed_rule_group_statement, :scope_down_statement)
    ok = revert? ? scope_down.nil? : ours?(scope_down)
    puts "    #{ok ? '✅' : '❌'} read back: scope-down #{scope_down ? 'present' : 'none'}"
    ok ? :changed : :refused
  end

  def say(status, message)
    puts "    #{message}"
    status
  end
end

namespace :aws do
  desc "Exempt /health_check/ from the WAF AnonymousIpList rule so uptime monitors get through (ENV: EXECUTE, REVERT, REGIONS)"
  # rubocop:disable Rails/RakeEnvironment -- as in aws:tls_policy: a bare
  # :environment prerequisite resolves to aws:environment inside this namespace.
  task :waf_health_check_exemption, [:env_name] do |_t, args|
    Rake::Task["environment"].invoke
    # aws:environment loads .env.<env> and that env's AWS keys from its credentials
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(args[:env_name])
    require "aws-sdk-elasticloadbalancingv2"
    require "aws-sdk-wafv2"

    # Refuse to run against the wrong account before reading anything else
    ident = Aws::STS::Client.new(region: "us-east-1").get_caller_identity
    AwsWafHealthCheck.guard!(args[:env_name], ident.account)

    mode = AwsWafHealthCheck.execute? ? "EXECUTE" : "DRY RUN"
    action = AwsWafHealthCheck.revert? ? "REVERT" : "APPLY"
    puts "== aws:waf_health_check_exemption [#{args[:env_name]}] account #{ident.account} — #{action}, #{mode} =="

    statuses = AwsWafHealthCheck.regions_for(args[:env_name]).flat_map do |region|
      puts "\n-- #{region} --"
      elb = Aws::ElasticLoadBalancingV2::Client.new(region: region)
      waf = Aws::WAFV2::Client.new(region: region)
      acls = AwsWafHealthCheck.acls_in_region(elb, waf)
      puts "  (no web ACL on any application load balancer in #{region})" if acls.empty?
      acls.map { |summary, albs| AwsWafHealthCheck.apply_acl(waf, summary, albs) }
    end

    # A refused ACL (foreign scope-down, FMS, failed read-back) must not exit 0
    abort "\n❌ one or more web ACLs were not changed — see ❌ above" if statuses.include?(:refused)
    puts(AwsWafHealthCheck.execute? ? "\n== done ==" : "\n== dry run complete — re-run with EXECUTE=1 to apply ==")
  end
  # rubocop:enable Rails/RakeEnvironment
end
