class CreatePayments < ActiveRecord::Migration[8.1]
  def change
    create_table :payments do |t|
      t.references :order, null: false, foreign_key: true

      t.string :stripe_payment_intent_id
      t.integer :amount_cents, null: false
      t.string :currency, null: false, default: "inr"
      t.string :status, null: false, default: "pending"

      t.timestamps
    end

    add_index :payments,
              :stripe_payment_intent_id,
              unique: true

    add_index :payments, :status

    add_check_constraint :payments,
                         "amount_cents > 0",
                         name: "payments_amount_positive"
  end
end
