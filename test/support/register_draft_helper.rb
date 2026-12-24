module RegisterDraftHelper
  REGISTER = Rails.root.join("test/fixtures/files/register.pdf")

  def create_draft(jurisdiction: jurisdictions(:auckland_council), name: "Example Register", as_at: Date.new(2026, 2, 28), entries: example_entries, **attributes)
    draft = RegisterDraft.create!(jurisdiction: jurisdiction, name: name, as_at: as_at, role: "Councillor", page_url: "https://example.govt.nz/register", **attributes)
    File.open(REGISTER, "rb") { |file| RegisterDraftDocument.add(draft: draft, label: "register", io: file, url: "https://example.govt.nz/register.pdf") }
    draft.save_entries(entries)
    draft
  end

  def example_entries
    [
      entry("Councillor Ana Example", [ 1 ], "company_directorships_and_controlling_interests" => [ "Doe Holdings Limited (sole director)" ], "real_property" => [ "Family home, Karori" ]),
      entry("Mayor Example, Pat", [ 2 ], "overseas_travel" => [ "Return flights to Sydney paid by Example Trust" ])
    ]
  end

  def entry(name, pages, file: "register", **sections)
    { "name" => name, "file" => file, "pages" => pages, "sections" => sections.map { |key, items| { "key" => key, "items" => items } } }
  end
end
