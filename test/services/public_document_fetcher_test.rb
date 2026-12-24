require "test_helper"

class PublicDocumentFetcherTest < ActiveSupport::TestCase
  test "refuses anything that is not a public https address" do
    %w[http://example.com/a.pdf file:///etc/passwd ftp://example.com/a https://127.0.0.1/a https://10.0.0.5/a https://169.254.169.254/latest https://[::1]/a https://example.com:8443/a].each do |url|
      assert_raises(PublicDocumentFetcher::Refused, url) { PublicDocumentFetcher.fetch(url) { flunk } }
    end
  end
end
