class S3Service
  def initialize
    @bucket_name = ENV.fetch("AWS_S3_BUCKET")
    @s3_client = Aws::S3::Client.new
  end

  def upload(key:, file:, content_type:)
    @s3_client.put_object(
      bucket: @bucket_name,
      key: key,
      body: file,
      content_type: content_type
    )
  end

  def exists?(key:)
    @s3_client.head_object(
      bucket: @bucket_name,
      key: key
    )

    true
  rescue Aws::S3::Errors::NotFound
    false
  end
end