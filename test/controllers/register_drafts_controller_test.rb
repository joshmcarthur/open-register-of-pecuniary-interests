require "test_helper"
require "support/register_draft_helper"

class RegisterDraftsControllerTest < ActionDispatch::IntegrationTest
  include RegisterDraftHelper
  include ActiveJob::TestHelper

  PASSWORD = "correct horse battery"

  setup { ENV["ORPI_REVIEW_PASSWORD"] = PASSWORD }
  teardown { ENV.delete("ORPI_REVIEW_PASSWORD") }

  test "is private, and is never cached" do
    get register_drafts_path
    assert_response :unauthorized

    get register_draft_path(create_draft), headers: signed_in
    assert_response :success
    assert_match "no-store", response.headers["Cache-Control"]

    ENV.delete("ORPI_REVIEW_PASSWORD")
    get register_drafts_path, headers: signed_in
    assert_response :not_found
  end

  test "shows each interest with a link to its page" do
    get register_draft_path(create_draft), headers: signed_in

    assert_select "summary", /Councillor Ana Example/
    assert_select "li", /Real property.*Family home, Karori/m
    assert_select "a[href*='#page=2']", /page 2/
    assert_select "button", "Publish"
  end

  test "publishes what the reviewer saw" do
    draft = create_draft
    perform_enqueued_jobs { post publish_register_draft_path(draft), params: { digest: draft.digest }, headers: signed_in }

    assert_equal "published", draft.reload.status
    assert_equal 3, Interest.joins(:source).where(sources: { name: draft.source_name }).count
  end

  test "does not publish a draft that has changed since" do
    draft = create_draft
    seen = draft.digest
    draft.save_entries([ entry("Someone New", [ 1 ]) ])

    assert_no_enqueued_jobs { post publish_register_draft_path(draft), params: { digest: seen }, headers: signed_in }
    assert draft.reload.draft?
  end

  test "asks who someone is before publishing" do
    draft = create_draft(entries: [ entry("Jane Doe", [ 1 ], "real_property" => [ "Family home, Karori" ]) ])
    get register_draft_path(draft), headers: signed_in
    assert_select "button", text: "Publish", count: 0
    assert_select "legend", "Jane Doe"

    patch register_draft_path(draft), params: { decisions: { "Jane Doe" => "999999" } }, headers: signed_in
    assert_empty draft.reload.decisions

    patch register_draft_path(draft), params: { decisions: { "Jane Doe" => political_entities(:jane_doe).id } }, headers: signed_in
    assert_equal political_entities(:jane_doe), draft.reload.plan.entries.first.entity
  end

  private

  def signed_in = { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("reviewer", PASSWORD) }
end
