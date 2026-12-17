class StripeWebhookEvent < ApplicationRecord
  validates :stripe_event_id, presence: true
  validates :event_type, presence: true
end
