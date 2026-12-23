require "test_helper"

module RegisterImport
  class NameKeyTest < ActiveSupport::TestCase
    test "ignores titles, macrons, punctuation and case" do
      assert_equal NameKey.for("Ana O'Neil-Tamati"), NameKey.for("Rt Hon Dr Ana O’Neil Tāmati")
      assert_equal NameKey.for("Jane Doe"), NameKey.for("Deputy Mayor Jane DOE")
    end

    test "keeps names that only start like a title" do
      assert_equal "drew honore", NameKey.for("Drew Honoré")
    end
  end
end
