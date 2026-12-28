require "test_helper"

class InterestsControllerTest < ActionDispatch::IntegrationTest
  test "answers 304 when the browser's copy is still current" do
    get interests_path
    get interests_path, headers: {
      "If-None-Match" => response.headers["ETag"],
      "If-Modified-Since" => response.headers["Last-Modified"]
    }

    assert_response :not_modified
  end
end
