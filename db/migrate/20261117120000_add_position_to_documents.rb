# frozen_string_literal: true

# Adds an ordering column to documents for KPI multi-file upload.
# KPI reports can now have multiple workbook files attached; `position`
# determines their processing order and dedup precedence (last file wins).
#
# Nullable so existing documents (non-KPI and legacy single-file KPI)
# are unaffected — nil sorts naturally via ORDER BY position, created_at.
#
# MySQL 8 instant DDL: ADD COLUMN ... integer NULL is metadata-only,
# no table lock or rewrite on the ~200K-row production table.
#
# @see openspec/changes/kpi-multi-file-upload/lld.md#schema-detail
class AddPositionToDocuments < ActiveRecord::Migration[8.1]
  def change
    add_column :documents, :position, :integer, null: true
  end
end
