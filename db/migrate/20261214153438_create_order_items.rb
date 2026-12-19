class CreateOrderItems < ActiveRecord::Migration[8.1]
  def change
    create_table :order_items do |t|
      t.references :order, null: false, foreign_key: true
      t.references :course, null: false, foreign_key: true

      # Purchase-time snapshots
      t.string :title, null: false
      t.integer :unit_price_cents, null: false
      t.string :currency, null: false, default: "inr"
      t.integer :quantity, null: false, default: 1

      t.timestamps
    end

    add_check_constraint :order_items,
                         "unit_price_cents > 0 AND quantity > 0",
                         name: "order_items_valid_price_quantity"

    add_index :order_items, [ :order_id, :course_id ],
              unique: true
  end
end
