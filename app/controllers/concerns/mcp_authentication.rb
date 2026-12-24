# Used by the endpoints an agent calls. They don't exist unless a token is set.
module McpAuthentication
  extend ActiveSupport::Concern

  included do
    include ActionController::HttpAuthentication::Token::ControllerMethods
    before_action :require_configuration, :require_same_origin, :require_token
  end

  private

  def expected_token = ENV["ORPI_MCP_TOKEN"].to_s

  def require_configuration
    head :not_found if expected_token.length < 32
  end

  # Agents don't send an Origin. A web page would, and has no business here.
  def require_same_origin
    head :forbidden if request.headers["Origin"].present? && request.headers["Origin"] != request.base_url
  end

  def require_token
    authenticate_or_request_with_http_token("ORPI") do |token, _options|
      ActiveSupport::SecurityUtils.secure_compare(token, expected_token)
    end
  end
end
