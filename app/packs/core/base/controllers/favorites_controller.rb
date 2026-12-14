# Favorites: add from the heart, list, rename, pin for everyone (company admins), remove, and open
# (openspec/changes/archive/2026-11-28-entity-level-favorites, card ②, ⑦). Who may do what lives in FavoritePolicy.
class FavoritesController < ApplicationController
  before_action :set_favorite, only: %i[show edit update destroy open]

  ALREADY_IN_FAVORITES = "Already in favorites.".freeze
  REPORT_GONE = "This report is no longer available.".freeze

  def index
    @favorites = policy_scope(Favorite).includes(:user, :report).order(level: :asc, id: :desc)
    @bread_crumbs = { Favorites: favorites_path }
  end

  def show
    redirect_to edit_favorite_path(@favorite)
  end

  # The heart: always "Only me", for the signed-in user in their own firm; a report favorite when the page is the report
  # as saved (H1, E4, E5)
  def create
    @favorite = Favorite.new(favorite_params)
    @favorite.user = current_user
    @favorite.entity_id = current_user.entity_id
    @favorite.level = "user"
    link_report(@favorite)
    authorize @favorite

    msg = save_message(@favorite)

    respond_to do |format|
      format.html { redirect_back_or_to favorites_path, notice: msg }
      format.turbo_stream { render :create, locals: { msg: } }
    end
  end

  def edit
    @bread_crumbs = { Favorites: favorites_path, Edit: nil }
  end

  # H3 rename; H4 pin / unpin (level only when FavoritePolicy#pin?, X3); E9 a second pin of the same page is refused
  def update
    if @favorite.update(permitted_attributes(@favorite))
      redirect_to favorites_path, notice: "Favorite updated."
    elsif @favorite.errors.of_kind?(:target_digest, :taken)
      redirect_to favorites_path, alert: ALREADY_IN_FAVORITES
    else
      @bread_crumbs = { Favorites: favorites_path, Edit: nil }
      render :edit, status: :unprocessable_content
    end
  end

  # H5 the filled heart removes (turbo_stream swaps it back to empty); E8 an admin removes a pin from View All
  def destroy
    @favorite.destroy
    respond_to do |format|
      format.html { redirect_back_or_to favorites_path, alert: "Removed from favorites." }
      format.turbo_stream { render :destroy, locals: { msg: "Removed from favorites." } }
    end
  end

  # D6 the menu links here, so a cached menu never holds a stale report link. X1 a report the user can no longer see;
  # X5 never a link outside CapHive
  def open
    report = @favorite.report
    destination = @favorite.destination.to_s
    if (report && !report_visible?(report)) || !destination.match?(Favorite::RELATIVE_PATH)
      redirect_to favorites_path, alert: REPORT_GONE
    else
      redirect_to destination
    end
  end

  private

  # Loaded through the policy scope: another user's personal favorite or another firm's pin is not found (X6, X4)
  def set_favorite
    @favorite = policy_scope(Favorite).find(params[:id])
    authorize @favorite
  end

  def favorite_params
    params.require(:favorite).permit(:url, :title)
  end

  # The report only when the user may see it and the page is the report as saved (D5); otherwise a saved link
  def link_report(favorite)
    return if params[:report_id].blank?

    report = policy_scope(Report).find_by(id: params[:report_id])
    favorite.report = report if report&.same_view?(favorite.url)
  end

  def report_visible?(report)
    policy_scope(Report).exists?(id: report.id) && ReportPolicy.new(current_user, report).show?
  end

  def save_message(favorite)
    if favorite.save
      "Favorited!"
    elsif favorite.errors.of_kind?(:target_digest, :taken)
      ALREADY_IN_FAVORITES
    else
      "Failed to add to favorites: #{favorite.errors.full_messages.join(', ')}"
    end
  rescue ActiveRecord::RecordNotUnique # E2 a double click racing the uniqueness check
    ALREADY_IN_FAVORITES
  end
end
