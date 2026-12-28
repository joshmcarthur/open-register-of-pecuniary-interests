module RegisterImport
  # Works out which InterestCategory a section belongs to, from its key or label.
  #
  # Numbers are deliberately never used. The numbers printed in the register do
  # not line up with InterestCategory ids, because the seeds contain two trusts
  # categories: "6 Real property" would land in the wrong place.
  class CategoryResolver
    # Two seeded categories share the trusts label. New rows go to this one.
    PREFERRED_KEYS = %w[trusts].freeze

    # Headings that registers print differently from our labels.
    LABEL_ALIASES = {
      "overseas travel costs" => "overseas_travel",
      "payment for activities" => "payments_for_activities"
    }.freeze

    def self.label_key(label)
      label.to_s.downcase.gsub(/[^a-z0-9]+/, " ").strip.sub(/\A\d+ /, "")
    end

    def initialize(categories = InterestCategory.all)
      @categories = categories.to_a
      @by_key = @categories.index_by(&:key)
      @by_label = @categories
        .sort_by { |category| PREFERRED_KEYS.include?(category.key) ? 0 : 1 }
        .each_with_object({}) { |category, index| index[self.class.label_key(category.label)] ||= category }
    end

    # One category per label, for prompts and schemas.
    def canonical
      @categories.select { |category| @by_label[self.class.label_key(category.label)] == category }
    end

    def resolve(key: nil, label: nil)
      category = @by_key[key.to_s] || by_label(label) || by_label(key)
      category && @by_label[self.class.label_key(category.label)]
    end

    private

    def by_label(label)
      label_key = self.class.label_key(label)
      @by_label[label_key] || @by_key[LABEL_ALIASES[label_key]]
    end
  end
end
