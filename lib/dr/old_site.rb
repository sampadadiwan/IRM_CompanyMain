# frozen_string_literal: true

module Dr
  # Stopping the site users have left (aws:dr_stop_old_site, run by a person, never by the recovery itself).
  # A lost region comes back by itself, and its servers would then send email and run timed jobs from old
  # data beside the new site.
  #
  # Stopped, never deleted: their disks hold the last minutes that no backup caught.
  # Pure: callers describe the servers, ask DNS and stop them.
  module OldSite
    # In the order to stop them: nothing may be left writing when the database goes
    WEB = %w[AppServer].freeze
    DATABASE = %w[DB-Redis-ES DB-Replica].freeze
    LIVE_STATES = %w[pending running].freeze

    Server = Data.define(:id, :name, :state)
    # allowed: may they be stopped? message: why, for the operator
    Verdict = Data.define(:allowed, :message)

    module_function

    # [[app servers], [database servers]] still to stop; anything else in the region is left alone
    def to_stop(servers)
      [WEB, DATABASE].map { |names| servers.select { |s| names.include?(s.name) && LIVE_STATES.include?(s.state) } }
    end

    # users_go_to: the load balancer the site's address names, nil or :unknown
    # confirmed: the exact site name, from someone who means to stop it while users are still on it
    def check(site_name:, region:, users_go_to:, confirmed: nil)
      return Verdict.new(true, "stopping #{site_name} in #{region} although its users may still be on it, as asked") if confirmed == site_name

      unless users_go_to.is_a?(String)
        return Verdict.new(false, "could not tell where users of #{site_name} are being sent, so nothing was stopped. To stop it anyway: STOP_LIVE=#{site_name}")
      end
      # AWS puts the region in every load balancer's name
      if users_go_to.include?(".#{region}.")
        return Verdict.new(false, "users of #{site_name} are still being sent to #{region}, so nothing was stopped. To stop it anyway: STOP_LIVE=#{site_name}")
      end

      Verdict.new(true, "users of #{site_name} are no longer sent to #{region}")
    end
  end
end
