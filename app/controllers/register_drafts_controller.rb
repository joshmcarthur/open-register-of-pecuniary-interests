class RegisterDraftsController < ApplicationController
  skip_before_action :set_default_cache_headers
  before_action :require_reviewer, :set_no_cache_headers
  before_action :set_draft, except: :index

  def index
    @drafts = RegisterDraft.includes(:jurisdiction).order(updated_at: :desc).limit(100)
  end

  def show
    @plan = @draft.plan if @draft.draft?
    @evidence = @draft.evidence
    @documents = @draft.documents.with_attached_file.index_by(&:label)
  end

  # Who a person is, when their name is already in use
  def update
    allowed = @draft.plan.undecided.to_h { |person| [ person[:name], person[:candidates].map { |candidate| candidate[:id].to_s } + [ "new" ] ] }
    answers = params.fetch(:decisions, {}).to_unsafe_h.select { |name, answer| allowed[name]&.include?(answer) }
    @draft.update!(decisions: @draft.decisions.merge(answers.transform_values { |answer| answer == "new" ? answer : answer.to_i }))
    redirect_to register_draft_path(@draft)
  end

  def publish
    return redirect_to(register_draft_path(@draft), alert: "The draft changed after you opened it. Please look again.") if params[:digest] != @draft.digest

    problems = @draft.evidence.problems + @draft.plan.problems
    return redirect_to(register_draft_path(@draft), alert: "Fix the problems first.") if problems.any?

    # Only one request can move it on from "draft"
    if RegisterDraft.where(id: @draft.id, status: "draft").update_all(status: "publishing", updated_at: Time.current) == 1
      PublishRegisterJob.perform_later(@draft.reload)
    end
    redirect_to register_draft_path(@draft), notice: "Publishing. This can take a few minutes."
  end

  def discard
    @draft.update!(status: "discarded") if @draft.draft?
    redirect_to register_drafts_path
  end

  private

  def set_draft
    @draft = RegisterDraft.find(params[:id])
  end

  def require_reviewer
    password = ENV["ORPI_REVIEW_PASSWORD"].to_s
    return head(:not_found) if password.length < 12

    authenticate_or_request_with_http_basic("ORPI drafts") do |name, given|
      ActiveSupport::SecurityUtils.secure_compare(name, "reviewer") & ActiveSupport::SecurityUtils.secure_compare(given, password)
    end
  end
end
