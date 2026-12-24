class McpController < ActionController::API
  include McpAuthentication

  Urls = Struct.new(:controller) do
    def upload(draft) = controller.mcp_draft_documents_url(draft)
    def review(draft) = controller.register_draft_url(draft)
  end

  def create
    answer = server.handle(JSON.parse(request.raw_post))
    answer ? render(json: answer) : head(:accepted)
  rescue JSON::ParserError
    render json: { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Not valid JSON" } }, status: :bad_request
  end

  # We never start a conversation with the client, so there is no event stream
  def unsupported
    head :method_not_allowed
  end

  private

  def server
    Mcp::Server.new(Mcp::Toolbox.new(urls: Urls.new(self)), instructions: Mcp::Toolbox::INSTRUCTIONS)
  end
end
