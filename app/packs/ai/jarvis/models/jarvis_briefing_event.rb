# frozen_string_literal: true

# One thing CapHive noticed in the background that is worth a line in a GP's briefing (add-jarvis-wow D60, D61): an overdue
# call, an expired KYC, a large payment, documents added. A REFERENCE only - kind, record type and id, fund id, when - never a
# figure or a name: figures are read when the user hears the briefing and the record is opened through that user's own Pundit
# scope, so nobody learns of a record they cannot open and nothing goes stale between noticing and hearing.
#
# Unique (entity_id, dedupe_key): the sweep may run twice, overlap itself or re-read its own cursor edge and still write each
# event once. Rows are deleted after 7 days (JarvisRetentionJob).
#
# @see openspec/changes/add-jarvis-wow/design.md (card ①②), lld.md (Schema Detail)
class JarvisBriefingEvent < ApplicationRecord
  RETENTION = 7.days

  belongs_to :entity

  attr_readonly :entity_id, :kind, :subject_type, :subject_id, :dedupe_key

  validates :kind, inclusion: { in: ->(_) { JarvisBriefingKinds::ALL } }
  validates :subject_type, :dedupe_key, presence: true
  validates :subject_id, :occurred_at, presence: true
end
