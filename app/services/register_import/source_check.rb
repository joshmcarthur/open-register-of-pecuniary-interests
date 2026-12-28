module RegisterImport
  # Checks extracted entries against the text of the document they came from.
  # Catches wording the model made up or tidied, and people it skipped.
  class SourceCheck
    # "Miles Anderson (National, Waitaki)", as printed in Parliament's register.
    HEADING = /^\s*(\p{Lu}[^()\n]{2,60}?)\s+\(([^(),\n]+),\s*([^()\n]+)\)\s*$/

    def initialize(text:, records:)
      @text = text
      @haystack = " #{Record.text_key(text)} "
      @records = records
    end

    def unsupported
      @records.flat_map do |record|
        record.declarations
          .reject { |declaration| @haystack.include?(" #{Record.text_key(declaration.description)} ") }
          .map { |declaration| [ record.name, declaration.description ] }
      end
    end

    def names_not_in_source
      @records.filter_map(&:name).reject { |name| @haystack.include?(" #{Record.text_key(name)} ") }
    end

    # Only meaningful for documents that use Parliament's heading style.
    def headings_without_entry
      extracted = @records.filter_map(&:name).to_set { |name| NameKey.for(name) }
      headings.reject { |name| extracted.include?(NameKey.for(name)) }
    end

    def headings
      @text.scan(HEADING).map { |name, _party, _electorate| name.squish }.uniq
    end
  end
end
