require "test_helper"

module RegisterImport
  class CategoryResolverTest < ActiveSupport::TestCase
    setup do
      @duplicate = InterestCategory.create!(key: "beneficial_interests_in_and_trusteeships_of_trusts", label: interest_categories(:trusts).label)
      @resolver = CategoryResolver.new
    end

    test "resolves keys, labels, numbered headings and Parliament's wording" do
      assert_equal interest_categories(:real_property), @resolver.resolve(key: "real_property")
      assert_equal interest_categories(:real_property), @resolver.resolve(label: "6 Real property")
      assert_equal interest_categories(:overseas_travel), @resolver.resolve(label: "Overseas travel costs")
      assert_equal interest_categories(:payments_for_activities), @resolver.resolve(label: "Payment for activities")
      assert_nil @resolver.resolve(key: 6, label: nil)
    end

    test "uses one of the two trusts categories" do
      assert_equal interest_categories(:trusts), @resolver.resolve(key: @duplicate.key)
      assert_equal 14, @resolver.canonical.size
    end
  end
end
