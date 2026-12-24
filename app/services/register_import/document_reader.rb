require "csv"
require "open3"

module RegisterImport
  # Works out what kind of file a register is, and gets its text. The kind comes
  # from the contents, as websites often mislabel their files.
  class DocumentReader
    KINDS = {
      "pdf" => { extension: "pdf", content_type: "application/pdf", part: "page" },
      "spreadsheet" => { extension: "xlsx", content_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", part: "sheet" },
      "csv" => { extension: "csv", content_type: "text/csv", part: nil },
      "word" => { extension: "docx", content_type: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", part: nil },
      "web_page" => { extension: "html", content_type: "text/html", part: nil }
    }.freeze

    PDF_READINGS = [ [], [ "-raw" ], [ "-layout" ] ].freeze
    MAX_UNZIPPED = 50.megabytes
    NOT_CONTENT = "script, style, noscript, template, svg, nav, footer, iframe".freeze
    BLOCKS = %w[address article aside blockquote br caption dd details div dl dt figure h1 h2 h3 h4 h5 h6 hr li main ol p section summary table tr ul].freeze

    attr_reader :kind

    def initialize(path, content_type: nil, charset: nil)
      @path = path.to_s
      @content_type = content_type.to_s
      @charset = charset
      @kind = detect
    end

    def text = DocumentText.new(send("read_#{kind}"))

    private

    def detect
      start = File.binread(@path, 1024).to_s
      return "pdf" if start.include?("%PDF-")
      return detect_office if start.start_with?("PK")
      raise DocumentText::Unreadable, "This is an old Excel or Word file. Save it as .xlsx, .docx or PDF and upload that" if start.start_with?("\xD0\xCF\x11\xE0".b)
      return "web_page" if start.match?(/<(?:!doctype html|html|head|body|div|table)\b/in) || @content_type.include?("html")
      return "csv" if @content_type.include?("csv") || File.extname(@path).casecmp?(".csv")

      raise DocumentText::Unreadable, "This kind of file isn't supported. It can be a PDF, web page, .xlsx, .csv or .docx"
    end

    def detect_office
      names = run("unzip", "-Z1", @path).split("\n")
      return "spreadsheet" if names.include?("xl/workbook.xml")
      return "word" if names.include?("word/document.xml")

      raise DocumentText::Unreadable, "This zip file is not a spreadsheet or Word document"
    end

    def read_pdf
      PDF_READINGS.map do |options|
        # Blank pages are kept, so that page numbers stay right
        utf8(run("pdftotext", "-enc", "UTF-8", *options, @path, "-")).split("\f", -1)[0...-1]
      end
    end

    def read_csv
      rows = CSV.parse(utf8(File.binread(@path)).delete_prefix("\uFEFF"))
      [ [ rows.map { |row| cells(row) }.join("\n") ] ]
    rescue CSV::MalformedCSVError
      raise DocumentText::Unreadable, "The CSV file could not be read"
    end

    def read_spreadsheet
      strings = run("unzip", "-Z1", @path).include?("xl/sharedStrings.xml") ? xml("xl/sharedStrings.xml").css("si").map { |string| run_text(string) } : []
      targets = xml("xl/_rels/workbook.xml.rels").css("Relationship").to_h { |relation| [ relation["Id"], relation["Target"] ] }

      sheets = xml("xl/workbook.xml").css("sheets sheet").map do |sheet|
        target = targets[sheet["id"]].to_s
        rows = xml(target.start_with?("/") ? target.delete_prefix("/") : "xl/#{target}").css("sheetData row").map do |row|
          cells(by_column(row).map { |cell| cell && cell_text(cell, strings) })
        end
        [ "Sheet: #{sheet["name"]}#{" (hidden)" if sheet["state"].to_s.match?(/hidden/i)}", *rows.reject(&:empty?) ].join("\n")
      end
      [ sheets ]
    end

    # Empty cells are left out of the file. Without them, everything after one
    # would look as if it were under the wrong heading.
    def by_column(row)
      row.css("c").each_with_index.with_object([]) do |(cell, index), columns|
        letters = cell["r"].to_s[/\A[A-Z]{1,3}/]
        columns[letters ? letters.each_char.reduce(0) { |total, letter| total * 26 + letter.ord - 64 } - 1 : index] = cell
      end
    end

    def cell_text(cell, strings)
      return run_text(cell) if cell["t"] == "inlineStr"

      value = cell.at_css("v")&.text.to_s
      cell["t"] == "s" ? strings[value.to_i] : value
    end

    # Leaves out phonetic guides, which repeat the text
    def run_text(node) = node.css("t").reject { |text| text.parent.name == "rPh" }.map(&:text).join

    def read_word
      body = xml("word/document.xml").at_css("body")
      lines = body.element_children.flat_map do |node|
        node.name == "tbl" ? node.css("> tr").map { |row| cells(row.css("> tc").map { |cell| paragraphs(cell) }) } : paragraphs(node)
      end
      [ [ lines.reject(&:blank?).join("\n") ] ]
    end

    def paragraphs(node)
      (node.name == "p" ? [ node ] : node.css("p")).map { |paragraph| paragraph.css("t, tab, br").map { |piece| piece.name == "t" ? piece.text : " " }.join }.join(" ")
    end

    def read_web_page
      page = Nokogiri::HTML(File.binread(@path), nil, @charset || (declares_charset? ? nil : "UTF-8"))
      page.css(NOT_CONTENT).remove
      page.css("td, th").each { |cell| cell.add_next_sibling(page.create_text_node(" | ")) }
      page.css(BLOCKS.join(",")).each do |block|
        block.add_previous_sibling(page.create_text_node("\n"))
        block.add_next_sibling(page.create_text_node("\n"))
      end
      text = page.at_css("body")&.text.to_s.lines.map(&:squish).reject { |line| line.delete("| ").empty? }.join("\n")
      if text.length < 200
        raise DocumentText::Unreadable, "The web page has hardly any text. It may be built by JavaScript, or be blocking us. Open it in a browser, then upload a PDF or a saved copy"
      end

      [ [ text ] ]
    end

    def declares_charset? = File.binread(@path, 4096).to_s.match?(/charset=/in)

    def cells(values) = values.map { |value| value.to_s.squish }.join(" | ").sub(/[| ]+\z/, "")

    def xml(name) = Nokogiri::XML(run("unzip", "-p", @path, name)) { |config| config.nonet }.remove_namespaces!

    def utf8(text) = text.dup.force_encoding(Encoding::UTF_8).scrub(" ")

    # Reads a limited amount, as a small zip file can unpack to a huge one
    def run(*command)
      Open3.popen3(*command) do |input, output, errors, process|
        input.close
        output.binmode
        drain = Thread.new { errors.read }
        result = output.read(MAX_UNZIPPED + 1).to_s
        if result.bytesize > MAX_UNZIPPED
          Process.kill("KILL", process.pid)
          raise DocumentText::Unreadable, "The file is too large to read"
        end
        drain.join
        raise DocumentText::Unreadable, "The file is damaged, or protected by a password" unless process.value.success?

        result
      end
    rescue Errno::ENOENT
      raise DocumentText::Unreadable, "#{command.first} is not installed on the server"
    end
  end
end
