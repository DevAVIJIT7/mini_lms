class AddBillingDetailsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :billing_name, :string
    add_column :users, :billing_address_line1, :string
    add_column :users, :billing_address_line2, :string
    add_column :users, :billing_city, :string
    add_column :users, :billing_state, :string
    add_column :users, :billing_postal_code, :string
    add_column :users, :billing_country, :string
    add_column :users, :stripe_customer_id, :string
  end
end
