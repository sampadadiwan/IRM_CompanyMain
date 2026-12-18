require "administrate/field/base"

# The private IP of a fund's CKYC and KRA server, with a tooltip that says which of the server's two IPs it is.
class ServerIpField < Administrate::Field::Base
  delegate :to_s, to: :data

  def hint
    options[:hint]
  end
end
