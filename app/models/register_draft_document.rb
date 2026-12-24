class RegisterDraftDocument < ApplicationRecord
  MAX_SIZE = 100.megabytes

  belongs_to :register_draft
  has_one_attached :file

  validates :label, presence: true, uniqueness: { scope: :register_draft_id }
  validates :kind, inclusion: { in: RegisterImport::DocumentReader::KINDS.keys }

  class Rejected < StandardError; end

  # Keeps a copy of the source as it is now. Councils replace their web pages
  # and files, and an interest has to stay traceable afterwards.
  def self.add(draft:, label:, io:, url: nil, content_type: nil, charset: nil)
    raise Rejected, "The file is larger than #{MAX_SIZE / 1.megabyte} MB" if io.size > MAX_SIZE

    reader = RegisterImport::DocumentReader.new(io.path, content_type: content_type, charset: charset)
    document = draft.documents.find_or_initialize_by(label: label)
    document.update!(url: url, kind: reader.kind, checksum: Digest::SHA256.file(io.path).hexdigest, readings: reader.text.readings)
    io.rewind
    format = RegisterImport::DocumentReader::KINDS.fetch(reader.kind)
    document.file.attach(io: io, filename: "#{label.parameterize.presence || "register"}.#{format[:extension]}", content_type: format[:content_type])
    document
  rescue RegisterImport::DocumentText::Unreadable => e
    raise Rejected, e.message
  end

  def text = @text ||= RegisterImport::DocumentText.new(readings)

  # "page", "sheet", or nil when the document isn't divided up
  def part_name = RegisterImport::DocumentReader::KINDS.dig(kind, :part)

  # A page as a picture, for scans and for tables that don't read well as text
  def page_image(number)
    raise Rejected, "Only PDF pages can be viewed as pictures. Use read_pages" unless kind == "pdf"

    file.open do |pdf|
      image, _error, status = Open3.capture3("pdftoppm", "-f", number.to_s, "-l", number.to_s, "-jpeg", "-scale-to", "1600", pdf.path, binmode: true)
      raise Rejected, "Page #{number} could not be drawn" unless status.success? && image.present?

      image
    end
  end
end
