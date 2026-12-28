module RegisterImport
  # A Plan as Markdown, for a person to read before they approve the import.
  class Report
    def initialize(plan)
      @plan = plan
    end

    def to_markdown
      [
        "# #{plan.source_name} (#{plan.jurisdiction.name}, #{plan.source_year})",
        plan.ready? ? "Ready to import." : "**Blocked: fix the problems below first.**",
        list("Summary", plan.summary.map { |label, count| "#{label.to_s.humanize}: #{count}" }),
        list("Problems", plan.problems),
        list("New people", plan.entries.select(&:new_person?).map { |entry| "#{entry.record.name} (#{entry.to_create.size} interests)" }),
        list("Changed details", plan.entries.flat_map { |entry| detail_lines(entry) }),
        list("In the previous register but not this one", plan.missing.map(&:name)),
        list("No interests found (check these against the source)", plan.entries.select { |entry| entry.record.declarations.empty? }.map { |entry| entry.record.name }),
        interest_changes
      ].compact.join("\n\n") + "\n"
    end

    private

    attr_reader :plan

    def list(heading, lines)
      "## #{heading}\n\n#{lines.map { |line| "- #{line}" }.join("\n")}" if lines.any?
    end

    def detail_lines(entry)
      entry.detail_changes.map { |attribute, (from, to)| "#{entry.record.name}: #{attribute} #{from.presence || "blank"} → #{to}" }
    end

    def interest_changes
      changed = plan.entries.select { |entry| entry.compared_with && (entry.added.any? || entry.gone.any?) }
      return if changed.empty?

      people = changed.map do |entry|
        lines = entry.added.map { |declaration| "- Added, #{declaration.category.label}: #{declaration.description}" }
        lines += entry.gone.map { |interest| "- Gone, #{interest.interest_category.label}: #{interest.description}" }
        "### #{entry.record.name} (compared with #{entry.compared_with})\n\n#{lines.join("\n")}"
      end
      "## Interest changes\n\nA reworded interest shows as one gone and one added.\n\n#{people.join("\n\n")}"
    end
  end
end
