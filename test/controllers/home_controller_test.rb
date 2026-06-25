require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "renders the select picker shell" do
    get root_path

    assert_response :success
    assert_select "[data-controller=select]"
    assert_select "button.ui-button", text: "Choose a user"
  end
end
