# app/packs/core/base/helpers/favorites_helper.rb
module FavoritesHelper
  def favorite_url_for(record = nil, url: nil)
    return url if url.present?
    return polymorphic_path(record) if record.present?

    request.fullpath
  end

  def favorite_title_for(record = nil, title: nil)
    return title if title.present?

    return record.name if record.respond_to?(:name)
    return record.title if record.respond_to?(:title)

    record.present? ? record.class.model_name.human : controller_name.humanize
  end

  def favorite_title
    return @favorite_title if defined?(@favorite_title) && @favorite_title.present?

    return @bread_crumbs.to_a.last.first if defined?(@bread_crumbs) && @bread_crumbs.present?

    controller_name.humanize
  end

  def favorite_url
    return @favorite_url if defined?(@favorite_url) && @favorite_url.present?

    request.fullpath
  end

  # The saved report this page came from (report_id in the url), when the user may see it (entity-level-favorites ①)
  def favorite_report
    return @favorite_report if defined?(@favorite_report)

    @favorite_report = (policy_scope(Report).find_by(id: params[:report_id]) if params[:report_id].present? && current_user)
  end

  # The report a favorite of this page would follow: only while the page is the report as saved (D5, E4)
  def favorite_target_report(url)
    favorite_report if favorite_report&.same_view?(url)
  end

  # What the heart shows for this page: [:mine, favorite] the user's own favorite (click removes), [:pinned, favorite]
  # only a pin for everyone, [:none, nil] not a favorite. One query (Favorite.digests_for is the record's own rule; on
  # a report page it also finds a favorite of the same link saved before report favorites existed, E13).
  def favorite_state(url, report)
    found = policy_scope(Favorite).where(target_digest: Favorite.digests_for(url:, report:)).to_a
    mine = found.find { |favorite| favorite.user_id == current_user.id && favorite.level.user? }
    return [:mine, mine] if mine
    return [:pinned, found.first] if found.any?

    [:none, nil]
  end
end
