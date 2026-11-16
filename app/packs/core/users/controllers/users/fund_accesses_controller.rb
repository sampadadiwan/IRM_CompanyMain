module Users
  # "Fund Access" for one employee: tick many funds and grant access to all of them in one go,
  # instead of opening each fund's Access tab and adding the employee there.
  #
  # Add-only by design: funds the employee already has are shown ticked and locked, and their
  # existing permissions are left exactly as they are. Removing access, or changing what an
  # existing grant allows, stays on the fund's own Access tab.
  #
  # Each new row is an ordinary AccessRight (owner: the fund, user_id: the employee) - the same
  # row the fund's Grant Access -> Employee form creates - saved through the model so its
  # validations, data-room copy (WithDataRoom#access_rights_changed) and notification still run.
  class FundAccessesController < ApplicationController
    PERMISSIONS = %w[create update destroy].freeze

    before_action :set_user_and_funds

    # GET /users/:user_id/fund_access/edit
    def edit; end

    # PATCH /users/:user_id/fund_access
    def update
      requested = Array(params[:fund_ids]).compact_blank.map(&:to_i).uniq

      # Only the funds this screen offered may be granted. Anything else was not on the page.
      offered_ids = @grantable_funds.map(&:id)
      refused = requested - offered_ids - @granted.keys
      if refused.any?
        redirect_to edit_user_fund_access_path(@user),
                    alert: "Nothing was granted: #{helpers.pluralize(refused.size, 'selected fund')} " \
                           "#{refused.size == 1 ? 'is not one' : 'are not ones'} you can grant access to."
        return
      end

      to_grant = @grantable_funds.select { |fund| requested.include?(fund.id) && !@granted.key?(fund.id) }
      if to_grant.empty?
        redirect_to edit_user_fund_access_path(@user), alert: "Tick at least one fund that #{@user.full_name} does not already have."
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
        redirect_to edit_user_fund_access_path(@user),
                    alert: "Nothing was granted: #{failed.owner.name} - #{failed.errors.full_messages.to_sentence}"
      else
        names = to_grant.map(&:name)
        redirect_to user_path(@user),
                    notice: "#{@user.full_name} now has access to #{helpers.pluralize(names.size, 'more fund')}: #{names.to_sentence}."
      end
    end

    private

    def set_user_and_funds
      @user = User.find(params[:user_id])
      authorize @user, :manage_fund_access?

      @funds = Fund.where(entity_id: @user.entity_id, snapshot: false).order(:name).to_a
      # fund_id => the employee's AccessRight on it (shown ticked and locked, never changed here)
      @granted = AccessRight.where(entity_id: @user.entity_id, owner_type: "Fund",
                                   owner_id: @funds.map(&:id), user_id: @user.id)
                            .includes(:granted_by).index_by(&:owner_id)
      # Funds the acting user may hand out: the same test the fund's Access tab applies.
      @grantable_funds = @funds.select { |fund| policy(fund).update? }

      @bread_crumbs = { @user.full_name => user_path(@user), 'Fund Access': nil }
    end

    def build_access_right(fund)
      AccessRight.new(owner: fund, entity_id: fund.entity_id, user_id: @user.id,
                      permissions: ["read"] + (Array(params[:permissions]) & PERMISSIONS),
                      notify: params[:notify] == "1", granted_by: current_user)
    end
  end
end
