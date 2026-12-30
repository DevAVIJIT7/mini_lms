class Asset < ApplicationRecord
  belongs_to :attachable, polymorphic: true, optional: true
  belongs_to :user

  enum :status, {
    pending: "pending",
    uploaded: "uploaded",
    processing: "processing",
    processed: "processed",
    failed: "failed"
  }

  validates :s3_key, presence: true, uniqueness: true
  validates :filename, presence: true
  validates :content_type, presence: true
  validates :purpose, presence: true

  validates :byte_size,
            numericality: { only_integer: true, greater_than: 0 },
            allow_nil: true

  validates :purpose,
          inclusion: {
            in: %w[thumbnail banner gallery avatar]
          }
end