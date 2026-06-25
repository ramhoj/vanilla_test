require "test_helper"

class User::SearchableTest < ActiveSupport::TestCase
  setup { User.delete_all }

  test "matches on name" do
    match = User.create!(name: "Alice Example", email: "alice@example.com")
    User.create!(name: "Bob Example", email: "bob@example.com")

    assert_equal [ match ], User.search("alice")
  end

  test "matches on email" do
    match = User.create!(name: "Carol Example", email: "findme@example.com")
    User.create!(name: "Dave Example", email: "other@example.com")

    assert_equal [ match ], User.search("findme")
  end

  test "is case insensitive" do
    match = User.create!(name: "Alice Example", email: "alice@example.com")

    assert_equal [ match ], User.search("ALICE")
  end

  test "returns all users ordered by name when the term is blank" do
    second_user = User.create!(name: "Zed Example", email: "zed@example.com")
    first_user = User.create!(name: "Amy Example", email: "amy@example.com")

    assert_equal [ first_user, second_user ], User.search(nil)
  end
end
