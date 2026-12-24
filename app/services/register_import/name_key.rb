module RegisterImport
  # Reduces a name to a comparison key, so that "Hon Dr Jane Smith" in one
  # register matches "Jane Smith" in another. Only used for matching: the
  # stored name is never rewritten.
  module NameKey
    TITLES = /\A(?:(?:the|rt|right|hon|honourable|dr|prof|professor|sir|dame|rev|cr|councillor|mayor|deputy|chair|mr|mrs|ms|miss)\s+)+/

    # "Mayor Example, Pat", but not "Pat Example, JP"
    REVERSED = /\A([^,]+),\s*([^,]*[[:lower:]][^,]*)\z/

    def self.for(name)
      key(name.to_s.sub(REVERSED) { "#{Regexp.last_match(2)} #{key(Regexp.last_match(1))}" })
    end

    def self.key(name)
      ActiveSupport::Inflector.transliterate(name.to_s.unicode_normalize(:nfc).gsub(/['’‘`]/, ""))
        .downcase
        .gsub(/[^a-z0-9]+/, " ")
        .strip
        .sub(TITLES, "")
    end
  end
end
