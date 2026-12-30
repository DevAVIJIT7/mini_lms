class Course < ApplicationRecord
  has_many :cart_items, dependent: :destroy
  has_many :carts, through: :cart_items

  has_many :order_items, dependent: :restrict_with_error
  has_many :orders, through: :order_items

  has_many :enrollments, dependent: :restrict_with_error
  has_many :users, through: :enrollments

  has_many :assets, as: :attachable, dependent: :restrict_with_error

  has_many :thumbnails,
           -> { where(purpose: "thumbnail") },
           class_name: "Asset",
           as: :attachable

  scope :published, -> { where(published: true) }

  validates :title, presence: true
  validates :description, presence: true
  validates :price_cents,
            numericality: { only_integer: true, greater_than: 0 }
  validates :currency, presence: true

  def price
    price_cents / 100.0
  end
end
