require "test_helper"

module RegisterImport
  class NameKeyTest < ActiveSupport::TestCase
    test "ignores titles, macrons, punctuation and case" do
      assert_equal NameKey.for("Ana O'Neil-Tamati"), NameKey.for("Rt Hon Dr Ana O’Neil Tāmati")
      assert_equal NameKey.for("Jane Doe"), NameKey.for("Deputy Mayor Jane DOE")
    end

    test "turns surname-first names around" do
      assert_equal "pat example", NameKey.for("Mayor Example, Pat")
      assert_equal "pat example jp", NameKey.for("Pat Example, JP")
    end

    test "keeps names that only start like a title" do
      assert_equal "drew honore", NameKey.for("Drew Honoré")
    end
  end
end
