require "open3"

namespace :import do
  arguments = [ :file, :source_name, :source_year, :jurisdiction, :role ]

  build_register_plan = lambda do |args|
    setting = lambda do |name, env|
      args[name].presence || ENV[env].presence || abort("#{env} is required")
    end

    file = Rails.root.join(setting.call(:file, "JSONL_FILE"))
    abort("File not found: #{file}") unless file.exist?

    jurisdiction = setting.call(:jurisdiction, "JURISDICTION")
    decisions = ENV["DECISIONS"].present? ? JSON.parse(Rails.root.join(ENV["DECISIONS"]).read) : {}

    RegisterImport::Plan.new(
      lines: file.readlines,
      jurisdiction: Jurisdiction.find_by(slug: jurisdiction) || Jurisdiction.find(jurisdiction),
      source_name: setting.call(:source_name, "SOURCE_NAME"),
      source_year: setting.call(:source_year, "SOURCE_YEAR"),
      source_url: ENV["SOURCE_URL"],
      role: setting.call(:role, "ROLE"),
      decisions: decisions,
      files_roots: [ Rails.root.join("tmp"), Rails.root ]
    )
  end

  desc "Show what importing a JSONL file would change, without changing anything. Set REPORT to also save it"
  task :plan, arguments => :environment do |_task, args|
    plan = build_register_plan.call(args)
    markdown = RegisterImport::Report.new(plan).to_markdown
    puts markdown
    Rails.root.join(ENV["REPORT"]).write(markdown) if ENV["REPORT"].present?
    exit 1 unless plan.ready?
  end

  desc "Import people and interests from a JSONL file. Changes nothing if there is any problem"
  task :json, arguments => :environment do |_task, args|
    plan = build_register_plan.call(args)
    abort(RegisterImport::Report.new(plan).to_markdown) unless plan.ready?

    plan.apply!.each { |label, count| puts "#{label.to_s.humanize}: #{count}" }
  end

  desc "Check a JSONL file against the text of its source PDF (needs pdftotext)"
  task :check, [ :file, :pdf_file ] => :environment do |_task, args|
    abort("Usage: rake import:check[file.jsonl,source.pdf]") unless args[:file] && args[:pdf_file]

    text, status = Open3.capture2("pdftotext", "-layout", args[:pdf_file], "-")
    abort("pdftotext could not read #{args[:pdf_file]}") unless status.success?
    abort("The PDF has no text layer, so it can't be checked this way") if text.strip.empty?

    resolver = RegisterImport::CategoryResolver.new
    records = File.readlines(args[:file]).reject(&:blank?).map { |line| RegisterImport::Record.new(JSON.parse(line), resolver: resolver) }
    check = RegisterImport::SourceCheck.new(text: text, records: records)

    puts "#{records.size} entries, #{check.headings.size} Parliament-style headings in the PDF"
    findings = {
      "Headings with no entry" => check.headings_without_entry,
      "Names not found in the PDF" => check.names_not_in_source,
      "Wording not found in the PDF" => check.unsupported.map { |name, item| "#{name}: #{item}" },
      "Other problems" => records.flat_map(&:problems)
    }
    findings.each { |heading, lines| puts "\n#{heading}:", lines.map { |line| "  - #{line}" } if lines.any? }
    exit 1 if findings.values.any?(&:any?)
  end
end
