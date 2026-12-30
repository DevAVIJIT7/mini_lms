class User < ApplicationRecord
  has_many :carts, dependent: :destroy

  has_many :cart_items, through: :carts

  has_many :orders, dependent: :restrict_with_error

  has_many :payments, through: :orders

  has_many :order_items, through: :orders

  has_many :enrollments, dependent: :restrict_with_error

  has_many :enrolled_courses,
           through: :enrollments,
           source: :course

  has_many :assets, dependent: :destroy

  has_one :profile_image,
        -> { where(purpose: "profile") },
        class_name: "Asset",
        as: :attachable

  validates :email, presence: true
  validates :billing_name, presence: true, on: :update
end
