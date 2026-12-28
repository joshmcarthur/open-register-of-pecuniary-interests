class Interest < ApplicationRecord
  belongs_to :political_entity_jurisdiction
  has_one :political_entity, through: :political_entity_jurisdiction
  has_one :jurisdiction, through: :political_entity_jurisdiction
  has_neighbors :embedding

  belongs_to :source
  belongs_to :interest_category
  serialize :source_page_numbers, coder: JSON

  validates :description, presence: true
  after_create_commit :create_in_search_index
  after_update_commit :update_in_search_index
  after_destroy_commit :remove_from_search_index

  # Interests in the newest register for their own jurisdiction. Registers come
  # out at different times, so Parliament can be a year ahead of a council.
  scope :latest_register, -> do
    newest = unscoped.joins(:source, :political_entity_jurisdiction)
      .group("political_entity_jurisdictions.jurisdiction_id")
      .select("political_entity_jurisdictions.jurisdiction_id, MAX(sources.year)")

    joins(:source, :political_entity_jurisdiction)
      .where("(political_entity_jurisdictions.jurisdiction_id, sources.year) IN (#{newest.to_sql})")
  end

  scope :search, ->(query) do
    # Escape double quotes by doubling them, then wrap in double quotes
    # This treats the entire string as a literal phrase
    escaped_query = query.blank? ? "" : "\"#{query.to_s.gsub('"', '""')}\""
    joins("join interests_search_index idx on interests.id = idx.interest_id")
    .select("interests.*, idx.rank")
    .where("interests_search_index match ?", escaped_query)
  end

  def self.rebuild_search_index
    connection.execute "INSERT INTO interests_search_index(interests_search_index) VALUES('rebuild')"
  end

  private


  def create_in_search_index
    generate_embedding
    execute_sql_with_binds "
      insert into interests_search_index (interest_id, description, political_entity_name, jurisdiction_name, interest_category_label) values (?, ?, ?, ?, ?)
    ", id, description, political_entity.name, jurisdiction.name, interest_category.label
  end

  def update_in_search_index
    return unless saved_change_to_description?

    generate_embedding

    transaction do
      remove_from_search_index
      create_in_search_index
    end
  end

  def remove_from_search_index
    execute_sql_with_binds "
      delete from interests_search_index where interest_id = ?
    ", id
  end

  def generate_embedding
    embedding = EmbeddingService.generate_embedding([
      description,
      political_entity.name,
      jurisdiction.name,
      interest_category.label
    ].join("\n\n"))

    update_column(:embedding, embedding)
  end

  def execute_sql_with_binds(*statement)
    self.class.connection.execute self.class.sanitize_sql(statement)
  end
end
