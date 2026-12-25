# frozen_string_literal: true

module Dr
  # Which DNS records a real recovery must change so that users reach the rebuilt site
  # (aws:dns_cutover), and what to change them to.
  #
  # The live zones do not hold one record per site. India has app, www and * as CNAMEs plus the bare
  # domain as an alias; US has only * and the bare domain. So the rule is: every record that points at
  # the load balancer the app uses NOW moves to the new one, keeping its own type. Adding an A record
  # for app beside its CNAME, as this did before, is refused by Route 53.
  #
  # Pure: works on the records as `aws route53 list-resource-record-sets` returns them.
  module DnsSwitch
    TYPES = %w[A AAAA CNAME].freeze

    module_function

    # The load balancer (or server) a host is sent to now: its own record, else the wildcard's, as DNS
    # itself decides. nil when neither exists.
    def target_of(records, host)
      wildcard = "\\052.#{host.split('.', 2).last}" # Route 53 writes * as \052
      record = [host, wildcard].lazy.filter_map { |name| records.find { |r| TYPES.include?(r["Type"]) && same_name?(r["Name"], name) } }.first
      record && target(record)
    end

    # Route 53 changes that move every record on old_lb to the new load balancer
    def changes(records, old_lb:, new_lb:, new_zone_id:)
      on_old = records.select { |r| TYPES.include?(r["Type"]) && LiveStack.same_lb?(target(r), old_lb) }
      on_old.map { |record| upsert(moved(record, new_lb, new_zone_id)) }
    end

    # A record for a name that has none of its own yet: a new site, or one name taken out of the wildcard
    def create(name, new_lb:, new_zone_id:)
      upsert("Name" => "#{name}.", "Type" => "A",
             "AliasTarget" => { "DNSName" => new_lb, "HostedZoneId" => new_zone_id, "EvaluateTargetHealth" => false })
    end

    # The changes that put the zone back as it was: the old record, or a delete where there was none
    def undo(records, changes)
      changes.map do |change|
        set = change["ResourceRecordSet"]
        before = records.find { |r| r.values_at("Name", "Type", "SetIdentifier") == set.values_at("Name", "Type", "SetIdentifier") }
        before ? upsert(before) : { "Action" => "DELETE", "ResourceRecordSet" => set }
      end
    end

    def target(record)
      record.dig("AliasTarget", "DNSName") || record.dig("ResourceRecords", 0, "Value")
    end

    # Only the target changes: name, type, TTL and any routing settings stay
    def moved(record, new_lb, new_zone_id)
      return record.merge("AliasTarget" => record["AliasTarget"].merge("DNSName" => new_lb, "HostedZoneId" => new_zone_id)) if record["AliasTarget"]

      record.merge("ResourceRecords" => [{ "Value" => new_lb }])
    end

    def upsert(record)
      { "Action" => "UPSERT", "ResourceRecordSet" => record }
    end

    def same_name?(one, other)
      one.to_s.downcase.delete_suffix(".") == other.to_s.downcase.delete_suffix(".")
    end
  end
end
