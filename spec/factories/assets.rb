FactoryBot.define do
  factory :asset do
    attachable { nil }
    s3_key { "MyString" }
    filename { "MyString" }
    content_type { "MyString" }
    byte_size { "" }
    checksum { "MyString" }
    status { "MyString" }
    purpose { "MyString" }
  end
end
