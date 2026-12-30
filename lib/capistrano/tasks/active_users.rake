require "ipaddr"
require "json"
require "shellwords"
require "time"

# Shows who is using an environment right now, e.g. before a deploy or a restart. Read only; run by hand.
#
#   bundle exec cap production_in users:active
#   MINUTES=60 bundle exec cap production_in users:active   # look further back (default 15)
#
# There is no server-side list of sessions (they live in the browser cookie), so this works from two sources:
#   1. production.log on every app server: which addresses opened a signed-in page, and when
#   2. the users table: whose latest sign-in came from that address
# The name is therefore a good guess, not proof: an office can share one address, and a phone's address changes after
# sign-in. Addresses with no match are still listed, followed by recent sign-ins from other addresses, one of whom
# they may be.
namespace :users do
  # Pages anyone can open, plus requests a browser or monitor makes by itself: none of them shows a person at work
  not_usage = "^/($|users/|two_factor|login|health_check|cable|website|assets/|core/|vendor/|modernize/)"
  # Older sign-ins than this say little about who has the address today ("remember me" lasts 2 weeks)
  match_days = 14
  # The session cookie expires after 6 idle hours (config/initializers/session_store.rb)
  recent_hours = 6

  desc "List who is using this environment now, from the logs of every app server (MINUTES=15)"
  task :active do
    minutes = Integer(ENV.fetch("MINUTES", "15"), 10)
    raise "users: MINUTES must be 1 or more" unless minutes.positive?

    # Only the opening line of a request has the address, and only its closing line has the result, so join them on the
    # request id ($1). Signed-out visitors and scanners get a 401, 404 or redirect, so only a 200 counts.
    awk = <<~'AWK'.split("\n").join(" ")
      $2 == "Started" && ($8 " " $9) >= since {
      path = $4; gsub(/"/, "", path); sub(/\?.*/, "", path);
      if (path !~ skip) { ip[$1] = $6; at[$1] = $8 "T" $9 $10; page[$1] = path } }
      $2 == "Completed" && $3 == 200 && ($1 in ip) {
      a = ip[$1]; n[a]++; if (at[$1] >= last[a]) { last[a] = at[$1]; seen[a] = page[$1] } }
      END { for (a in n) print "ACTIVE", a, n[a], last[a], seen[a] }
    AWK

    active = {}   # address => { requests:, last:, page: }, added up over the servers
    problems = [] # servers whose log could not be read
    on roles(:app), in: :sequence do |host|
      log = "#{shared_path}/log/#{fetch(:rails_env)}.log"
      output = capture("test -r #{log} && awk -v since=\"$(date -d '#{minutes} minutes ago' '+%F %T')\" " \
                       "-v skip=#{Shellwords.escape(not_usage)} #{Shellwords.escape(awk)} #{log}")
      output.lines.grep(/\AACTIVE /).each do |line|
        _, address, requests, last, page = line.split
        # The address goes into a query below, so drop anything that is not one
        next unless (IPAddr.new(address) rescue nil) # rubocop:disable Style/RescueModifier

        seen = active[address] ||= { requests: 0, last: "", page: nil }
        seen[:requests] += requests.to_i
        seen.merge!(last: last, page: page) if last > seen[:last]
      end
    rescue StandardError => e
      # Carry on with the other servers, but never let a partial answer look like a quiet site
      problems << "#{host}: #{e.message}"
    end

    # --dry-run only prints commands, so there is nothing to report
    next if fetch(:sshkit_backend) == SSHKit::Backend::Printer

    # Sent as an argument, so nothing is written on the server and the task works without being deployed first
    code = <<~RUBY.split("\n").join("; ")
      rows = ActiveRecord::Base.while_preventing_writes { u = User.left_joins(:entity); u.where(current_sign_in_ip: #{active.keys.inspect}, current_sign_in_at: #{match_days}.days.ago..).or(u.where(current_sign_in_at: #{recent_hours}.hours.ago..)).order(current_sign_in_at: :desc).pluck("users.first_name", "users.last_name", "users.email", "entities.name", "users.current_sign_in_ip", "users.current_sign_in_at") }
      puts "USERS " + rows.to_json
    RUBY
    users = []
    on primary(:app) do
      within current_path do
        with rails_env: fetch(:rails_env) do
          # Through :bundle, because capistrano-rvm sets up Ruby for `bundle` but not for `rails`
          found = capture(:bundle, :exec, :rails, :runner, Shellwords.escape(code))[/^USERS (.*)$/, 1]
          raise "users: could not read the users table" unless found

          users = JSON.parse(found)
        end
      end
    end

    person = ->((first, last, email, entity, *)) { "#{[first, last].compact.join(' ').squeeze(' ')} <#{email}>, #{entity || 'no entity'}" }
    # The logs and the database use different time zones, so show both in the time zone of whoever runs this
    clock = ->(time) { Time.parse(time).localtime.strftime("%F %H:%M") } # rubocop:disable Rails/TimeZone
    by_address = users.group_by { |user| user[4] }

    puts "\nActive in the last #{minutes} minutes: #{active.size} address(es), times in #{Time.now.zone}"
    active.sort_by { |_, seen| seen[:last] }.reverse_each do |address, seen|
      puts "  #{clock.call(seen[:last])}  #{address}  #{seen[:requests]} page(s), last #{seen[:page]}"
      names = by_address.fetch(address, [])
      puts(names.empty? ? "      unknown: no recent sign-in from this address" : names.map { |user| "      #{person.call(user)}, signed in #{clock.call(user[5])}" })
    end

    others = users.reject { |user| active.key?(user[4]) }
    puts "\nSigned in within #{recent_hours} hours, from an address not active above: #{others.size}"
    others.each { |user| puts "  #{clock.call(user[5])}  #{user[4]}  #{person.call(user)}" }

    raise "users: the list is INCOMPLETE, these logs were not read:\n  #{problems.join("\n  ")}" if problems.any?
  end
end
