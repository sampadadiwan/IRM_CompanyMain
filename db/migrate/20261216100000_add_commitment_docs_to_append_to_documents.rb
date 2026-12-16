# frozen_string_literal: true

# A commitment template can append documents attached to the commitment itself (side letters, a signed
# copy of an earlier agreement), not only the investor KYC's documents (template_docs_to_append).
# A generated document and its e-signed copy share one name and differ only in owner_tag ("Generated" /
# "Signed"), so each entry may carry its tag: "Side Letter:Signed, NDA:Generated".
class AddCommitmentDocsToAppendToDocuments < ActiveRecord::Migration[8.1]
  def change
    # Guarded so a DB that already has the column (partial earlier run) can still record the migration.
    return if column_exists?(:documents, :template_commitment_docs_to_append)

    add_column :documents, :template_commitment_docs_to_append, :string, limit: 2000
  end
end
