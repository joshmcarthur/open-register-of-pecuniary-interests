# A register that has been read but not published. Nothing in a draft appears on
# the public site until someone publishes it from the review page.
class RegisterDraft < ApplicationRecord
  STATUSES = %w[draft publishing published discarded].freeze

  belongs_to :jurisdiction
  has_many :documents, class_name: "RegisterDraftDocument", dependent: :destroy

  attribute :entries, :json, default: -> { [] }
  attribute :decisions, :json, default: -> { {} }

  validates :name, :as_at, :role, presence: true
  validates :status, inclusion: { in: STATUSES }

  def draft? = status == "draft"

  def source_name = "#{name} (as at #{as_at.strftime("%-d %B %Y")})"

  # Adds people, or replaces them if they are already in the draft.
  def save_entries(people)
    keyed = entries.index_by { |entry| RegisterImport::NameKey.for(entry["name"]) }
    people.each { |person| keyed[RegisterImport::NameKey.for(person["name"])] = person }
    update!(entries: keyed.values)
  end

  def remove_entry(person_name)
    key = RegisterImport::NameKey.for(person_name)
    update!(entries: entries.reject { |entry| RegisterImport::NameKey.for(entry["name"]) == key })
  end

  def records
    resolver = RegisterImport::CategoryResolver.new
    undivided = documents.reject(&:part_name).map(&:label)
    entries.map do |entry|
      # There is only one place to point to in a web page
      entry = entry.merge("pages" => [ 1 ]) if undivided.include?(entry["file"]) && entry["pages"].blank?
      RegisterImport::Record.new(entry, resolver: resolver)
    end
  end

  def plan
    RegisterImport::Plan.new(
      records: records, jurisdiction: jurisdiction, source_name: source_name, source_year: as_at.year,
      as_at: as_at, source_url: page_url, role: role, decisions: decisions,
      documents: documents.to_h { |document| [ document.label, { file: document.file.blob, url: document.url, kind: document.kind } ] }
    )
  end

  def evidence = RegisterImport::Evidence.new(self)

  # Changes when anything a reviewer looked at changes.
  def digest
    Digest::SHA256.hexdigest([ name, as_at, page_url, role, entries, decisions, documents.order(:label).pluck(:label, :checksum) ].to_json)
  end
end
