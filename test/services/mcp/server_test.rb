require "test_helper"
require "support/register_draft_helper"

module Mcp
  class ServerTest < ActiveSupport::TestCase
    include RegisterDraftHelper

    Urls = Struct.new(:base) do
      def upload(draft) = "#{base}/upload/#{draft.id}"
      def review(draft) = "#{base}/review/#{draft.id}"
    end

    setup { @server = Server.new(Toolbox.new(urls: Urls.new("https://orpi.test"))) }

    test "introduces itself and lists its tools" do
      assert_equal "2025-06-18", request("initialize", protocolVersion: "2025-06-18").dig(:result, :protocolVersion)
      assert_nil @server.handle({ "jsonrpc" => "2.0", "method" => "notifications/initialized" })

      names = request("tools/list").dig(:result, :tools).pluck(:name)
      assert_includes names, "check_draft"
      assert_empty names.grep(/publish|decide/)
    end

    test "prepares a draft without touching what is published" do
      assert_no_difference([ "Interest.count", "PoliticalEntity.count", "Source.count" ]) do
        id = tool("create_draft", jurisdiction: "auckland-council", name: "Register", as_at: "2026-02-28", page_url: "https://example.govt.nz", role: "Councillor")["draft_id"]
        File.open(REGISTER, "rb") { |file| RegisterDraftDocument.add(draft: RegisterDraft.find(id), label: "register", io: file) }

        assert_match(/page 1 of 3.*Doe Holdings Limited/m, text("read_pages", draft_id: id, file: "register", first: 1, last: 1))
        picture = call("view_page", { draft_id: id, file: "register", page: 3 })[:content].first
        assert_equal [ "image", "image/jpeg", "\xFF\xD8".b ], [ picture[:type], picture[:mimeType], Base64.decode64(picture[:data])[0, 2] ]
        assert_equal 2, tool("save_entries", draft_id: id, entries: example_entries)["people_in_draft"]

        check = tool("check_draft", draft_id: id)
        assert_equal [ [], { "exact" => 3 }, "https://orpi.test/review/#{id}" ], check.values_at("fix_these", "wording", "review_url")
      end
    end

    test "leaves deciding who someone is to the reviewer" do
      draft = create_draft(entries: [ entry("Jane Doe", [ 1 ]) ])
      check = tool("check_draft", draft_id: draft.id)

      assert_empty check["fix_these"]
      assert_match(/Jane Doe: could be/, check["for_the_reviewer"].first)
    end

    test "explains mistakes" do
      assert_match "no jurisdiction", failure("create_draft", jurisdiction: "nowhere", name: "R", as_at: "2026-02-28", page_url: "x", role: "y")
      assert_match "Missing: draft_id", failure("check_draft")
      assert_match "Unknown: publish", failure("check_draft", draft_id: 1, publish: true)
      assert_match "no tool called", failure("instance_eval")
      assert_equal(-32601, request("resources/list").dig(:error, :code))
    end

    test "a published draft can't be changed" do
      draft = create_draft
      draft.update!(status: "published")

      assert_match "is published", failure("save_entries", draft_id: draft.id, entries: example_entries)
    end

    test "remembers notes about a council" do
      tool("save_notes", jurisdiction: "auckland-council", register_url: "https://example.govt.nz", notes: "One wide table")
      found = tool("list_jurisdictions", search: "auckland")["jurisdictions"].first

      assert_equal [ "https://example.govt.nz", "One wide table" ], found.values_at("register_url", "notes")
    end

    private

    def request(method, **params)
      @server.handle({ "jsonrpc" => "2.0", "id" => 1, "method" => method, "params" => params.as_json })
    end

    def call(name, arguments) = request("tools/call", name: name, arguments: arguments)[:result]

    def text(name, **arguments)
      result = call(name, arguments)
      assert_not result[:isError], result[:content].first[:text]
      result[:content].first[:text]
    end

    def tool(name, **arguments) = JSON.parse(text(name, **arguments))

    def failure(name, **arguments)
      result = call(name, arguments)
      assert result[:isError]
      result[:content].first[:text]
    end
  end
end
