FactoryBot.define do
  factory :order do
    association :user
    amount_cents { 2_000 }
    currency { "inr" }
    status { :pending }
  end
end
