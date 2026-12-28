require "test_helper"

# Adds a 2026 register for Parliament only. The councils stay on 2025.
class LatestRegisterStatsTest < ActiveSupport::TestCase
  setup do
    @register = Source.create!(name: "Register of Pecuniary Interests 2026", year: 2026)
    declare("Director of Smith Holdings Ltd")
  end

  test "each jurisdiction uses its own newest register" do
    assert_equal [ "Director of Smith Holdings Ltd", interests(:bob_wilson_trust).description, interests(:jane_doe_employment).description ].sort,
      Interest.latest_register.pluck(:description).sort
  end

  test "homepage shows the latest registers and the total for all years" do
    stats = HomepageStats.send(:new)

    assert_equal 3, stats.declared_interests_count
    assert_equal 6, stats.all_years_interests_count
    assert stats.multiple_registers?
  end

  test "homepage leaves out MPs who are only in an older register" do
    stats = HomepageStats.send(:new)

    assert_equal 1, stats.mps_count
    assert_equal 2, stats.councillors_count
  end

  test "an MP with nothing to declare still counts" do
    PoliticalEntityJurisdiction.create!(political_entity: PoliticalEntity.create!(name: "New Member"), jurisdiction: jurisdictions(:nz_parliament), role: "member")

    assert_equal 2, HomepageStats.send(:new).mps_count
  end

  test "comparison uses the latest registers and keeps totals for all years" do
    stats = ComparisonStats.new
    labour = stats.party_stats.find { |party| party[:name] == "Labour" }
    john = stats.individual_stats.find { |person| person[:name] == "John Smith" }

    assert_equal [ 3, 6, 3, 1.0 ], stats.overview_stats.values_at(:total_interests, :all_years_interests, :total_entities, :average_interests_per_entity)
    assert_equal [ 1, 1, 4 ], labour.values_at(:entity_count, :interest_count, :all_years_count)
    assert_equal [ 1, 3 ], john.values_at(:interest_count, :all_years_count)
    assert_equal 1, stats.overview_stats[:max_interests]
    assert_in_delta 100, stats.category_stats.sum { |category| category[:percentage] }, 0.2
  end

  test "with one register there is no separate total" do
    @register.interests.destroy_all

    assert_not ComparisonStats.new.multiple_registers?
    assert_not HomepageStats.send(:new).multiple_registers?
  end

  private

  def declare(description)
    Interest.create!(description: description, source: @register, political_entity_jurisdiction: political_entity_jurisdictions(:john_smith_parliament), interest_category: interest_categories(:company_directorships_and_controlling_interests))
  end
end
