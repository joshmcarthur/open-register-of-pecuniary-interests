module ApplicationHelper
  # "page 4", "sheet 2", or nil for a web page, which has no parts
  def source_place(kind, numbers)
    part = kind.present? ? RegisterImport::DocumentReader::KINDS.dig(kind, :part) : "page"
    "#{part.pluralize(numbers.size)} #{numbers.to_sentence}" if part && numbers.present?
  end

  # Opens a PDF at the page. For a web page, opens the live page and highlights
  # the wording, where the browser supports it.
  def source_href(file:, kind:, url:, numbers:, wording:)
    if kind == "web_page" && url.to_s.start_with?("https://")
      "#{url.split("#").first}#:~:text=#{ERB::Util.url_encode(wording.truncate_words(8, omission: "")).gsub("-", "%2D")}"
    elsif file&.attached?
      rails_blob_path(file, disposition: "inline", anchor: ("page=#{numbers.first}" if source_place(kind, numbers)))
    end
  end

  def filter_badge_class(filter_type)
    case filter_type
    when :jurisdiction
      "badge-primary"
    when :party
      "badge-secondary"
    when :interest_category
      "badge-accent"
    when :jurisdiction_type
      "badge-base-200"
    when :source
      "badge-warning"
    else
      "badge-neutral"
    end
  end

  def political_party_badge(party, **kwargs)
    case party
    when "National"
      image_tag("party-logos/nz-national.png", **kwargs.reverse_merge(alt: "National Party"))
    when "Labour"
      image_tag("party-logos/nz-labour.svg", **kwargs.reverse_merge(alt: "Labour Party"))
    when "Green"
      image_tag("party-logos/nz-green.svg", **kwargs.reverse_merge(alt: "Green Party"))
    when "NZ First"
      image_tag("party-logos/nz-new-zealand-first.png", **kwargs.reverse_merge(alt: "NZ First Party"))
    when "ACT"
      image_tag("party-logos/nz-act.svg", **kwargs.reverse_merge(alt: "ACT Party"))
    when "Te Pāti Māori"
      image_tag("party-logos/nz-te-pati-maori.svg", **kwargs.reverse_merge(alt: "Te Pāti Māori"))
    end
  end
end
