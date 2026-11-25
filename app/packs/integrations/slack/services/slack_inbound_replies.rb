# How Slack is answered for each capture reply (slack-capture card ⑦ table). Business refusals are
# 200 with the message, so Slack shows it; a shortcut's refusal goes through its response_url.
module SlackInboundReplies
  module_function

  def render(provider, reply, inbound)
    surface = inbound.raw["surface"]
    case reply.type
    when :help, :usage then ephemeral(reply.message)
    when :options then [200, { options: reply.options.map { |id, name| SlackCaptureViews.option(name, id) } }]
    when :form_opened then [200, {}]
    when :saved then saved(reply, surface)
    else refused(provider, reply, inbound, surface)
    end
  end

  def saved(reply, surface)
    url = IntegrationEventPayload.url(reply.owner.entity, :investor_path, reply.owner)
    return [200, { response_action: "update", view: SlackCaptureViews.saved(reply.message, url) }] if surface == "submission" # H7

    ephemeral("#{reply.message} <#{url}|Open in CapHive>") # H8
  end

  def refused(provider, reply, inbound, surface)
    case surface
    when "submission" then [200, { response_action: "errors", errors: { "owner" => reply.message } }]
    when "shortcut"
      # Slack shows nothing from a shortcut's HTTP answer, so a real one is told through its
      # response_url; the answer also carries it (the simulator shows it from there — never the network)
      provider.respond(nil, inbound, reply.message) unless inbound.simulated
      ephemeral(reply.message)
    else ephemeral(reply.message)
    end
  end

  def ephemeral(text) = [200, { response_type: "ephemeral", text: }]
end
