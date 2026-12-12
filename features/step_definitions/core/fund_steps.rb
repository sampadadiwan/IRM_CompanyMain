# Steps moved from features/step_definitions/funds/fund.rb (2026-12-08): the ones used mostly by features under
# features/core/. Helpers they call stay in features/step_definitions/funds/fund.rb.

Then('I should be able to see my investor kycs') do
  @user.reload

  visible_kycs = []
  invisible_kycs = []
  InvestorKyc.includes(:investor).find_each do |kyc|
    visit(investor_kyc_path(kyc))
    @investor = kyc.investor

    puts "checking kyc for #{@investor.investor_name}"

    if Pundit.policy(@user, kyc).show?
      puts "KYC #{kyc.investor.investor_name} Visible to #{@user.email}"
      expect(page).to have_content(kyc.investor.investor_name)
      expect(page).to have_content(InvestorKyc.kyc_types[kyc.kyc_type])
      expect(page).to have_content(kyc.bank_account_number)
      expect(page).to have_content(kyc.full_name) if kyc.full_name.present?
      visible_kycs << kyc
    else
      puts "KYC #{kyc.investor.investor_name} Not Visible to #{@user.email}"
      expect(page).not_to have_content(@investor.investor_name)
      # Not the KYC type: "Individual" is a generic label, and the dashboard this redirects to lists the advisor's own
      # clients' KYCs (Advisor KYC Status widget, KYC Type column). The checks around this one identify the hidden KYC
      expect(page).not_to have_content(kyc.bank_account_number)
      expect(page).not_to have_content(kyc.full_name) if kyc.full_name.present?
      invisible_kycs << kyc
    end
  end

  puts "Visible KYC: #{visible_kycs.map { |k| k.investor.investor_name }} for User #{@user.email}"
  puts "Invisible KYC: #{invisible_kycs.map { |k| k.investor.investor_name }} for User #{@user.email}"
end

Then('all the investor advisors should be able to receive notifications for the folios they represent') do
  InvestorAdvisor.find_each do |investor_advisor|
    visible_kycs = []
    invisible_kycs = []

    # For each investor access, check if the advisor is notified for each capital commitment
    InvestorAccess.approved.where(email: investor_advisor.email).find_each do |investor_access|
      investor = investor_access.investor
      investor.capital_commitments.each do |cc|
        notif_emails = investor.notification_users(cc).pluck(:email)
        expect(notif_emails.include?(investor_advisor.email)).to eq(true)
      end

      investor.capital_remittances.each do |cr|
        expect(investor.notification_users(cr).pluck(:email).include?(investor_advisor.email)).to eq(true)
      end

      investor.capital_distribution_payments.each do |cdp|
        expect(investor.notification_users(cdp).pluck(:email).include?(investor_advisor.email)).to eq(true)
      end

      investor.investor_kycs.each do |kyc|
        if Pundit.policy(investor_advisor.user, kyc).show?(across_all_entities: true)
          expect(kyc.notification_users.pluck(:email).include?(investor_advisor.email)).to eq(true)
          visible_kycs << kyc
        else
          expect(kyc.notification_users.pluck(:email).include?(investor_advisor.email)).to eq(false)
          invisible_kycs << kyc
        end
      end
    end

    puts "Visible KYC: #{visible_kycs.map { |k| k.investor.investor_name }} for Investor Advisor #{investor_advisor.email}"
    puts "Invisible KYC: #{invisible_kycs.map { |k| k.investor.investor_name }} for Investor Advisor #{investor_advisor.email}"
  end
end

Then('all the investor advisors should be able to switch to the investors they represent and view their details') do
  InvestorAdvisor.find_each do |investor_advisor|
    puts "Switching to Investor Advisor #{investor_advisor.email} for entity #{investor_advisor.entity.name}"
    investor_advisor.switch(investor_advisor.user)
    investor_advisor.user.reload

    CapitalCommitment.find_each do |cc|
      if Pundit.policy(investor_advisor.user, cc).show?
        # All capital commitments should belong to the investor advisor's entity
        expect(cc.investor.investor_entity_id).to eq(investor_advisor.entity.id)
        puts "Capital Commitment #{cc.investor.investor_name}, #{cc.investor.investor_entity.name} visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
      end
      next unless cc.investor.investor_entity_id != investor_advisor.entity.id

      # If the capital commitment does not belong to the investor advisor's entity, it should not be visible
      expect(Pundit.policy(investor_advisor.user, cc).show?).to eq(false)
      puts "Capital Commitment #{cc.investor.investor_name}, #{cc.investor.investor_entity.name} NOT visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
    end

    CapitalRemittance.find_each do |cr|
      if Pundit.policy(investor_advisor.user, cr).show?
        # All capital remittances should belong to the investor advisor's entity
        expect(cr.investor.investor_entity_id).to eq(investor_advisor.entity.id)
        puts "Capital Remittance #{cr.investor.investor_name}, #{cr.investor.investor_entity.name} visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
      end
      next unless cr.investor.investor_entity_id != investor_advisor.entity.id

      # If the capital remittance does not belong to the investor advisor's entity, it should not be visible
      expect(Pundit.policy(investor_advisor.user, cr).show?).to eq(false)
      puts "Capital Remittance #{cr.investor.investor_name}, #{cr.investor.investor_entity.name} NOT visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
    end

    CapitalDistributionPayment.find_each do |cdp|
      if Pundit.policy(investor_advisor.user, cdp).show?
        # All capital distribution payments should belong to the investor advisor's entity
        expect(cdp.investor.investor_entity_id).to eq(investor_advisor.entity.id)
        puts "Capital Distribution Payment #{cdp.investor.investor_name}, #{cdp.investor.investor_entity.name} visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
      end
      next unless cdp.investor.investor_entity_id != investor_advisor.entity.id

      # If the capital distribution payment does not belong to the investor advisor's entity, it should not be visible
      expect(Pundit.policy(investor_advisor.user, cdp).show?).to eq(false)
      puts "Capital Distribution Payment #{cdp.investor.investor_name}, #{cdp.investor.investor_entity.name} NOT visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
    end

    InvestorKyc.find_each do |kyc|
      if Pundit.policy(investor_advisor.user, kyc).show?(across_all_entities: false)
        # All investor KYC should belong to the investor advisor's entity
        expect(kyc.investor.investor_entity_id).to eq(investor_advisor.entity.id)
        puts "Investor KYC #{kyc.investor.investor_name}, #{kyc.investor.investor_entity.name} visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
      end
      next unless kyc.investor.investor_entity_id != investor_advisor.entity.id

      # If the investor KYC does not belong to the investor advisor's entity, it should not be visible
      expect(Pundit.policy(investor_advisor.user, kyc).show?(across_all_entities: false)).to eq(false)
      puts "Investor KYC #{kyc.investor.investor_name}, #{kyc.investor.investor_entity.name} NOT visble to #{investor_advisor.email}, #{investor_advisor.entity.name}"
    end
  end
end

Given('I go to fund page') do
  @fund ||= Fund.last
  visit(fund_url(@fund))
end

# Same, but for @investor_kyc (set by "a InvestorKyc is created with details ...") — used by
# the Entity-level notify_kyc_required / kyc_required_reminder preview scenarios.
And('the investor kyc has document {string} with file {string}') do |doc_name, file_name|
  create_investor_kyc_document(@investor_kyc, doc_name, file_name)
end
