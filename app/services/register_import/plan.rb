module RegisterImport
  # Compares a JSONL file with the database, without changing anything, then
  # applies it in one transaction. Nothing is applied while a problem remains.
  class Plan
    class Blocked < StandardError; end

    Entry = Struct.new(:record, :entity, :membership, :detail_changes, :added, :unchanged, :gone,
      :to_create, :to_keep, :to_remove, :compared_with, keyword_init: true) do
      def new_person? = entity.nil?
      def new_membership? = membership.nil?
    end

    attr_reader :entries, :problems, :undecided, :missing, :source_name, :source_year, :jurisdiction

    # decisions: how to treat a name that is already used by someone in another
    # jurisdiction, or by several people. { "Jane Smith" => 12 } links to that
    # PoliticalEntity id. { "Jane Smith" => "new" } creates a separate person.
    #
    # records: used instead of lines when the entries are already parsed.
    #
    # documents: { label => { file: attachable, url: address, kind: DocumentReader kind } }. When given, this is a draft with
    # known source files, and a register for the same year is treated as a newer
    # version: each person in it has that year's interests replaced.
    def initialize(jurisdiction:, source_name:, source_year:, role:, lines: [], records: nil, source_url: nil, as_at: nil,
      decisions: {}, files_roots: [], documents: nil)
      @jurisdiction = jurisdiction
      @source_name = source_name
      @source_year = Integer(source_year)
      @role = role
      @source_url = source_url
      @decisions = decisions.transform_keys { |name| NameKey.for(name) }
      @files_roots = files_roots
      @documents = documents
      @as_at = as_at
      @problems = []
      @undecided = []
      @people = PoliticalEntity.includes(:political_entity_jurisdictions).group_by { |person| NameKey.for(person.name) }

      check_source_year
      records = check(records || parse(lines))
      @entries = records.filter_map { |record| build_entry(record) }
      check_shared_people
      @missing = find_missing
    end

    def ready? = problems.empty? && entries.any?

    def summary
      {
        people: entries.size,
        new_people: entries.count(&:new_person?),
        detail_changes: entries.count { |entry| entry.detail_changes.any? },
        interests_to_create: entries.sum { |entry| entry.to_create.size },
        added: entries.sum { |entry| entry.added.size },
        unchanged: entries.sum { |entry| entry.unchanged.size },
        gone: entries.sum { |entry| entry.gone.size },
        missing_people: missing.size,
        problems: problems.size
      }
    end

    def apply!
      raise Blocked, problems.any? ? problems.join("\n") : "The file has no entries" unless ready?

      ActiveRecord::Base.transaction { entries.each { |entry| apply_entry(entry) } }
      summary
    end

    private

    def parse(lines)
      resolver = CategoryResolver.new
      lines.each_with_index.filter_map do |line, index|
        next if line.blank?

        data = JSON.parse(line)
        unless data.is_a?(Hash)
          problems << "line #{index + 1}: expected an object"
          next
        end
        Record.new(data, resolver: resolver)
      rescue JSON::ParserError
        problems << "line #{index + 1}: not valid JSON"
        nil
      end
    end

    def check(records)
      records.each { |record| problems.concat(record.problems) }
      records = records.select(&:name)
      records.group_by { |record| NameKey.for(record.name) }.each_value do |group|
        problems << "#{group.first.name}: appears #{group.size} times in the file" if group.many?
      end
      problems << "the file has no entries" if records.empty?
      records
    end

    def check_source_year
      existing = Source.find_by(name: source_name)
      return if existing.nil? || existing.year == source_year

      problems << "source \"#{source_name}\" already exists for #{existing.year}: use a name that includes the year"
    end

    def build_entry(record)
      entity = find_person(record)
      return if entity == :undecided

      membership = entity && membership_for(entity)
      existing = membership ? membership.interests.includes(:interest_category, :source).to_a : []
      this_year = @documents ? existing.select { |interest| interest.source.year == source_year } : []
      previous_year = this_year.any? ? source_year : existing.map { |interest| interest.source.year }.select { |year| year < source_year }.max
      previous = existing.select { |interest| interest.source.year == previous_year }
      own_sources = source_names_for(record)
      already_imported = existing.select { |interest| own_sources.include?(interest.source.name) }.to_set { |interest| key_for(interest) }
      previous_keys = previous.to_set { |interest| key_for(interest) }
      current_keys = record.declarations.to_set(&:comparison_key)
      to_keep = this_year.group_by { |interest| key_for(interest) }.slice(*current_keys).transform_values(&:first)

      Entry.new(
        record: record,
        entity: entity,
        membership: membership,
        detail_changes: detail_changes(record, membership, existing),
        added: record.declarations.reject { |declaration| previous_keys.include?(declaration.comparison_key) },
        unchanged: record.declarations.select { |declaration| previous_keys.include?(declaration.comparison_key) },
        gone: previous.reject { |interest| current_keys.include?(key_for(interest)) },
        to_create: record.declarations.reject { |declaration| to_keep.key?(declaration.comparison_key) || already_imported.include?(declaration.comparison_key) },
        to_keep: to_keep,
        to_remove: this_year - to_keep.values,
        compared_with: previous_year
      )
    end

    # Someone already in this jurisdiction is a match. The same name anywhere
    # else might be the same person or might not, so that needs a decision.
    def find_person(record)
      name_key = NameKey.for(record.name)
      return decided_person(record, @decisions[name_key]) if @decisions.key?(name_key)

      candidates = @people.fetch(name_key, [])
      return nil if candidates.empty?

      local = candidates.select { |person| membership_for(person) }
      return local.first if local.one?

      options = candidates.map { |person| "##{person.id} #{person.name} (#{places(person)})" }.join(", ")
      problems << "#{record.name}: could be #{options}. Decide with an id or \"new\""
      undecided << { name: record.name, problem: problems.last, candidates: candidates.map { |person| { id: person.id, name: person.name, places: places(person) } } }
      :undecided
    end

    def decided_person(record, decision)
      return nil if decision == "new"

      person = PoliticalEntity.find_by(id: decision)
      return person if person

      problems << "#{record.name}: decision points to person #{decision.inspect}, who does not exist"
      :undecided
    end

    def check_shared_people
      entries.select(&:entity).group_by(&:entity).each do |person, group|
        next unless group.many?

        problems << "#{group.map { |entry| entry.record.name }.join(" and ")}: both match ##{person.id} #{person.name}"
      end
    end

    def membership_for(person)
      person.political_entity_jurisdictions.find { |membership| membership.jurisdiction_id == jurisdiction.id }
    end

    def places(person)
      person.political_entity_jurisdictions.map { |membership| membership.jurisdiction.name }.join(", ").presence || "no jurisdiction"
    end

    # A blank in the file never wipes a stored value, and backfilling an older
    # register never overwrites details from a newer one.
    def detail_changes(record, membership, existing)
      return {} if membership.nil? || existing.any? { |interest| interest.source.year > source_year }

      { "role" => record.role, "electorate" => record.electorate, "affiliation" => record.party }
        .compact
        .reject { |attribute, value| membership[attribute] == value }
        .to_h { |attribute, value| [ attribute, [ membership[attribute], value ] ] }
    end

    def find_missing
      earlier = Interest.joins(:source, :political_entity_jurisdiction)
        .where(political_entity_jurisdictions: { jurisdiction_id: jurisdiction.id })
        .where("sources.year < ?", source_year)
      year = earlier.maximum("sources.year")
      return [] unless year

      ids = earlier.where(sources: { year: year }).distinct.pluck("political_entity_jurisdictions.political_entity_id")
      PoliticalEntity.where(id: ids - entries.filter_map { |entry| entry.entity&.id }).order(:name).to_a
    end

    def key_for(interest)
      Record::Declaration.new(interest.interest_category, interest.description).comparison_key
    end

    def apply_entry(entry)
      record = entry.record
      wording = record.declarations.index_by(&:comparison_key)
      entity = entry.entity || PoliticalEntity.create!(name: record.name)
      membership = entry.membership || PoliticalEntityJurisdiction.create!(
        political_entity: entity,
        jurisdiction: jurisdiction,
        role: record.role || @role,
        electorate: record.electorate,
        affiliation: record.party
      )
      membership.update!(entry.detail_changes.transform_values(&:last)) if entry.detail_changes.any?

      source = @documents ? document_source(record) : find_or_create_source(record)
      entry.to_remove.each(&:destroy!)
      entry.to_keep.each { |key, interest| interest.update!(source: source, source_page_numbers: wording[key].pages) }
      entry.to_create.each do |declaration|
        Interest.create!(
          description: declaration.description,
          interest_category: declaration.category,
          political_entity_jurisdiction: membership,
          source: source,
          source_page_numbers: declaration.pages
        )
      end
    end

    # One source per document, always with its file attached.
    def document_source(record)
      name = @documents.one? ? source_name : "#{source_name} - #{record.source_file}"
      Source.find_or_create_by!(name: name, year: source_year) do |source|
        source.as_at = @as_at
        document = @documents.fetch(record.source_file)
        source.metadata = { "url" => document[:url], "page_url" => @source_url, "kind" => document[:kind] }.compact
        source.file.attach(document[:file]) if document[:file]
      end
    end

    # Councils often publish one PDF per person, stored as "Register - Name".
    def personal_source_name(record) = "#{source_name} - #{record.name}"
    def source_names_for(record) = [ source_name, personal_source_name(record) ]

    def find_or_create_source(record)
      existing = Source.find_by(name: personal_source_name(record), year: source_year)
      return existing if existing

      file = record.source_file && @files_roots.map { |root| File.join(root, record.source_file) }.find { |path| File.file?(path) }
      personal = file && entries.count { |entry| entry.record.source_file == record.source_file } == 1 && entries.many?

      source = Source.find_or_create_by!(name: personal ? personal_source_name(record) : source_name, year: source_year) do |new_source|
        new_source.metadata = { "url" => @source_url } if @source_url.present?
      end
      attach(source, file) if file && !source.file.attached?
      source
    end

    def attach(source, file)
      source.file.attach(io: File.open(file), filename: File.basename(file), content_type: "application/pdf")
    end
  end
end
