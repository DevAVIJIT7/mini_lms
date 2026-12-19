class OrderItem < ApplicationRecord
  belongs_to :order
  belongs_to :course

  has_one :enrollment, dependent: :restrict_with_error

  validates :title, presence: true
  validates :unit_price_cents,
            numericality: { only_integer: true, greater_than: 0 }
  validates :quantity,
            numericality: { only_integer: true, greater_than: 0 }
end
