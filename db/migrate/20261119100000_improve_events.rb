# Events calendar overhaul: all-day events, attendee invitations, email reminders, and indexes that
# match the calendar's range queries (an owner's or entity's events between two times).
class ImproveEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.boolean :all_day, default: false, null: false
      # Minutes before start_time to email the attendees; nil = no reminder
      t.integer :reminder_minutes
      # Set by EventReminderJob once the reminder for the current start_time went out; cleared on reschedule
      t.datetime :reminder_sent_at
      t.index %i[entity_id start_time]
      t.index %i[owner_type owner_id start_time], name: "index_events_on_owner_and_start_time"
    end

    create_table :event_attendees do |t|
      t.references :event, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :event_attendees, %i[event_id user_id], unique: true
  end
end
