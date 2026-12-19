class Cart < ApplicationRecord
  belongs_to :user

  has_many :cart_items, dependent: :destroy
  has_many :courses, through: :cart_items

  enum :status, {
    active: "active",
    checked_out: "checked_out",
    abandoned: "abandoned"
  }, default: :active

  def total_cents
    cart_items.sum { |item| item.course.price_cents }
  end
end
