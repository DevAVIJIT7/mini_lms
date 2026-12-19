class CreateCarts < ActiveRecord::Migration[8.1]
  def change
    create_table :carts do |t|
      t.references :user, null: false, foreign_key: true
      t.string :status, null: false, default: "active"

      t.timestamps
    end

    # Only one active cart per user.
    add_index :carts, :user_id,
              unique: true,
              where: "status = 'active'",
              name: "index_carts_on_user_id_active"
  end
end
