
function initializeStripePayment() {
  const container = document.getElementById("stripe-payment");

  // Don't initialize when the payment form isn't present.
  if (!container || container.dataset.initialized === "true") {
    return;
  }

  const publishableKey = container.dataset.publishableKey;
  const clientSecret = container.dataset.clientSecret;
  const returnUrl = container.dataset.returnUrl;

  if (!publishableKey || !clientSecret || !window.Stripe) {
    console.error("Stripe configuration is missing.");
    return;
  }

  container.dataset.initialized = "true";

  const stripe = Stripe(publishableKey);

  const elements = stripe.elements({
    clientSecret: clientSecret
  });

  const paymentElement = elements.create("payment");

  paymentElement.mount("#payment-element");

  const submitButton = document.getElementById("submit-payment");
  const messageElement = document.getElementById("payment-message");

  submitButton.addEventListener("click", async () => {
    submitButton.disabled = true;
    submitButton.textContent = "Processing...";

    messageElement.textContent = "";

    try {
      const { error } = await stripe.confirmPayment({
        elements: elements,
        confirmParams: {
          return_url: returnUrl
        }
      });

      if (error) {
        messageElement.textContent = error.message;

        submitButton.disabled = false;
        submitButton.textContent = "Pay Now";
      }
    } catch (error) {
      console.error("Payment confirmation error:", error);

      messageElement.textContent =
        "Something went wrong. Please try again.";

      submitButton.disabled = false;
      submitButton.textContent = "Pay Now";
    }
  });
}

// Initial page load.
document.addEventListener("DOMContentLoaded", initializeStripePayment);

// Rails Turbo navigation.
document.addEventListener("turbo:load", initializeStripePayment);
