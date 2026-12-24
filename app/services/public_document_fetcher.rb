require "net/http"
require "resolv"

# Downloads a document from a public website. The address comes from an agent, so
# anything that points inside our own network is refused.
class PublicDocumentFetcher
  class Refused < StandardError; end

  MAX_REDIRECTS = 4
  INTERNAL = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24 192.168.0.0/16
    198.18.0.0/15 224.0.0.0/4 240.0.0.0/4 ::/128 ::1/128 ::ffff:0:0/96 64:ff9b::/96 fc00::/7 fe80::/10 ff00::/8
  ].map { |range| IPAddr.new(range) }.freeze

  def self.public_address(host)
    addresses = Resolv.getaddresses(host)
    raise Refused, "#{host} could not be found" if addresses.empty?
    raise Refused, "#{host} is not a public website" if addresses.any? { |address| INTERNAL.any? { |range| range.include?(IPAddr.new(address)) } }

    addresses.first
  end

  def self.fetch(url, redirects: MAX_REDIRECTS, &block)
    uri = URI.parse(url.to_s)
    raise Refused, "Only https addresses are allowed" unless uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.host.present?

    location = content_type = charset = nil
    file = Tempfile.new([ "register", File.extname(uri.path)[/\A\.\w{1,5}\z/].to_s ], binmode: true)
    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = public_address(uri.host) # connect to the address that was checked
    http.use_ssl = true
    http.open_timeout = 10
    http.read_timeout = 60
    http.start do
      http.request_get(uri.request_uri, "User-Agent" => "ORPI (https://github.com/joshmcarthur/open-register-of-pecuniary-interests)") do |response|
        case response
        when Net::HTTPRedirection then location = URI.join(uri, response["location"].to_s).to_s
        when Net::HTTPSuccess
          content_type, charset = response.content_type, response.type_params["charset"]
          save(response, file)
        else raise Refused, "#{uri.host} answered with status #{response.code}"
        end
      end
    end

    if location
      raise Refused, "Too many redirects" if redirects.zero?
      return fetch(location, redirects: redirects - 1, &block)
    end

    file.rewind
    yield file, content_type, charset
  rescue URI::InvalidURIError
    raise Refused, "That is not a valid address"
  rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => e
    raise Refused, "The download failed: #{e.message}"
  ensure
    file&.close!
  end

  def self.save(response, file)
    response.read_body do |chunk|
      file.write(chunk)
      raise Refused, "The file is too large" if file.size > RegisterDraftDocument::MAX_SIZE
    end
  end
  private_class_method :save
end
