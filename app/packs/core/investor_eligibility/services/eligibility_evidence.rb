# Attaches the file posted with a declaration or tax form as that record's own document. The file field posts the
# KYC form's nested documents hash; only the file is taken from it: the name, owner, firm and uploader are ours.
class EligibilityEvidence
  def self.attach(record, form_params, name:, user:)
    posted = form_params&.dig(:documents_attributes)
    return if posted.blank?

    file = posted.values.filter_map { |document| document[:file].presence }.last
    return if file.nil?

    record.documents.build(name:, file:, entity_id: record.entity_id, user:, orignal: true, send_email: false)
  end
end
