
class AssetsController < ApplicationController
  before_action :require_login

  ALLOWED_TYPES = %w[
    image/jpeg
    image/png
    image/webp
  ].freeze

  MAX_FILE_SIZE = 5.megabytes

  def presign
    content_type = params.require(:content_type)
    filename = File.basename(params.require(:filename).to_s).first(255)
    byte_size = params.require(:byte_size).to_i

    unless ALLOWED_TYPES.include?(content_type)
      return render json: { error: "Unsupported file format" },
                    status: :unprocessable_entity
    end

    unless byte_size.positive? && byte_size <= MAX_FILE_SIZE
      return render json: { error: "File size must be between 1 byte and 5 MB" },
                    status: :unprocessable_entity
    end

    extension = {
      "image/jpeg" => "jpg",
      "image/png" => "png",
      "image/webp" => "webp"
    }.fetch(content_type)

    key = "assets/originals/#{SecureRandom.uuid}.#{extension}"

    asset = current_user.assets.create!(
      s3_key: key,
      filename: filename,
      content_type: content_type,
      byte_size: byte_size,
      purpose: "thumbnail",
      status: "pending"
    )

    upload_url = S3PresignedUrlService.new.generate(
      key: key,
      content_type: content_type
    )

    render json: {
      asset_id: asset.id,
      upload_url: upload_url
    }, status: :created

  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.message },
           status: :unprocessable_entity
  end

  def complete
    asset = current_user.assets.find_by(id: params[:id])

    unless asset
      return render json: { error: "Asset not found" },
                    status: :not_found
    end

    unless asset.pending?
      return render json: { error: "Asset is not awaiting upload" },
                    status: :unprocessable_entity
    end

    s3 = Aws::S3::Client.new(
      region: ENV.fetch("AWS_REGION", "ap-south-1")
    )

    object = s3.head_object(
      bucket: ENV.fetch("AWS_S3_BUCKET"),
      key: asset.s3_key
    )

    actual_size = object.content_length

    unless object.content_type == asset.content_type &&
           actual_size.positive? &&
           actual_size <= MAX_FILE_SIZE &&
           actual_size == asset.byte_size

      asset.update!(status: "failed")

      return render json: {
        error: "Uploaded file failed validation"
      }, status: :unprocessable_entity
    end

    asset.update!(
      status: "uploaded",
      byte_size: actual_size
    )

    render json: {
      asset_id: asset.id,
      status: asset.status
    }

  rescue Aws::S3::Errors::NotFound
    render json: { error: "File not found in S3" },
           status: :unprocessable_entity
  end
end
