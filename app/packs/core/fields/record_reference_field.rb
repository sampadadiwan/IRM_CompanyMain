require "administrate/field/base"

# Shows a polymorphic reference ("Fund #12") from its *_type / *_id columns, without loading the record.
#
# Used on the admin Audits screen instead of Field::Polymorphic: that field reads `audit.auditable`,
# which constantizes the stored type, and audits outlive their models - rows still point at
# FundingRound, Holding, OptionPool, Excercise and AggregateInvestment, which no longer exist, so one
# such row raised NameError and took down the whole Audits index. It also cost a query per row.
#
#   auditable_type: RecordReferenceField.with_options(id_attribute: :auditable_id)
class RecordReferenceField < Administrate::Field::Base
  def type_name
    data.presence
  end

  def record_id
    resource&.public_send(options.fetch(:id_attribute))
  end

  # nil when the stored type is no longer a model
  def record_class
    klass = type_name&.safe_constantize
    klass if klass.is_a?(Class) && klass < ActiveRecord::Base
  end

  def removed_model?
    type_name.present? && record_class.nil?
  end

  def admin_route_key
    record_class&.model_name&.route_key
  end

  def to_s
    type_name ? "#{type_name} ##{record_id}" : ""
  end
end
