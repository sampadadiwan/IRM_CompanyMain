class DemoEntity
  # What irm:seed_demo_entity prints when it is run without options
  module Help
    # Any of these means the person has chosen what to run. Not GEMINI_API_KEY: it can come from the shell or a .env file
    OPTIONS = %w[EXECUTE ENTITY_NAME CURR SETUP OPEN_FUND DEBT_FUND SPV PASSKEY_SUDO ONLY ENTITY_ID FUND_NAME].freeze

    TEXT = <<~HELP.freeze
      irm:seed_demo_entity — builds one complete demo fund manager: investors and KYCs, two closed-ended funds, a debt fund and
      an open-ended fund, US SPVs, portfolio companies with KPIs and cap tables, deals, compliance, and every module and AI feature on.

      Nothing was run. Pass at least one option:

        bin/rails irm:seed_demo_entity EXECUTE=0                            dry run: print the plan, create nothing
        bin/rails irm:seed_demo_entity EXECUTE=1                            build it (several minutes)
        bin/rails irm:seed_demo_entity CURR=USD ENTITY_NAME="Acme Capital US" EXECUTE=1
        bin/rails irm:seed_demo_entity OPEN_FUND=0 DEBT_FUND=0 SPV=0 EXECUTE=1    only the two closed-ended funds
        bin/rails irm:seed_demo_entity ONLY=debt_fund ENTITY_ID=2108 EXECUTE=1
        bin/rails irm:seed_demo_entity ONLY=spvs ENTITY_ID=2061 EXECUTE=1

      Options:
        EXECUTE=1         create the records; with anything else it is a dry run
        ENTITY_NAME=…     the firm's name (default: #{DEFAULT_NAME}); a name already in use is refused
        CURR=…            main currency: #{Market::CURRENCIES.keys.join(', ')} (default: INR)
        SETUP=…           another story with the same names: simple, complex or messy (default: the usual one)
        OPEN_FUND=0       leave out the open-ended fund
        DEBT_FUND=0       leave out the debt fund
        SPV=0             leave out the US SPVs and their opportunities (a SETUP firm never has them)
        PASSKEY_SUDO=1    also ask for a passkey on approvals and deletes
        GEMINI_API_KEY=…  the firm's Gemini key (default: the one in the Rails credentials)
        ONLY=debt_fund    add only the debt fund to a firm already there; needs ENTITY_ID
        ONLY=advisors     add only investor advisors to a demo firm already there; needs ENTITY_ID
        ONLY=cap_tables   add only the cap tables of two companies to a demo firm made before it had any; needs ENTITY_ID
        ONLY=spvs         add only the US SPVs to a demo firm already there, and switch the SPV feature on; needs ENTITY_ID
        ENTITY_ID=…       the firm to add to; goes with ONLY
        FUND_NAME=…       the debt fund's name, with ONLY=debt_fund

      Never runs in production. Needs Redis, Elasticsearch and the XIRR service (port 8000).
      More: docs/engineering/demo_entity.md
    HELP

    def self.needed?(env = ENV) = OPTIONS.none? { |name| env[name].present? }
  end
end
