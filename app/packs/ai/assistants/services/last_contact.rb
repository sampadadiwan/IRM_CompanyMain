# frozen_string_literal: true

# When the team last spoke to an investor or a company, from its notes.
#
# Why not last_interaction_date alone: a new investor is given a made-up date ten years back (Investor#update_name), and it was read out as the
# last contact ("21 December 2016"). It is also the day the note was typed in, not the day of the conversation.
module LastContact
  NEVER = "never"

  module_function

  # The IR Dashboard's own rule (Who to Contact Next), so the two never disagree
  def never?(investor) = ApplicationController.helpers.ir_never_contacted?(investor)

  # The day of the latest note about each investor, in one query. A note with no day of its own counts on the day it was written.
  #
  # @param user [User] only notes this user may list
  # @return [Hash{Integer => Date}]
  def note_days(user, investors)
    return {} unless user.enable_investors

    # "on" is a reserved word, so the column is quoted the database's own way
    day = "notes.#{Note.connection.quote_column_name('on')}"
    Pundit.policy_scope(user, Note).unscope(:order).where(owner_type: "Investor", owner_id: investors.map(&:id))
          .group(:owner_id).pluck(:owner_id, Arel.sql("MAX(#{day})"), Arel.sql("MAX(CASE WHEN #{day} IS NULL THEN notes.created_at END)"))
          .to_h { |id, on, written| [id, [on, written].compact.map(&:to_date).max] }
  end

  # @param days [Hash] note_days, when several are asked about
  # @return [Date, nil] nil when nobody has ever written a note
  def on(user, investor, days: note_days(user, [investor]))
    return if never?(investor)

    # A note this user may not read still counts as contact, on the day the investor itself shows
    days[investor.id] || investor.last_interaction_date
  end
end
