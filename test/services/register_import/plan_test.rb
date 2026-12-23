require "test_helper"
require "tmpdir"

module RegisterImport
  class PlanTest < ActiveSupport::TestCase
    setup { @parliament = jurisdictions(:nz_parliament) }

    test "imports sections in the list format that the extraction schema produces" do
      plan = plan_for(person("New Person", [ { "key" => "gifts", "items" => [ "A hat" ] } ]))

      assert_difference("Interest.count", 1) { plan.apply! }
      assert_equal interest_categories(:gifts), Interest.last.interest_category
    end

    test "still imports sections in the older keyed format" do
      plan = plan_for(person("New Person", { "gifts" => { "id" => 13, "items" => [ "A hat" ] } }))

      assert_difference("Interest.count", 1) { plan.apply! }
    end

    test "planning changes nothing" do
      assert_no_difference([ "Interest.count", "PoliticalEntity.count", "Source.count" ]) do
        Report.new(plan_for(person("New Person", gifts("A hat")))).to_markdown
      end
    end

    test "importing the same file twice adds nothing" do
      entry = person("New Person", gifts("A hat"))
      plan_for(entry).apply!

      assert_no_difference([ "Interest.count", "PoliticalEntity.count", "Source.count" ]) { plan_for(entry).apply! }
    end

    test "matches an existing person whatever their title" do
      plan = plan_for(person("Hon Dr John Smith", gifts("A hat")))

      assert_equal political_entities(:john_smith), plan.entries.first.entity
      assert_no_difference("PoliticalEntity.count") { plan.apply! }
    end

    test "updates details that have changed" do
      plan = plan_for(person("John Smith", gifts("A hat"), "party" => "Green", "electorate" => "List"))
      plan.apply!

      membership = political_entity_jurisdictions(:john_smith_parliament).reload
      assert_equal [ "Green", "List", "member" ], [ membership.affiliation, membership.electorate, membership.role ]
    end

    test "a blank in the file does not wipe a stored detail" do
      assert_empty plan_for(person("John Smith", gifts("A hat"), "party" => "")).entries.first.detail_changes
    end

    test "backfilling an older register does not overwrite newer details" do
      plan = plan_for(person("John Smith", gifts("A hat"), "party" => "Green"), year: 2020)

      assert_empty plan.entries.first.detail_changes
    end

    test "compares interests with the previous register" do
      items = [
        { "key" => "company_directorships_and_controlling_interests", "items" => [ "Director of  Smith Holdings Ltd." ] },
        { "key" => "gifts", "items" => [ "A hat" ] }
      ]
      entry = plan_for(person("John Smith", items)).entries.first

      assert_equal [ "A hat" ], entry.added.map(&:description)
      assert_equal [ "Director of Smith Holdings Ltd." ], entry.unchanged.map(&:description)
      assert_equal [ interests(:john_smith_property) ], entry.gone
      assert_equal 2, entry.to_create.size
    end

    test "lists people who were in the previous register only" do
      assert_equal [ political_entities(:alice_brown) ], plan_for(person("John Smith", gifts("A hat"))).missing
    end

    test "a name used in another jurisdiction blocks the import until someone decides" do
      entry = person("Jane Doe", gifts("A hat"))
      plan = plan_for(entry)

      assert_not plan.ready?
      assert_match(/Jane Doe: could be #\d+ Jane Doe \(Wellington City Council\)/, plan.problems.first)
      assert_no_difference("Interest.count") { assert_raises(Plan::Blocked) { plan.apply! } }
    end

    test "a decision can link to the existing person" do
      jane = political_entities(:jane_doe)

      assert_no_difference("PoliticalEntity.count") do
        plan_for(person("Jane Doe", gifts("A hat")), decisions: { "Jane Doe" => jane.id }).apply!
      end
      assert_includes jane.jurisdictions.reload, @parliament
    end

    test "a decision can create a separate person with the same name" do
      assert_difference("PoliticalEntity.where(name: 'Jane Doe').count", 1) do
        plan_for(person("Jane Doe", gifts("A hat")), decisions: { "Jane Doe" => "new" }).apply!
      end
    end

    test "unknown categories, bad lines and repeated people block the import" do
      plan = plan_for(
        person("New Person", [ { "label" => "Yachts", "items" => [ "One" ] } ]),
        person("Hon New Person", gifts("A hat")),
        "{ nope"
      )

      assert_equal 3, plan.problems.size
      assert_no_difference("PoliticalEntity.count") { assert_raises(Plan::Blocked) { plan.apply! } }
    end

    test "a source name that belongs to another year blocks the import" do
      plan = plan_for(person("New Person", gifts("A hat")), source_name: sources(:register_2025).name)

      assert_match(/already exists for 2025/, plan.problems.first)
    end

    test "people sharing one PDF share a source, and people with their own PDF get their own" do
      Dir.mktmpdir do |root|
        %w[all.pdf a.pdf b.pdf].each { |file| File.write(File.join(root, file), "%PDF") }
        shared = [ "One", "Two" ].map { |name| person("#{name} Shared", gifts("A hat"), "source_file" => "all.pdf") }
        own = { "Ann Own" => "a.pdf", "Bea Own" => "b.pdf" }.map { |name, file| person(name, gifts("A hat"), "source_file" => file) }

        assert_difference("Source.count", 1) { plan_for(*shared, files_root: root).apply! }
        assert_difference("Source.count", 2) { plan_for(*own, files_root: root).apply! }
        assert_no_difference([ "Source.count", "Interest.count" ]) { plan_for(*own, files_root: root).apply! }
      end
    end

    test "records where the register came from" do
      plan_for(person("New Person", gifts("A hat"))).apply!

      assert_equal "https://example.com/register.pdf", Source.find_by!(name: "2026 Register").metadata["url"]
    end

    private

    def plan_for(*lines, year: 2026, source_name: "#{year} Register", decisions: {}, files_root: nil)
      Plan.new(
        lines: lines.map { |line| line.is_a?(String) ? line : line.to_json },
        jurisdiction: @parliament, source_name: source_name, source_year: year,
        source_url: "https://example.com/register.pdf", role: "member", decisions: decisions, files_roots: [ files_root ].compact
      )
    end

    def person(name, sections, **details) = { "name" => name, "sections" => sections }.merge(details.stringify_keys)
    def gifts(*items) = [ { "key" => "gifts", "items" => items } ]
  end
end
