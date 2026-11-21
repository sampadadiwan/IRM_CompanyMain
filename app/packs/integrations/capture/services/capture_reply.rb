# What the capture pipeline answers; each connector renders it its own way (slack-capture card ⑦).
#   type — :help, :usage, :options, :form_opened, :saved, :refused
CaptureReply = Data.define(:type, :message, :record, :owner, :kind, :options, :status) do
  def self.of(type, message: nil, record: nil, owner: nil, kind: nil, options: [], status: nil)
    new(type:, message:, record:, owner:, kind:, options:, status:)
  end

  def refused? = type == :refused
end
