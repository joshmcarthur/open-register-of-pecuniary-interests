require "test_helper"

module RegisterImport
  class SourceCheckTest < ActiveSupport::TestCase
    TEXT = <<~TEXT
      Hon Ana Example (Labour, List)
      6   Real property
          Family home, jointly owned,
          Lower Hutt
      Ben Skipped (National, Waitaki)
      12  Gifts
          A hat
    TEXT

    test "finds made-up wording and skipped people, but allows wrapped lines" do
      record = Record.new({ "name" => "Hon Ana Example", "sections" => [
        { "key" => "real_property", "items" => [ "Family home, jointly owned, Lower Hutt", "Holiday home, Taupō" ] }
      ] }, resolver: CategoryResolver.new)
      check = SourceCheck.new(text: TEXT, records: [ record ])

      assert_equal [ [ "Hon Ana Example", "Holiday home, Taupō" ] ], check.unsupported
      assert_equal [ "Ben Skipped" ], check.headings_without_entry
      assert_empty check.names_not_in_source
    end
  end
end
