class Enrollment < ApplicationRecord
  belongs_to :user
  belongs_to :course
  belongs_to :order_item

  enum :status, {
    active: "active",
    revoked: "revoked"
  }, default: :active

  validates :course_id, uniqueness: { scope: :user_id }
  validates :order_item_id, uniqueness: true
end
