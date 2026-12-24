module RegisterImport
  # One person's entry from a JSONL file, with its sections resolved to
  # categories. Accepts both shapes that have been produced so far:
  #
  #   "sections": [ { "key": "gifts", "items": [ "..." ] } ]
  #   "sections": { "gifts": { "items": [ "..." ] } }
  class Record
    attr_reader :data, :declarations, :problems

    # How registers say "nothing to declare". Never an interest.
    NOTHING = /\A(?:n\/?a|nil|none|not applicable|nothing to declare|no interests?|[-–—])[.\s]*\z/i

    Declaration = Struct.new(:category, :description, :pages) do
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
    def source_file = (data["source_file"] || data["file"]).presence
    def source_page_numbers = Array(data["source_page_numbers"] || data["pages"])

    private

    def build_declarations(resolver)
      sections.flat_map do |section|
        items = Array(section["items"]).map { |item| item_and_pages(item) }.reject { |text, _pages| text.blank? || text.match?(NOTHING) }
        next [] if items.empty?

        category = resolver.resolve(key: section["key"], label: section["label"])
        unless category
          heading = section["label"] || section["key"] || section["id"] || "blank"
          problems << "#{name}: unknown category \"#{heading}\" (#{items.size} items)"
          next []
        end

        items.map { |text, pages| Declaration.new(category, text, pages) }
      end.uniq(&:comparison_key)
    end

    # An item is its wording, or { "text": "...", "pages": [ 4 ] } when one
    # person's entry covers several pages.
    def item_and_pages(item)
      return [ item.to_s.squish, source_page_numbers ] unless item.is_a?(Hash)

      [ item["text"].to_s.squish, item["pages"].present? ? Array(item["pages"]) : source_page_numbers ]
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
