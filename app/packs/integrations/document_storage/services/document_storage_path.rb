# Where one CapHive document goes in the firm's storage (document-storage-sync ④):
#
#   <root folder>/<Fund>/<Investor>/<kind folder>/<document name>.<ext>   notices, statements, agreements
#   <root folder>/KYC/<Investor>/<document name>.<ext>                    KYC documents (an investor's, not a fund's)
#   <root folder>/<Fund>/Fund documents/<document name>.<ext>             the fund's own documents
#
# Names are made safe for the vendor (DocumentStorageNames). Worked examples H1, H2, E7, E8.
class DocumentStoragePath
  Placement = Data.define(:folders, :filename)

  def initialize(vendor)
    @vendor = vendor
  end

  # @return [Placement] or nil when the document's owner is gone
  def for(document, kind)
    folders = folders_for(document.owner, kind)
    return nil unless folders

    Placement.new(folders: folders.map { |name| DocumentStorageNames.folder(@vendor, name) }, filename: filename(document))
  end

  def filename(document)
    DocumentStorageNames.file(@vendor, document.name, extension(document))
  end

  private

  def folders_for(owner, kind)
    case owner
    when CapitalRemittance, CapitalDistributionPayment, CapitalCommitment then [owner.fund&.name, owner.investor&.investor_name, kind.folder]
    when InvestorKyc then ["KYC", owner.investor&.investor_name]
    when Fund then [owner.name, kind.folder]
    end.then { |names| names&.all?(&:present?) ? names : nil }
  end

  # The uploaded file's own extension (the name a person typed rarely has one)
  def extension(document)
    filename = document.file&.original_filename.to_s
    File.extname(filename).delete_prefix(".").presence || Rack::Mime::MIME_TYPES.invert[document.file&.mime_type.to_s]&.delete_prefix(".")
  rescue StandardError
    nil
  end
end
