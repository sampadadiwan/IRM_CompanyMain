class ImportEmployeeService < ImportServiceBase
  step :read_file
  step Subprocess(ImportEmployee)
  step :save_results_file
end
