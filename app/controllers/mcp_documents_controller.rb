# For councils whose website won't let the server download a file
class McpDocumentsController < ActionController::API
  include McpAuthentication

  def create
    draft = RegisterDraft.find_by!(id: params[:draft_id], status: "draft")
    upload = params.require(:file)
    raise RegisterDraftDocument::Rejected, "\"file\" must be an uploaded file" unless upload.respond_to?(:tempfile)

    document = RegisterDraftDocument.add(draft: draft, label: params.require(:label).to_s, io: upload.tempfile, url: params[:url].presence, content_type: upload.content_type)
    render json: Mcp::Toolbox.describe(document), status: :created
  rescue RegisterDraftDocument::Rejected, ActionController::ParameterMissing => e
    render json: { error: e.message }, status: :unprocessable_entity
  end
end
