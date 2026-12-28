class DemoEntity
  # Where the demo firm is: its main currency (CURR=) and everything that follows from it.
  #
  # Why it is more than a currency code: the story is written in crores of rupees. Rs 60 Cr is a believable commitment; USD 60 Cr
  # ($600 million) next to companies worth a few million is not. So each currency has its own size for one "crore" of the story, worth
  # roughly the same money. The fund's ratios and planted problems then come out alike. Example, Bharat Pension Trust's 60:
  #   INR → Rs 60 Cr;   USD → $8.4 million (60 x 140,000)
  #
  # Outside India there is also no GST, SEBI pack or April year, the ledger uses the US chart of accounts, and names are not Indian.
  class Market
    # unit: what one "crore" of the story is here. A crore is nearer USD 120,000, but companies outside India are priced in June and
    # December, which makes the purchases dearer: at 120,000 Fund I spent more than it had in the bank.
    # per_usd: rough rate; foreign: currency of the one folio and one company held abroad;
    # foreign_commitment: what that folio commits, in its own currency
    CURRENCIES = {
      "INR" => { unit: 10_000_000, per_usd: 83, foreign: "USD", foreign_commitment: 600_000 },
      "USD" => { unit: 140_000, per_usd: 1, foreign: "SGD", foreign_commitment: 800_000 },
      "SGD" => { unit: 190_000, per_usd: 1.35, foreign: "USD", foreign_commitment: 600_000 },
      "AED" => { unit: 515_000, per_usd: 3.67, foreign: "USD", foreign_commitment: 600_000 },
      "THB" => { unit: 4_800_000, per_usd: 34, foreign: "USD", foreign_commitment: 600_000 }
    }.freeze
    RUPEES_PER_CRORE = 10_000_000

    # The story's names outside India. Used on any text: whole names first, then the short forms the prose uses.
    ABROAD = {
      "Bharat Pension Trust" => "Lakeshore Pension Trust", "Vridhi Insurance Co Ltd" => "Granite Mutual Insurance Co", "Vridhi Insurance" => "Granite Mutual",
      "Ganga Endowment" => "Whitfield Endowment", "Iyer Family Office" => "Calloway Family Office",
      "Malhotra Holdings Pvt Ltd" => "Thornton Holdings LLC", "Malhotra" => "Thornton", "Priya Raman" => "Claire Donovan",
      "Coromandel Capital LLP" => "Redwood Capital LP", "Coromandel" => "Redwood", "Vikram Bose" => "Daniel Tan",
      "Seshadri" => "Ashworth", "Sponsor LLP" => "Sponsor LP", "Nilgiri Holdings Pvt Ltd" => "Stonebridge Holdings LLC", "Nilgiri" => "Stonebridge",
      # Companies: PortcoDemo::PROFILES has both names; the short forms follow them
      "Kirana Fresh Retail" => "FreshCart Markets", "Kirana" => "FreshCart", "Tandoor Express Foods" => "Ember Grill Restaurants", "Tandoor" => "Ember Grill",
      "Urban Loom D2C" => "Threadline Apparel", "Urban Loom" => "Threadline", "Sahaay Finserv" => "Keystone Credit", "Sahaay" => "Keystone",
      "SwiftRoute Logistics" => "Relay Freight", "SwiftRoute" => "Relay Freight",
      "CareFirst Clinics Pvt Ltd" => "Northside Health Clinics Inc.", "CareFirst Clinics" => "Northside Health Clinics", "CareFirst" => "Northside",
      "SkillSprout EdTech" => "BrightPath Learning", "SkillSprout" => "BrightPath", "Meridian Robotics Pvt Ltd" => "Halcyon Robotics Inc.",
      # Borrowers of the debt fund (CreditDesk) and its bank
      "Nila Foods Pvt Ltd" => "Bluefield Foods Inc.", "Nila Foods" => "Bluefield Foods", "Vela Solar Pvt Ltd" => "Sunridge Solar LLC", "Vela Solar" => "Sunridge Solar",
      "Kaveri Logistics Pvt Ltd" => "Pinewood Logistics Inc.", "Kaveri Logistics" => "Pinewood Logistics", "Orion Textiles Ltd" => "Orion Textiles Inc.",
      "Tapti Packaging Pvt Ltd" => "Cedar Packaging Inc.", "Tapti Packaging" => "Cedar Packaging", "Mira Hospitals Ltd" => "Mercy Lane Hospitals Inc.",
      "Mandovi Hotels Pvt Ltd" => "Harbour View Hotels LLC", "Mandovi Hotels" => "Harbour View Hotels", "Sarayu Chemicals Ltd" => "Fairmont Chemicals Inc.",
      "Sarayu Chemicals" => "Fairmont Chemicals", "Palar Ceramics Pvt Ltd" => "Ridgeway Ceramics LLC", "Palar Ceramics" => "Ridgeway Ceramics",
      "Narmada Bank" => "Hudson Valley Bank",
      "New Delhi" => "Boston", "Mumbai" => "New York", "Varanasi" => "Chicago", "Chennai" => "Dallas", "Gurugram" => "Denver",
      "Bengaluru" => "San Francisco", "Hyderabad" => "Atlanta", "Coimbatore" => "Austin", "Ooty" => "Seattle", "Bhiwandi" => "Newark",
      # Advisors on the deals (DealDesk), all invented
      "Peepal Advisory" => "Harborline Advisory", "Deodar Legal" => "Alder Legal", "Tamarind Law" => "Juniper Law",
      "Indian mid-market" => "mid-market", "PAN, address proof and a cancelled cheque" => "tax number, address proof and a bank statement"
    }.freeze
    ABROAD_PATTERN = Regexp.union(ABROAD.keys.sort_by { |name| -name.length })

    # The Indian chart's account names (LedgerBook speaks these) in the US chart
    US_ACCOUNTS = {
      "Management fee (incl. GST)" => "Management fees", "Accumulated P&L" => "Accumulated net increase in partners' capital",
      "Trustee and administration fees" => "Fund administration fees"
    }.freeze

    # A portfolio company's figures. PortcoDemo writes its profiles in US dollars and knows the rupee rate only.
    class Units < PortcoDemo::Units
      def initialize(currency, indian_names: false)
        super(currency)
        @indian_names = indian_names
      end

      def scale = inr? ? super : PortcoDemo::MILLION * CURRENCIES.fetch(currency)[:per_usd]
      def names = @indian_names ? :inr : super
    end

    attr_reader :currency

    # names: :indian keeps the story's Indian names outside India. foreign: [currency, commitment], instead of the usual ones (see Setup)
    def initialize(currency, names: nil, foreign: nil)
      @currency = currency.to_s.strip.upcase
      @indian_names = names == :indian
      @facts = CURRENCIES.fetch(@currency) { raise ArgumentError, "CURR must be one of #{CURRENCIES.keys.join(', ')} (got #{currency.inspect})" }
      @facts = @facts.merge(foreign: foreign.first, foreign_commitment: foreign.last) if foreign
    end

    def india? = currency == "INR"
    def unit = @facts[:unit]
    def unit_cents = unit * 100
    def foreign = @facts[:foreign]
    def foreign_commitment_cents = @facts[:foreign_commitment] * 100
    def units = Units.new(currency, indian_names: @indian_names)
    def foreign_units = Units.new(foreign, indian_names: @indian_names)
    def money(cents) = units.money(cents.to_d / 100)

    # A small fixed amount of the story, given in rupees, in this currency's cents: a bank charge of Rs 12,500 is USD 175
    def cents(rupees) = (rupees.to_d * unit_cents / RUPEES_PER_CRORE).round
    def amount(rupees) = units.amount(cents(rupees) / 100)

    # One unit of the foreign currency in the main one, `months` after the story began; the main currency slides about 2% a year
    def foreign_rate(months)
      start = @facts[:per_usd].to_d / CURRENCIES.fetch(foreign)[:per_usd].to_d
      (start * (1 + (months * "0.14".to_d / 83))).round(rate_places(start))
    end

    # Two places for "88.10 rupees a dollar"; six for a rupee in dollars, or it would be the same all year
    def rate_places(rate)
      return 6 if rate < "0.1".to_d

      india? ? 2 : 4
    end

    def local(text) = india? || @indian_names ? text : text.gsub(ABROAD_PATTERN, ABROAD)

    # ---------- Rules of the place ----------

    def fund_category = india? ? "Category II" : nil
    def year_start_month = india? ? 4 : 1
    def period_basis = india? ? "fy_apr" : "calendar"
    def entity_units = india? ? "Crores" : "Million"
    def chart = india? ? "indian_aif" : "vc_pe_us"
    def account_name(name) = india? ? name : US_ACCOUNTS.fetch(name, name)
    def set_up_costs_account = india? ? "Other expenses" : "Organisation costs"
    def fees_to_date = india? ? "Management Fee and GST to Date" : "Management Fee to Date"

    # Tax number and bank code for a KYC: PAN and IFSC, or the shape of a US EIN and routing number in the same columns
    def tax_and_bank_code(digest)
      number = digest.to_i(16).to_s
      return ["#{number.first(2)}-#{number[2, 7]}", "021000021"] unless india?

      ["#{digest.tr('0-9', 'A-J').upcase.first(5)}#{number.first(4)}#{digest.tr('0-9', 'K-T').upcase[5]}", "DEMO0000001"]
    end

    # The open-ended fund has amounts for INR and USD only. Elsewhere: the dollar ones at the rough rate.
    def open_fund_profile
      ready = EvergreenDemoFund::PROFILES[currency]
      return ready if ready

      at_rate = ->(dollars) { (dollars * @facts[:per_usd]).round }
      usd = EvergreenDemoFund::PROFILES.fetch("USD")
      holding = ->((name, sector, shares, cost, growth)) { [name, sector, shares, at_rate.call(cost), growth] }
      plain = %i[initial_price min_initial min_additional class_i_min_initial amount_redemption other_assets other_liabilities]
      usd.merge(usd.slice(*plain).transform_values(&at_rate), top_up: usd[:top_up].transform_values(&at_rate),
                                                              investors: usd[:investors].map { |name, klass, person, first| [name, klass, person, at_rate.call(first)] },
                                                              holdings: usd[:holdings].map(&holding), late_holding: holding.call(usd[:late_holding]))
    end
  end
end
