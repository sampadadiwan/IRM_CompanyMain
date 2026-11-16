module Users
  # "Fund Access" for one person: tick many funds and grant access to all of them in one go,
  # instead of opening each fund's Access tab and adding them there.
  #
  # Serves employees here and, through InvestorAdvisors::FundAccessesController, advisors linked
  # to the company (Company menu -> Advisors). Both get the same row: an AccessRight on the fund
  # naming their user_id - what the fund's Grant Access -> Employee / Advisor options create - and
  # both are judged on it the same way (ApplicationPolicy#permissioned_employee?, Fund.for_employee).
  #
  # Add-only by design: funds already granted are shown ticked and locked, and their permissions
  # are left exactly as they are. Removing access, or changing what an existing grant allows,
  # stays on the fund's own Access tab.
  #
  # Rows are saved through the model so validations, the data-room copy
  # (WithDataRoom#access_rights_changed) and the notification still run.
  class FundAccessesController < ApplicationController
    PERMISSIONS = %w[create update destroy].freeze

    before_action :load_subject
    before_action :load_funds

    # GET .../fund_access/edit
    def edit
      render "users/fund_accesses/edit"
    end

    # PATCH .../fund_access
    def update
      requested = Array(params[:fund_ids]).compact_blank.map(&:to_i).uniq

      # Only the funds this screen offered may be granted. Anything else was not on the page.
      refused = requested - @grantable_funds.map(&:id) - @granted.keys
      if refused.any?
        redirect_to @edit_path, alert: "Nothing was granted: #{helpers.pluralize(refused.size, 'selected fund')} " \
                                       "#{refused.size == 1 ? 'is not one' : 'are not ones'} you can grant access to."
        return
      end

      to_grant = @grantable_funds.select { |fund| requested.include?(fund.id) && !@granted.key?(fund.id) }
      if to_grant.empty?
        redirect_to @edit_path, alert: "Tick at least one fund that #{@user.full_name} does not already have."
        return
      end

      rights = to_grant.map { |fund| build_access_right(fund) }
      # AccessRightPolicy#create? -> FundPolicy#update?: the granter must be able to edit every fund.
      rights.each { |access_right| authorize(access_right) }

      failed = nil
      AccessRight.transaction do
        failed = rights.find { |access_right| !access_right.save }
        raise ActiveRecord::Rollback if failed
      end

      if failed
        redirect_to @edit_path, alert: "Nothing was granted: #{failed.owner.name} - #{failed.errors.full_messages.to_sentence}"
      else
        names = to_grant.map(&:name)
        redirect_to @back_path,
                    notice: "#{@user.full_name} now has access to #{helpers.pluralize(names.size, 'more fund')}: #{names.to_sentence}."
      end
    end

    private

    # Sets who is being granted and in which company. Overridden for advisors.
    #   @user            - the login the AccessRights name
    #   @fund_entity_id  - the company whose funds are listed (an employee's own; an advisor's client)
    #   @kind            - "employee" | "advisor" (wording on the screen)
    #   @sees_every_fund - true when there is nothing to grant (company admin)
    #   @back_path, @edit_path, @form_path
    def load_subject
      @user = User.find(params[:user_id])
      authorize @user, :manage_fund_access?

      @fund_entity_id = @user.entity_id
      @kind = "employee"
      @sees_every_fund = @user.company_admin?
      @back_path = user_path(@user)
      @edit_path = edit_user_fund_access_path(@user)
      @form_path = user_fund_access_path(@user)
      @bread_crumbs = { @user.full_name => @back_path, 'Fund Access': nil }
    end

    def load_funds
      @funds = Fund.where(entity_id: @fund_entity_id, snapshot: false).order(:name).to_a
      # fund_id => the person's AccessRight on it (shown ticked and locked, never changed here)
      @granted = AccessRight.where(entity_id: @fund_entity_id, owner_type: "Fund",
                                   owner_id: @funds.map(&:id), user_id: @user.id)
                            .includes(:granted_by).index_by(&:owner_id)
      # Funds the acting user may hand out: the same test the fund's Access tab applies.
      @grantable_funds = @funds.select { |fund| policy(fund).update? }
    end

    def build_access_right(fund)
      AccessRight.new(owner: fund, entity_id: fund.entity_id, user_id: @user.id,
                      permissions: ["read"] + (Array(params[:permissions]) & PERMISSIONS),
                      notify: params[:notify] == "1", granted_by: current_user)
    end
  end
end
