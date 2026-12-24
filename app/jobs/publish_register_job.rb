class PublishRegisterJob < ApplicationJob
  queue_as :default

  def perform(draft)
    return unless draft.status == "publishing"

    draft.transaction do
      draft.plan.apply!
      draft.update!(status: "published", published_at: Time.current, last_error: nil)
    end
  rescue StandardError => e
    draft.reload.update!(status: "draft", last_error: e.message.truncate(1000))
    raise unless e.is_a?(RegisterImport::Plan::Blocked)
  end
end
