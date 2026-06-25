require "test_helper"

class SelectPartialTest < ActionView::TestCase
  test "renders a generic shell without caller-specific content" do
    render "shared/select", label: "Choose an option", results_path: "/options"

    assert_includes rendered, "Choose an option"
    assert_includes rendered, 'data-controller="select"'
    assert_includes rendered, 'data-select-results-path-value="/options"'
    assert_no_match(/Search to load users/, rendered)
  end

  test "shows the selected label instead of the default" do
    render "shared/select", label: "Choose a user", results_path: "/users", selected_label: "Ada Lovelace", selected_value: "1"

    assert_includes rendered, "Ada Lovelace"
    assert_includes rendered, 'data-select-selected-value="1"'
    assert_no_match(/Choose a user/, rendered)
  end
end
