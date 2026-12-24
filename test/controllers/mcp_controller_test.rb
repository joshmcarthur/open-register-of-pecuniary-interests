require "test_helper"
require "support/register_draft_helper"

class McpControllerTest < ActionDispatch::IntegrationTest
  include RegisterDraftHelper

  TOKEN = "t" * 64

  setup { ENV["ORPI_MCP_TOKEN"] = TOKEN }
  teardown { ENV.delete("ORPI_MCP_TOKEN") }

  test "does not exist until a token is set" do
    ENV.delete("ORPI_MCP_TOKEN")
    ping
    assert_response :not_found
  end

  test "needs the right token" do
    ping(token: nil)
    assert_response :unauthorized
    ping(token: "wrong")
    assert_response :unauthorized
  end

  test "refuses requests from other websites" do
    ping(headers: { "Origin" => "https://evil.example" })
    assert_response :forbidden
  end

  test "answers, and accepts notifications" do
    ping
    assert_response :success
    assert_equal({ "jsonrpc" => "2.0", "id" => 1, "result" => {} }, response.parsed_body)

    send_message({ jsonrpc: "2.0", method: "notifications/initialized" })
    assert_response :accepted

    get "/mcp", headers: { "Authorization" => "Bearer #{TOKEN}" }
    assert_response :method_not_allowed
  end

  test "accepts an uploaded PDF" do
    draft = create_draft
    path = mcp_draft_documents_path(draft)

    post path, params: { label: "second", file: Rack::Test::UploadedFile.new(REGISTER, "application/pdf") }
    assert_response :unauthorized

    post path, params: { label: "second", file: Rack::Test::UploadedFile.new(REGISTER, "application/pdf") }, headers: { "Authorization" => "Bearer #{TOKEN}" }
    assert_response :created
    assert_equal [ "second", "pdf", 3, [ 3 ] ], response.parsed_body.values_at("file", "kind", "pages", "pages_without_text")
  end

  private

  def ping(token: TOKEN, headers: {})
    send_message({ jsonrpc: "2.0", id: 1, method: "ping" }, token: token, headers: headers)
  end

  def send_message(message, token: TOKEN, headers: {})
    headers = headers.merge("Authorization" => "Bearer #{token}") if token
    post "/mcp", params: message.to_json, headers: headers.merge("Content-Type" => "application/json")
  end
end
