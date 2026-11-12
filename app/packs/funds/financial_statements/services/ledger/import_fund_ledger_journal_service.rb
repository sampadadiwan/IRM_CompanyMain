# ⑨ The journal import's pipeline (ImportUploadJob runs "Import#{import_type}Service"): read the sheet, import the
# journals (ImportFundLedgerJournal), attach the Results file. As every other import service.
class ImportFundLedgerJournalService < ImportServiceBase
  step :read_file
  step Subprocess(ImportFundLedgerJournal)
  step :save_results_file
end
