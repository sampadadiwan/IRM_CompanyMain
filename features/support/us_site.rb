# Scenarios tagged @us_site run as the US server for the KYC tax ID (UsTaxIdentity): the tests boot as the India site,
# where the KYC class ignores tax_id, so the class is switched over for the scenario and put back exactly as it was.
# The in-process app server uses the same class and ENV. @kyc_aba switches ENV only, so it keeps the PAN.
module UsSite
  STATE = %i[@pending_attribute_modifications @audited_columns @non_audited_columns].freeze

  class << self
    def enter
      classes = [InvestorKyc, *InvestorKyc.descendants]
      @saved = classes.to_h do |klass|
        # The encrypted-attribute declaration adds a length validation each time the columns load: callbacks are saved too
        [klass, { ivars: STATE.to_h { |ivar| [ivar, klass.instance_variable_get(ivar).dup] },
                  callbacks: klass.__callbacks, validators: klass._validators.dup }]
      end
      @ignored = InvestorKyc.ignored_columns
      @encrypted = InvestorKyc.encrypted_attributes
      @normalized = InvestorKyc.normalized_attributes
      InvestorKyc.ignored_columns -= ["tax_id"]
      InvestorKyc.encrypt_tax_id!
      forget_columns(classes)
    end

    def leave
      @saved.each do |klass, state|
        state[:ivars].each { |ivar, value| klass.instance_variable_set(ivar, value) }
        klass.__callbacks = state[:callbacks]
        klass._validators = state[:validators]
      end
      InvestorKyc.encrypted_attributes = @encrypted
      InvestorKyc.normalized_attributes = @normalized
      InvestorKyc.ignored_columns = @ignored
      forget_columns(@saved.keys)
    end

    private

    # Audited remembers which columns it audits
    def forget_columns(classes)
      classes.each { |klass| %i[@audited_columns @non_audited_columns].each { |ivar| klass.instance_variable_set(ivar, nil) } }
      InvestorKyc.reset_column_information
    end
  end
end

Before("@us_site") do
  @site_was = ENV.fetch("CURRENT_SITE", nil)
  ENV["CURRENT_SITE"] = "US"
  UsSite.enter
end

After("@us_site") do
  UsSite.leave
  ENV["CURRENT_SITE"] = @site_was
end
