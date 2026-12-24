module RegisterImport
  # The text of a source document, in numbered parts: the pages of a PDF or the
  # sheets of a spreadsheet. A web page or Word document is a single part.
  #
  # There can be several readings of the same parts, as the text of a table only
  # comes out in the right order in some of them.
  class DocumentText
    class Unreadable < StandardError; end

    attr_reader :readings

    def initialize(readings)
      @readings = readings
    end

    def part_count = @readings.map(&:size).max || 0

    # The last reading is the one that is laid out for people
    def part(number) = number.positive? ? @readings.last[number - 1] : nil

    # Scanned pages have no text, so nothing on them can be checked
    def blank?(number) = Record.text_key(part(number)).length < 20

    # :exact      the wording is in that part
    # :scattered  every word is there, but not together, as in a table row
    # :missing    at least one word is not there
    # :unreadable the part is scanned or does not exist
    def find(wording, numbers)
      numbers = numbers.select { |number| number.is_a?(Integer) && number.between?(1, part_count) }
      return :unreadable if numbers.empty? || numbers.all? { |number| blank?(number) }

      key = Record.text_key(wording)
      return :exact if keys(numbers).any? { |text| text.include?(" #{key} ") }

      (key.split - keys(numbers).first.split).empty? ? :scattered : :missing
    end

    private

    # Parts are joined, so that an entry running over a page break still matches
    def keys(numbers)
      @keys ||= {}
      @keys[numbers] ||= @readings.map { |reading| " #{Record.text_key(numbers.filter_map { |number| reading[number - 1] }.join(" "))} " }
    end
  end
end
