class S3PresignedUrlService
  EXPIRY = 5.minutes.to_i

  def initialize
    @bucket = ENV.fetch("AWS_S3_BUCKET")

    @client = Aws::S3::Client.new(
      region: ENV.fetch("AWS_REGION", "ap-south-1")
    )

    @presigner = Aws::S3::Presigner.new(client: @client)
  end

  def generate(key:, content_type:)
    @presigner.presigned_url(
      :put_object,
      bucket: @bucket,
      key: key,
      content_type: content_type,
      expires_in: EXPIRY
    )
  end

  def head_object(key:)
    @client.head_object(
      bucket: @bucket,
      key: key
    )
  end

  def delete_object(key:)
    @client.delete_object(
      bucket: @bucket,
      key: key
    )
  end

  def object_exists?(key:)
    head_object(key:)
    true
  rescue Aws::S3::Errors::NotFound
    false
  end
end