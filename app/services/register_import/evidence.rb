module RegisterImport
  # Checks that every interest in a draft names a file and page, and that its
  # wording is really there.
  class Evidence
    Finding = Struct.new(:person, :category, :description, :file, :part, :pages, :result, keyword_init: true)

    def initialize(draft)
      @documents = draft.documents.index_by(&:label)
      @records = draft.records
    end

    # Nothing can be published while there are any of these.
    def problems
      @problems ||= @records.flat_map { |record| record_problems(record) }
    end

    def findings
      @findings ||= @records.flat_map do |record|
        document = @documents[record.source_file]
        record.declarations.map do |declaration|
          result = document ? document.text.find(declaration.description, declaration.pages) : :unreadable
          Finding.new(person: record.name, category: declaration.category.label, description: declaration.description, file: record.source_file, part: document&.part_name, pages: declaration.pages, result: result)
        end
      end
    end

    def counts = findings.map(&:result).tally

    def needs_a_look = findings.reject { |finding| finding.result == :exact }

    private

    def record_problems(record)
      return [ "#{record.name}: no source file" ] unless record.source_file

      document = @documents[record.source_file]
      return [ "#{record.name}: there is no document called \"#{record.source_file}\"" ] unless document

      pages = record.declarations.empty? ? [ record.source_page_numbers ] : record.declarations.map(&:pages)
      return [ "#{record.name}: every interest needs a #{document.part_name || "page"} number" ] if pages.any?(&:empty?)

      wrong = pages.flatten.uniq.reject { |page| page.is_a?(Integer) && page.between?(1, document.text.part_count) }
      wrong.any? ? [ "#{record.name}: \"#{record.source_file}\" has no #{document.part_name || "page"} #{wrong.to_sentence}" ] : []
    end
  end
end
