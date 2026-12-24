module Mcp
  class ToolError < StandardError; end
  Picture = Struct.new(:data, :type)

  # The parts of the Model Context Protocol that a server with only tools needs.
  # Stateless: each message is answered on its own.
  class Server
    PROTOCOL_VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26 2024-11-05].freeze

    def initialize(toolbox, instructions: nil)
      @toolbox = toolbox
      @instructions = instructions
    end

    # Returns the reply, or nil for a notification.
    def handle(message)
      return failure(nil, -32600, "Invalid request") unless message.is_a?(Hash) && message["method"].is_a?(String)
      return unless message.key?("id")

      reply(message)
    end

    private

    def reply(message)
      id = message["id"]
      params = message["params"] || {}

      case message["method"]
      when "initialize" then success(id, introduction(params))
      when "ping" then success(id, {})
      when "tools/list" then success(id, { tools: @toolbox.definitions })
      when "tools/call" then success(id, call(params))
      else failure(id, -32601, "Unknown method: #{message["method"]}")
      end
    end

    def introduction(params)
      asked_for = params["protocolVersion"]
      {
        protocolVersion: PROTOCOL_VERSIONS.include?(asked_for) ? asked_for : PROTOCOL_VERSIONS.first,
        capabilities: { tools: {} },
        serverInfo: { name: "orpi", title: "Open Register of Pecuniary Interests", version: "1.0.0" },
        instructions: @instructions
      }.compact
    end

    def call(params)
      { content: [ content(@toolbox.call(params["name"], params["arguments"] || {})) ], isError: false }
    rescue ToolError => e
      { content: [ { type: "text", text: e.message } ], isError: true }
    end

    def content(result)
      case result
      when Picture then { type: "image", data: Base64.strict_encode64(result.data), mimeType: result.type }
      when String then { type: "text", text: result }
      else { type: "text", text: JSON.pretty_generate(result) }
      end
    end

    def success(id, result) = { jsonrpc: "2.0", id: id, result: result }
    def failure(id, code, message) = { jsonrpc: "2.0", id: id, error: { code: code, message: message } }
  end
end
