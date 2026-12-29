# frozen_string_literal: true

require "net/http"

# Mints the Gemini Live short-lived token the browser uses to open its own voice connection, with the firm's own Gemini
# key (design D1). The token is returned once and never stored or logged.
#
# Verified against Google's docs on 2026-12-17 (task 1.1; see design.md "Changed during the build"):
#   POST https://generativelanguage.googleapis.com/v1beta/auth_tokens, header x-goog-api-key
#   uses: 1               one session start (a resumed reconnect reuses the token within expireTime)
#   newSessionExpireTime  now + 60 s: the window to START the session (H2)
#   expireTime            now + 30 min: covers the 15-minute session and one resumed reconnect
#   bidiGenerateContentSetup  model, responseModalities AUDIO and sessionResumption are what the docs confirm can be
#                         locked. systemInstruction, tools and transcription are sent too but the design never relies on
#                         the lock: Rails enforces everything at the tool-call endpoint (allowlist + Pundit).
# The token is the `name` field of the response.
#
# @see openspec/changes/add-jarvis-voice-spike/lld.md (External Integrations)
class JarvisTokenService
  ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/auth_tokens"
  DEFAULT_MODEL = "gemini-4-live"
  START_WINDOW = 60.seconds
  TOKEN_LIFETIME = 30.minutes
  OPEN_TIMEOUT = 3
  READ_TIMEOUT = 5

  # X16 — anything that stops a token being minted. #reason is :rate_limited, :timeout, :http_error or :bad_response.
  class Error < StandardError
    attr_reader :reason, :status

    def initialize(reason, status: nil)
      @reason = reason
      @status = status
      super("Gemini token request failed: #{reason}#{" (#{status})" if status}")
    end
  end

  class << self
    # @return [String] the Live model: JARVIS_LIVE_MODEL, never hard-coded elsewhere
    def live_model
      ENV["JARVIS_LIVE_MODEL"].presence || DEFAULT_MODEL
    end

    # What the browser and the token's constraints share: model, system instruction and tool declarations.
    # @param session [JarvisSession]
    # @param page_ref [SupportAssistantPageRef, nil] already validated as the user
    # @return [Hash]
    # @param house_rule [JarvisHouseRule, nil] the rules already read for a new session; a reconnect rebuilds the ones the session
    #   started with from the audits (E128), so an admin's later change never reaches a sitting in progress
    def setup_for(session, page_ref: nil, house_rule: nil)
      user = session.user
      entity = session.entity
      house_rule ||= rules_for(session)
      tools = JarvisToolDeclarations.for(user: user, entity: entity, surface: session.surface)
      { model: session.live_model,
        system_instruction: JarvisInstruction.render(user: user, entity: entity, page_ref: page_ref, house_rule: house_rule,
                                                     house_rules_version: session.house_rules_version,
                                                     page_scope: session.page_scope.presence, surface: session.surface,
                                                     offered: tools.pluck(:name)), # on or off: the locked setup must not change when the pill does
        tools: tools }
    end

    # The house rules the session started under: none when it started before the firm had any (E132)
    def rules_for(session)
      return nil if session.house_rules_version.blank?

      JarvisHouseRule.find_by(entity_id: session.entity_id)&.rules_at(session.house_rules_version)
    end

    # H2, H3, X16 — a new token for the session's firm key
    # @param session [JarvisSession]
    # @param setup [Hash, nil] from #setup_for, to avoid building it twice
    # @return [Hash] { token:, expires_at: } — expires_at is the session's own end
    # @raise [Error]
    def call(session, setup: nil)
      setup ||= setup_for(session)
      key = session.entity.entity_setting&.gemini_api_key
      fail_with(:no_key) if key.blank?

      body = request_body(session, setup)
      response = post(key, body)
      token = parse_token(response)
      { token: token, expires_at: session.expires_at }
    end

    private

    def request_body(session, setup)
      now = Time.current
      {
        uses: 1,
        expireTime: (now + TOKEN_LIFETIME).utc.iso8601,
        newSessionExpireTime: (now + START_WINDOW).utc.iso8601,
        bidiGenerateContentSetup: {
          model: model_path(session.live_model),
          generationConfig: { responseModalities: ["AUDIO"] },
          sessionResumption: {},
          systemInstruction: { parts: [{ text: setup[:system_instruction] }] },
          tools: [{ functionDeclarations: setup[:tools] }],
          # Hold-to-talk: the browser marks the start and end of each question (activityStart / activityEnd), so Gemini's
          # own voice-activity detection is off. It must be locked here, not only in the browser's setup: Google keeps the
          # token's setup, and without this a spoken question got no answer at all (Gemini ignored the end marker and waited
          # for a pause in audio that stops when the key is released). Found on the first real run, 2026-12-18.
          realtimeInputConfig: { automaticActivityDetection: { disabled: true } },
          inputAudioTranscription: {},
          outputAudioTranscription: {}
        }
      }
    end

    def fail_with(reason, status: nil)
      raise(Error.new(reason, status:))
    end

    def model_path(model)
      model.start_with?("models/") ? model : "models/#{model}"
    end

    def post(key, body)
      uri = URI(ENDPOINT)
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["x-goog-api-key"] = key
      request.body = body.to_json
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
        http.request(request)
      end
      code = response.code.to_i
      fail_with(:rate_limited, status: code) if code == 429
      fail_with(:http_error, status: code) unless code.between?(200, 299)

      response.body
    rescue Net::OpenTimeout, Net::ReadTimeout
      fail_with(:timeout)
    rescue SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
      fail_with(:http_error, status: e.class.name.demodulize)
    end

    def parse_token(raw)
      token = JSON.parse(raw.to_s)["name"]
      fail_with(:bad_response) if token.blank?

      token
    rescue JSON::ParserError
      fail_with(:bad_response)
    end
  end
end
