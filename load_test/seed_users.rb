# Creates the load test sign-ins in the DB COPY and writes them to tmp/load_test/users.local.json.
# Run by `rake load_test:prepare` with LOAD_TEST=1.

db = ActiveRecord::Base.connection.current_database
# Never touch the dev database: passwords are about to be overwritten
abort "Refusing to set passwords in #{db}" unless db == "IRM_loadtest"

password = "Lt1!#{SecureRandom.alphanumeric(24)}"

def company_admins(entity_ids, per_entity)
  User.where(entity_id: entity_ids, active: true).includes(:roles)
      # Plain fund staff: irm-rs hands advisors, RMs and support users to Rails (belongs_to_rails), which would
      # leave a Rails-against-Rust comparison measuring Rails twice
      .select { |u| u.has_cached_role?(:company_admin) && u.curr_role == "employee" && u.advisor_entity_id.nil? }
      .reject { |u| %i[investor_advisor rm support super].any? { |role| u.has_cached_role?(role) } }
      .group_by(&:entity_id).values.flat_map { |users| users.first(per_entity) }
end

# fund_team walks every module, so it is the seeded demo firm only: other firms lack some modules and are refused.
demo = Entity.find_by!(name: "Load Test Capital")
fund_team = company_admins([demo.id], 5)

# large_firm: the fund managers with the most commitments, for the lists every firm has
big_ids = CapitalCommitment.group(:entity_id).order(Arel.sql("count(*) desc")).limit(8).count.keys - [demo.id]
large_firm = company_admins(big_ids, 1)

# Investor users whose investors hold the most commitments
investor_ids = CapitalCommitment.group(:investor_id).order(Arel.sql("count(*) desc")).limit(100).count.keys
investor_entity_ids = Investor.where(id: investor_ids).distinct.pluck(:investor_entity_id)
demo_investor_ids = Investor.where(entity_id: demo.id).distinct.pluck(:investor_entity_id)
investors = (User.where(entity_id: demo_investor_ids, active: true).limit(5).to_a +
             User.where(entity_id: investor_entity_ids, active: true).limit(10).to_a).uniq.first(10)

abort "A persona has no user" if [fund_team, large_firm, investors].any?(&:empty?)

# update_all: no callbacks, so no emails, jobs or audits
User.where(id: (fund_team + large_firm + investors).map(&:id)).update_all(
  encrypted_password: Devise::Encryptor.digest(User, password),
  two_factor_enabled: false, accept_terms: true, failed_attempts: 0, locked_at: nil
)

users = fund_team.map { |u| { email: u.email, password:, persona: "fund_team" } } +
        large_firm.map { |u| { email: u.email, password:, persona: "large_firm" } } +
        investors.map { |u| { email: u.email, password:, persona: "investor" } }

path = Rails.root.join("tmp/load_test/users.local.json")
FileUtils.mkdir_p(path.dirname)
File.write(path, JSON.pretty_generate(users:))
File.chmod(0o600, path)
puts "Load test users: #{fund_team.size} demo firm, #{large_firm.size} large firm, #{investors.size} investor"
