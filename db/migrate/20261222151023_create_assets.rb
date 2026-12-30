class CreateAssets < ActiveRecord::Migration[8.1]
  def change
    create_table :assets do |t|
      t.references :attachable,
                   polymorphic: true,
                   null: false,
                   index: true

      t.string :s3_key, null: false
      t.string :filename, null: false
      t.string :content_type, null: false
      t.bigint :byte_size
      t.string :checksum

      t.string :status, null: false, default: "pending"
      t.string :purpose, null: false

      t.timestamps
    end

    add_index :assets, :s3_key, unique: true
    add_index :assets, [:attachable_type, :attachable_id, :purpose]
  end
end
