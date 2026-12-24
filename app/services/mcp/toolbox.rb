module Mcp
  # What an agent can do: look things up, and prepare drafts. There is
  # deliberately no tool to publish, or to decide that two people are the same.
  class Toolbox
    INSTRUCTIONS = <<~TEXT.squish
      Prepares draft registers of pecuniary interests for New Zealand's Parliament and councils. A person reviews and
      publishes each draft. Order: list_jurisdictions, create_draft, add_document, read_pages or view_page, save_entries,
      check_draft. Registers come as PDFs, scans, web pages, spreadsheets and Word files, so choose how to read each one.
      Copy the wording of every interest exactly, and give the page or sheet it is on.
    TEXT

    # The Local Government Act 2002 sets what councillors declare, so its
    # clauses are a better guide to the category than a council's own headings.
    CATEGORY_GUIDE = {
      "company_directorships_and_controlling_interests" => "s 54E(1)(a): companies they direct, or hold over 10% of votes in",
      "other_companies_and_business_entities" => "s 54E(1)(b): other companies or businesses they have a pecuniary interest in",
      "employment" => "s 54E(1)(c): employers",
      "trusts" => "s 54E(1)(d): trusts they have a beneficial interest in",
      "organisations_seeking_government_funding" => "s 54E(1)(e): organisations or trusts they belong to or govern that seek council funding",
      "appointments_to_organisations" => "s 54E(1)(f): appointments held because they are an elected member",
      "real_property" => "s 54E(1)(g) and (h): property they own, or that is held by a trust they benefit from",
      "overseas_travel" => "s 54F(1)(a): travel paid for by someone else",
      "gifts" => "s 54F(1)(b): gifts",
      "payments_for_activities" => "s 54F(1)(c): payments for activities"
    }.freeze

    ITEM = {
      anyOf: [
        { type: "string" },
        { type: "object", properties: { text: { type: "string" }, pages: { type: "array", items: { type: "integer" } } }, required: %w[text pages] }
      ]
    }.freeze

    ENTRY = {
      type: "object",
      properties: {
        name: { type: "string", description: "First name then surname, spelled as printed. Put council titles such as Mayor or Cr in role instead" },
        role: { type: "string", description: "Such as Mayor, Councillor or Community Board member" },
        party: { type: "string", description: "Leave out if not printed" },
        electorate: { type: "string", description: "Electorate, ward or constituency. Leave out if not printed" },
        file: { type: "string", description: "Label of the document this entry is in" },
        pages: { type: "array", items: { type: "integer" }, description: "Pages of a PDF, or sheets of a spreadsheet, that hold this entry. The first is 1. Leave out for web pages, Word and CSV" },
        sections: {
          type: "array",
          items: {
            type: "object",
            properties: {
              key: { type: "string", description: "Category key, from list_jurisdictions" },
              items: { type: "array", items: ITEM, description: "Exact wording, one interest each. Use { text, pages } if the entry covers several pages" }
            },
            required: %w[key items]
          }
        }
      },
      required: %w[name file sections]
    }.freeze

    DRAFT = { draft_id: { type: "integer" } }.freeze

    def self.schema(properties, required: properties.keys.map(&:to_s))
      { type: "object", properties: properties, required: required, additionalProperties: false }
    end

    TOOLS = {
      "list_jurisdictions" => [
        "Parliament and councils, with the date of the register we have, where it was found last time, and the category keys. Start here.",
        schema({ search: { type: "string", description: "Part of a name" } }, required: [])
      ],
      "list_people" => [
        "People already recorded for a jurisdiction, to compare names with. Titles and macrons are ignored when matching, so never change a spelling to make it match.",
        schema({ jurisdiction: { type: "string", description: "Slug" } })
      ],
      "create_draft" => [
        "Starts a draft register. Nothing in it is public until a person publishes it.",
        schema({
          jurisdiction: { type: "string", description: "Slug" },
          name: { type: "string", description: "The document's own title, without the date" },
          as_at: { type: "string", description: "Date the information is current to, YYYY-MM-DD. For an updated register, the date of the update" },
          page_url: { type: "string", description: "Web page the register is on, or that links to it" },
          role: { type: "string", description: "Role for people whose own is not printed, such as Councillor" }
        })
      ],
      "add_document" => [
        "Downloads a source into a draft and keeps a copy: a PDF, web page, .xlsx, .csv or .docx. Add one per person if that is how they are published. If the page needs JavaScript or the website blocks this, save it from a browser and send it to upload_url.",
        schema(DRAFT.merge(url: { type: "string" }, label: { type: "string", description: "Short name. If there is one per person, use the person's name" }))
      ],
      "read_pages" => [
        "Text of up to 5 pages or sheets. Table cells are separated by | in everything but PDFs, which are laid out as printed.",
        schema(DRAFT.merge(file: { type: "string" }, first: { type: "integer" }, last: { type: "integer" }))
      ],
      "view_page" => [
        "One PDF page as a picture. Use it for scans, and when the text of a table is jumbled.",
        schema(DRAFT.merge(file: { type: "string" }, page: { type: "integer" }))
      ],
      "save_entries" => [
        "Adds people to a draft, or replaces them if they are already in it. Send 10 to 20 at a time. Include people with nothing to declare, with no sections.",
        schema(DRAFT.merge(entries: { type: "array", items: ENTRY }))
      ],
      "remove_entry" => [
        "Takes someone out of a draft, such as a heading saved as a person by mistake.",
        schema(DRAFT.merge(name: { type: "string" }))
      ],
      "check_draft" => [
        "Checks every interest against its page, and compares the draft with what is published. Fix what you can, then give the person the review link.",
        schema(DRAFT)
      ],
      "save_notes" => [
        "Remembers where a jurisdiction publishes its register and what is unusual about its layout, for next time. Notes about documents only, never about people.",
        schema({ jurisdiction: { type: "string" }, register_url: { type: "string" }, notes: { type: "string", description: "Replaces the previous notes" } })
      ]
    }.freeze

    def initialize(urls:)
      @urls = urls
    end

    def definitions
      TOOLS.map { |name, (description, schema)| { name: name, description: description, inputSchema: schema } }
    end

    def call(name, arguments)
      raise ToolError, "There is no tool called #{name}" unless TOOLS.key?(name)

      schema = TOOLS[name].last
      missing = schema[:required].reject { |key| arguments[key].present? || arguments[key] == false }
      raise ToolError, "Missing: #{missing.to_sentence}" if missing.any?
      unknown = arguments.keys - schema[:properties].keys.map(&:to_s)
      raise ToolError, "Unknown: #{unknown.to_sentence}" if unknown.any?

      send(name, **arguments.symbolize_keys)
    rescue ActiveRecord::RecordInvalid => e
      raise ToolError, e.message
    end

    private

    def list_jurisdictions(search: "")
      latest = Interest.latest_register.group("political_entity_jurisdictions.jurisdiction_id").maximum("sources.year")
      as_at = Source.joins(interests: :political_entity_jurisdiction).group("political_entity_jurisdictions.jurisdiction_id").maximum(:as_at)
      found = Jurisdiction.order(:name).uniq(&:slug).select { |jurisdiction| jurisdiction.name.downcase.include?(search.downcase) }
      {
        jurisdictions: found.map do |jurisdiction|
          {
            slug: jurisdiction.slug, name: jurisdiction.name, type: jurisdiction.jurisdiction_type,
            latest_year: latest[jurisdiction.id], as_at: as_at[jurisdiction.id],
            register_url: jurisdiction.register_url, notes: jurisdiction.register_notes,
            open_drafts: RegisterDraft.where(jurisdiction: jurisdiction, status: "draft").pluck(:id).presence
          }.compact
        end,
        categories: RegisterImport::CategoryResolver.new.canonical.map { |category| { key: category.key, label: category.label, guide: CATEGORY_GUIDE[category.key] }.compact }
      }
    end

    def list_people(jurisdiction:)
      memberships = find_jurisdiction(jurisdiction).political_entity_jurisdictions.includes(:political_entity)
      counts = Interest.latest_register.group(:political_entity_jurisdiction_id).count
      memberships.map { |membership| { name: membership.political_entity.name, role: membership.role, latest_interests: counts[membership.id].to_i } }
    end

    def create_draft(jurisdiction:, name:, as_at:, page_url:, role:)
      date = begin
        Date.iso8601(as_at)
      rescue Date::Error
        raise ToolError, "as_at must be a date like 2026-02-28"
      end
      raise ToolError, "as_at is in the future" if date.future?

      draft = RegisterDraft.new(jurisdiction: find_jurisdiction(jurisdiction), name: name.squish, as_at: date, page_url: page_url, role: role)
      raise ToolError, "\"#{draft.source_name}\" has already been published" if Source.exists?(name: draft.source_name)

      draft.save!
      { draft_id: draft.id, year: date.year, upload_url: @urls.upload(draft), upload_help: "POST the file as multipart fields \"file\" and \"label\", with the same bearer token" }
    end

    def add_document(draft_id:, url:, label:)
      draft = find_draft(draft_id)
      document = PublicDocumentFetcher.fetch(url) do |file, content_type, charset|
        RegisterDraftDocument.add(draft: draft, label: label, io: file, url: url, content_type: content_type, charset: charset)
      end
      self.class.describe(document)
    rescue PublicDocumentFetcher::Refused, RegisterDraftDocument::Rejected => e
      raise ToolError, e.message
    end

    def read_pages(draft_id:, file:, first:, last:)
      document = find_document(find_draft(draft_id), file)
      text = document.text
      part = document.part_name || "part"
      first, last = [ first, last ].map(&:to_i)
      raise ToolError, "#{part.capitalize}s run from 1 to #{text.part_count}" unless first.between?(1, text.part_count) && last >= first

      (first..[ last, first + 4, text.part_count ].min).map do |number|
        "--- #{part} #{number} of #{text.part_count} ---\n#{text.blank?(number) ? "(no text: probably a scan, so use view_page)" : text.part(number)}"
      end.join("\n")
    end

    def view_page(draft_id:, file:, page:)
      document = find_document(find_draft(draft_id), file)
      raise ToolError, "Pages run from 1 to #{document.text.part_count}" unless page.to_i.between?(1, document.text.part_count)

      Picture.new(document.page_image(page.to_i), "image/jpeg")
    rescue RegisterDraftDocument::Rejected => e
      raise ToolError, e.message
    end

    def save_entries(draft_id:, entries:)
      draft = find_draft(draft_id)
      raise ToolError, "entries must be a list" unless entries.is_a?(Array) && entries.all?(Hash)
      raise ToolError, "Every entry needs a name" if entries.any? { |entry| entry["name"].blank? }

      draft.save_entries(entries)
      { people_in_draft: draft.entries.size, saved: entries.size }
    end

    def remove_entry(draft_id:, name:)
      draft = find_draft(draft_id)
      draft.remove_entry(name)
      { people_in_draft: draft.entries.size }
    end

    def check_draft(draft_id:)
      draft = find_draft(draft_id)
      plan = draft.plan
      evidence = draft.evidence
      to_check = evidence.needs_a_look
      {
        fix_these: evidence.problems + (plan.problems - plan.undecided.map { |person| person[:problem] }),
        for_the_reviewer: plan.undecided.map { |person| person[:problem] },
        wording: evidence.counts,
        wording_not_found_as_written: to_check.first(60).map { |finding| finding.to_h },
        wording_help: "scattered: the words are on the page but not together. missing: at least one is not on the page. unreadable: a scan, so check by eye.",
        changes: plan.summary,
        missing_people: plan.missing.map(&:name),
        no_interests: plan.entries.select { |entry| entry.record.declarations.empty? }.map { |entry| entry.record.name },
        review_url: @urls.review(draft)
      }
    end

    def save_notes(jurisdiction:, register_url:, notes:)
      find_jurisdiction(jurisdiction).update!(register_url: register_url, register_notes: notes.truncate(2000))
      { saved: true }
    end

    def self.describe(document)
      scanned = (1..document.text.part_count).select { |number| document.text.blank?(number) }
      { file: document.label, kind: document.kind, pages: document.text.part_count, pages_without_text: scanned.presence }.compact
    end

    def find_jurisdiction(slug)
      Jurisdiction.find_by(slug: slug) || raise(ToolError, "There is no jurisdiction with the slug \"#{slug}\"")
    end

    def find_draft(id)
      draft = RegisterDraft.find_by(id: id) || raise(ToolError, "There is no draft #{id}")
      raise ToolError, "Draft #{id} is #{draft.status}, so it can't be used" unless draft.draft?

      draft
    end

    def find_document(draft, label)
      draft.documents.find_by(label: label) || raise(ToolError, "The draft has no document called \"#{label}\". It has: #{draft.documents.pluck(:label).to_sentence.presence || "none"}")
    end
  end
end
