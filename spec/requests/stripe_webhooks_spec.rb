
require "rails_helper"
require "openssl"
require "json"

RSpec.describe "Stripe webhooks", type: :request do
  let(:webhook_secret) { "whsec_test_secret" }

  before do
    allow(ENV).to receive(:fetch)
      .with("STRIPE_WEBHOOK_SECRET")
      .and_return(webhook_secret)
  end

  describe "POST /webhooks/stripe" do
    let(:event_id) { "evt_test_123" }

    let(:payload) do
      {
        id: event_id,
        object: "event",
        type: "customer.created",
        data: {
          object: {
            id: "cus_test_123",
            object: "customer"
          }
        }
      }.to_json
    end

    def stripe_signature(payload, secret:, timestamp: Time.now.to_i)
      signed_payload = "#{timestamp}.#{payload}"

      signature = OpenSSL::HMAC.hexdigest(
        "SHA256",
        secret,
        signed_payload
      )

      "t=#{timestamp},v1=#{signature}"
    end

    def send_webhook(payload:, signature:)
      post "/webhooks/stripe",
           params: payload,
           headers: {
             "CONTENT_TYPE" => "application/json",
             "Stripe-Signature" => signature
           }
    end

    context "when the signature is valid" do
      let(:signature) do
        stripe_signature(payload, secret: webhook_secret)
      end

      it "returns HTTP 200" do
        send_webhook(payload: payload, signature: signature)

        expect(response).to have_http_status(:ok)
      end

      it "persists the webhook event" do
        expect {
          send_webhook(payload: payload, signature: signature)
        }.to change(StripeWebhookEvent, :count).by(1)
      end

      it "stores the Stripe event ID and event type" do
        send_webhook(payload: payload, signature: signature)

        webhook_event = StripeWebhookEvent.find_by!(
          stripe_event_id: event_id
        )

        expect(webhook_event.event_type).to eq("customer.created")
        expect(webhook_event.processed_at).to be_present
      end
    end

    context "when the signature is invalid" do
      it "returns HTTP 400" do
        send_webhook(
          payload: payload,
          signature: "t=#{Time.now.to_i},v1=invalid"
        )

        expect(response).to have_http_status(:bad_request)
      end

      it "does not persist the webhook event" do
        expect {
          send_webhook(
            payload: payload,
            signature: "t=#{Time.now.to_i},v1=invalid"
          )
        }.not_to change(StripeWebhookEvent, :count)
      end
    end

    context "when the JSON payload is malformed" do
      let(:malformed_payload) { '{"id":' }

      it "returns HTTP 400" do
        signature = stripe_signature(
          malformed_payload,
          secret: webhook_secret
        )

        send_webhook(
          payload: malformed_payload,
          signature: signature
        )

        expect(response).to have_http_status(:bad_request)
      end

      it "does not persist a webhook event" do
        signature = stripe_signature(
          malformed_payload,
          secret: webhook_secret
        )

        expect {
          send_webhook(
            payload: malformed_payload,
            signature: signature
          )
        }.not_to change(StripeWebhookEvent, :count)
      end
    end

    context "when the same event is delivered more than once" do
      before do
        payment_success_service = double("PaymentSuccessService")

        allow(PaymentSuccessService).to receive(:new)
          .and_return(payment_success_service)

        allow(payment_success_service).to receive(:call)
      end

      let(:payment_payload) do
        {
          id: event_id,
          object: "event",
          type: "payment_intent.succeeded",
          data: {
            object: {
              id: "pi_test_123",
              object: "payment_intent"
            }
          }
        }.to_json
      end

      let(:payment_signature) do
        stripe_signature(payment_payload, secret: webhook_secret)
      end

      let(:payment_success_service) do
        instance_double(PaymentSuccessService)
      end

      it "does not create duplicate webhook event records" do
        2.times do
          send_webhook(
            payload: payment_payload,
            signature: payment_signature
          )
        end

        expect(
          StripeWebhookEvent.where(stripe_event_id: event_id).count
        ).to eq(1)
      end

      it "does not process an already processed event again" do
        expect(PaymentSuccessService).to receive(:new).once
          .and_return(double(call: nil))

        2.times do
          send_webhook(
            payload: payment_payload,
            signature: payment_signature
          )
        end

        expect(response).to have_http_status(:ok)
      end

      it "returns HTTP 200 for the duplicate delivery" do
        2.times do
          send_webhook(
            payload: payment_payload,
            signature: payment_signature
          )
        end

        expect(response).to have_http_status(:ok)
      end
    end
  end
end
