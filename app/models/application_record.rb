class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  if Rails.env.development?
    connects_to database: {
      writing: :primary,
      reading: :primary_replica
    }
  end
end
