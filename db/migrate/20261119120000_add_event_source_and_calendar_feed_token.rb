# Fund calendar adoption:
# - events.source records where an event was created from (calendar, fund page, capital call...)
#   so we can see which entry points people actually use.
# - users.calendar_feed_token is the secret in a user's personal .ics subscription URL
#   (EventFeedsController); resetting it revokes every calendar that subscribed with the old one.
class AddEventSourceAndCalendarFeedToken < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :source, :string, limit: 30
    change_table :users, bulk: true do |t|
      t.string :calendar_feed_token, limit: 40
      t.index :calendar_feed_token, unique: true
    end
  end
end
