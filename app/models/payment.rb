class Payment < ApplicationRecord
  belongs_to :order

  enum :status, {
    pending: "pending",
    processing: "processing",
    succeeded: "succeeded",
    failed: "failed",
    canceled: "canceled"
  }, default: :pending

  validates :amount_cents,
            numericality: { only_integer: true, greater_than: 0 }
  validates :currency, presence: true
end
