class PoliticalEntityJurisdiction < ApplicationRecord
  belongs_to :political_entity
  belongs_to :jurisdiction
  has_many :interests

  validates :role, presence: true

  # Leaves out people who only appear in older registers. Someone with no
  # interests at all still counts, as they may simply have had none to declare.
  scope :in_latest_register, -> do
    in_latest = Interest.latest_register.select(:political_entity_jurisdiction_id)
    in_any = Interest.select(:political_entity_jurisdiction_id)
    where(id: in_latest).or(where.not(id: in_any))
  end
end
