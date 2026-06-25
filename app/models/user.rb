class User < ApplicationRecord
  include Searchable

  validates :name, presence: true
  validates :email, presence: true, uniqueness: true
end
