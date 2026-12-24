class HomepageStats
  attr_reader :mps_count, :councillors_count, :declared_interests_count, :all_years_interests_count, :latest_data_year

  def initialize
    @mps_count = calculate_mps_count
    @councillors_count = calculate_councillors_count
    @declared_interests_count = calculate_declared_interests_count
    @all_years_interests_count = Interest.count
    @latest_data_year = calculate_latest_data_year
  end

  # Worked out again whenever a register has been imported or published
  def self.instance
    version = [ Source.count, Source.maximum(:updated_at) ]
    return @instance if @instance && @version == version

    @version = version
    @instance = new
  end

  def multiple_registers?
    all_years_interests_count > declared_interests_count
  end

  private

  def calculate_mps_count
    # Count political entities who have at least one parliamentary jurisdiction
    current_memberships.where(jurisdictions: { jurisdiction_type: "parliament" })
                       .distinct
                       .count(:political_entity_id)
  end

  def calculate_councillors_count
    # Count political entities who have at least one non-parliamentary jurisdiction
    current_memberships.where.not(jurisdictions: { jurisdiction_type: "parliament" })
                       .distinct
                       .count(:political_entity_id)
  end

  def current_memberships
    PoliticalEntityJurisdiction.in_latest_register.joins(:jurisdiction)
  end

  def calculate_declared_interests_count
    Interest.latest_register.count
  end

  def calculate_latest_data_year
    # Get the latest year from sources
    Source.maximum(:year) || Date.current.year
  end
end
