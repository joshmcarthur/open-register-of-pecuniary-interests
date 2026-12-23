module RegisterImport
  # One person's entry from a JSONL file, with its sections resolved to
  # categories. Accepts both shapes that have been produced so far:
  #
  #   "sections": [ { "key": "gifts", "items": [ "..." ] } ]
  #   "sections": { "gifts": { "items": [ "..." ] } }
  class Record
    attr_reader :data, :declarations, :problems

    Declaration = Struct.new(:category, :description) do
      # Compared by label, as two categories share the trusts label.
      def comparison_key
        [ CategoryResolver.label_key(category.label), Record.text_key(description) ]
      end
    end

    def self.text_key(text)
      text.to_s.unicode_normalize(:nfkc).downcase.gsub(/[^[:alnum:]]+/, " ").strip
    end

    def initialize(data, resolver:)
      @data = data
      @problems = []
      @declarations = build_declarations(resolver)
      @problems << "entry has no name" if name.blank?
    end

    def name = data["name"].to_s.squish.presence
    def party = data["party"].to_s.squish.presence
    def electorate = data["electorate"].to_s.squish.presence
    def role = data["role"].to_s.squish.presence
    def source_file = data["source_file"].presence
    def source_page_numbers = Array(data["source_page_numbers"])

    private

    def build_declarations(resolver)
      sections.flat_map do |section|
        items = Array(section["items"]).map { |item| item.to_s.squish }.reject(&:blank?)
        next [] if items.empty?

        category = resolver.resolve(key: section["key"], label: section["label"])
        unless category
          heading = section["label"] || section["key"] || section["id"] || "blank"
          problems << "#{name}: unknown category \"#{heading}\" (#{items.size} items)"
          next []
        end

        items.map { |item| Declaration.new(category, item) }
      end.uniq(&:comparison_key)
    end

    def sections
      raw = data["sections"]
      list = raw.is_a?(Hash) ? raw.map { |key, value| section_from_pair(key, value) } : Array(raw)
      valid, invalid = list.partition { |section| section.is_a?(Hash) }
      problems << "#{name}: #{invalid.size} unreadable sections" if invalid.any?
      valid
    end

    def section_from_pair(key, value)
      value.is_a?(Hash) ? { "key" => key }.merge(value) : { "key" => key, "items" => value }
    end
  end
end
