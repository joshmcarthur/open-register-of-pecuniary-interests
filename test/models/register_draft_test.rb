require "test_helper"
require "support/register_draft_helper"

class RegisterDraftTest < ActiveSupport::TestCase
  include RegisterDraftHelper

  test "publishing links every interest to its file and page" do
    draft = publish(create_draft)

    assert_equal "published", draft.reload.status
    interests = Interest.joins(:source).where(sources: { name: "Example Register (as at 28 February 2026)" })
    assert_equal [ [ 1 ], [ 1 ], [ 2 ] ], interests.map(&:source_page_numbers).sort
    source = interests.first.source
    assert source.file.attached?
    assert_equal [ Date.new(2026, 2, 28), 2026, "https://example.govt.nz/register.pdf" ], [ source.as_at, source.year, source.metadata["url"] ]
  end

  test "a page can be given for each interest" do
    item = { "text" => "Return flights to Sydney paid by Example Trust", "pages" => [ 2 ] }
    publish(create_draft(entries: [ entry("Ana Example", [ 1, 2 ], "real_property" => [ "Family home, Karori" ], "overseas_travel" => [ item ]) ]))

    assert_equal [ 2 ], Interest.find_by!(description: item["text"]).source_page_numbers
  end

  test "interests without a real file and page are problems" do
    draft = create_draft(entries: [
      entry("No File", [ 1 ], file: "other", "gifts" => [ "A hat" ]),
      entry("No Pages", [], "gifts" => [ "A hat" ]),
      entry("Wrong Page", [ 9 ], "gifts" => [ "A hat" ])
    ])

    assert_equal 3, draft.evidence.problems.size
  end

  test "evidence shows how well the wording matches the page" do
    draft = create_draft(entries: [
      entry("Ana Example", [ 1 ], "real_property" => [ "Family home, Karori", "Karori, family home", "Holiday home, Taupō" ]),
      entry("Scanned Person", [ 3 ], "gifts" => [ "A hat" ])
    ])

    assert_equal %i[exact scattered missing unreadable], draft.evidence.findings.map(&:result)
  end

  test "wording on another page does not count" do
    draft = create_draft(entries: [ entry("Ana Example", [ 2 ], "real_property" => [ "Family home, Karori" ]) ])

    assert_equal :missing, draft.evidence.findings.first.result
  end

  test "an updated register replaces the earlier version for that year" do
    publish(create_draft)
    kept = Interest.find_by!(description: "Family home, Karori")
    update = create_draft(as_at: Date.new(2026, 7, 15), entries: [ entry("Ana Example", [ 1 ], "real_property" => [ "Family home, Karori" ], "gifts" => [ "Register of Pecuniary Interests" ]) ])

    assert_equal 1, update.plan.entries.first.to_remove.size
    publish(update)

    assert_equal [ "Family home, Karori", "Register of Pecuniary Interests" ], person("Councillor Ana Example").interests.pluck(:description).sort
    assert_equal Date.new(2026, 7, 15), kept.reload.source.as_at
    assert_equal 1, person("Mayor Example, Pat").interests.count, "people who are not in the update keep theirs"
  end

  test "a register for a new year leaves earlier years alone" do
    publish(create_draft(as_at: Date.new(2025, 2, 28)))

    assert_difference("Interest.count", 3) { publish(create_draft) }
  end

  test "answers like N/A are not interests" do
    draft = create_draft(entries: [ entry("Sam Nothing", [ 2 ], "gifts" => [ "N/A", "Nil.", "Not applicable", "-" ]) ])

    assert_empty draft.evidence.findings
    assert draft.plan.ready?
  end

  test "saving someone again replaces them" do
    draft = create_draft
    draft.save_entries([ entry("Pat Example", [ 2 ]) ])

    assert_equal [ "Councillor Ana Example", "Pat Example" ], draft.entries.pluck("name")
  end

  test "a failed publish changes nothing and says why" do
    draft = create_draft(entries: [ entry("Jane Doe", [ 1 ], "real_property" => [ "Family home, Karori" ]) ])
    assert_no_difference("Interest.count") { publish(draft) }

    assert_equal "draft", draft.reload.status
    assert_match(/Jane Doe: could be/, draft.last_error)
  end

  test "a web page that is really a block or a loading screen is refused" do
    Tempfile.create do |file|
      file.write("<html><body>Checking your browser</body></html>")
      file.rewind
      error = assert_raises(RegisterDraftDocument::Rejected) { RegisterDraftDocument.add(draft: create_draft, label: "page", io: file) }
      assert_match "browser", error.message
    end
  end

  test "web pages, spreadsheets, Word and CSV files can be sources too" do
    { "html" => "web_page", "xlsx" => "spreadsheet", "docx" => "word", "csv" => "csv" }.each do |extension, kind|
      draft = create_draft(jurisdiction: jurisdictions(:auckland_council), name: "Register as #{extension}", entries: [])
      document = File.open(REGISTER.sub_ext(".#{extension}"), "rb") { |file| RegisterDraftDocument.add(draft: draft, label: "source", io: file, url: "https://example.govt.nz/register") }
      people = [ entry("Ana Example", nil, file: "source", "real_property" => [ "Family home, Karori" ]), entry("Pat Example", nil, file: "source", "overseas_travel" => [ "Return flights to Sydney paid by Example Trust" ]) ]
      people.each { |person| person["pages"] = [ 2 ] } if kind == "spreadsheet"
      draft.save_entries(people)

      assert_equal kind, document.kind
      assert_empty draft.reload.evidence.problems, extension
      assert_equal({ exact: 2 }, draft.evidence.counts, extension)

      publish(draft)
      assert_equal kind, person("Pat Example").interests.first.source.metadata["kind"]
    end
  end

  test "a spreadsheet needs the sheet" do
    draft = create_draft(entries: [ entry("Ana Example", nil, file: "sheets", "real_property" => [ "Family home, Karori" ]) ])
    File.open(REGISTER.sub_ext(".xlsx"), "rb") { |file| RegisterDraftDocument.add(draft: draft, label: "sheets", io: file) }

    assert_equal [ "Ana Example: every interest needs a sheet number" ], draft.reload.evidence.problems
  end

  private

  def publish(draft)
    draft.update!(status: "publishing")
    PublishRegisterJob.perform_now(draft)
    draft
  end

  def person(name) = PoliticalEntity.find_by!(name: name)
end
