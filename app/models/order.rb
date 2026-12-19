class Order < ApplicationRecord
  belongs_to :user

  has_many :order_items, dependent: :restrict_with_error
  has_many :courses, through: :order_items
  has_many :payments, dependent: :restrict_with_error

  enum :status, {
    pending: "pending",
    paid: "paid",
    cancelled: "cancelled",
    refunded: "refunded"
  }, default: :pending

  validates :amount_cents,
            numericality: {
              only_integer: true,
              greater_than: 0
            }

  validates :currency, presence: true
end
