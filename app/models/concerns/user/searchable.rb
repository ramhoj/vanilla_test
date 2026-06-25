module User::Searchable
  extend ActiveSupport::Concern

  class_methods do
    def search(term)
      term = term.to_s.strip

      if term.blank?
        all
      else
        where("lower(name) LIKE :pattern OR lower(email) LIKE :pattern", pattern: "%#{term.downcase}%")
      end.order(:name)
    end
  end
end
