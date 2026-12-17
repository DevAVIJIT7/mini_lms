# Mini-LMS: Payment & Order Lifecycle

**Project:** Mini-LMS  
**Payment Provider:** Stripe (Payment Intents)  
**Framework:** Ruby on Rails 8.1  
**Background Jobs:** Sidekiq + Redis  
**Payment Type:** One-time course purchases  
**Currency:** INR (currently)

---

## 1. Objective

Build a reliable payment and enrollment lifecycle that handles:

- Successful and failed payments.
- Browser redirects and network failures.
- Stripe webhook retries and duplicate events.
- Payment retries with different payment methods.
- Order and cart synchronization.
- Enrollment creation and duplicate prevention.
- Refunds and cancellations.
- Recovery of payments when webhook delivery fails.

**Core principle:** Stripe is the payment authority. Mini-LMS maintains its own payment and order records, synchronized through verified Stripe events and reconciliation.

---

## 2. Application Architecture

### 2.1 Models and relationships

```text
User
 ├── has_many :carts
 │    └── has_many :cart_items
 │         └── belongs_to :course
 │
 ├── has_many :orders
 │    ├── has_many :order_items
 │    │    └── has_one :enrollment
 │    │
 │    └── has_many :payments
 │         └── belongs_to :order
 │
 └── has_many :enrollments
      ├── belongs_to :course
      └── belongs_to :order_item
```

### 2.2 Main models

| Model | Responsibility |
|---|---|
| User | Customer and Stripe customer information |
| Course | Course catalogue and pricing |
| Cart | Active shopping session |
| CartItem | Courses added to cart |
| Order | Immutable purchase snapshot and payment lifecycle |
| OrderItem | Purchased course, price and quantity snapshot |
| Payment | Stripe PaymentIntent and payment status |
| Enrollment | Course access after successful payment |
| StripeWebhookEvent | Stripe event deduplication and processing status |

### 2.3 Status lifecycle

**Cart**

- active
- checked_out
- abandoned

**Order**

- pending
- paid
- cancelled
- refunded

**Payment**

- pending
- processing
- succeeded
- failed
- canceled

**Enrollment**

- active
- revoked

---

## 3. Complete Purchase Flow

### Phase A: Shopping

1. User logs into Mini-LMS through Mini-AMS OIDC.
2. User browses published courses.
3. User adds courses to cart.
4. Cart remains active.
5. Course cards show whether a course is already in the cart or enrolled.

### Phase B: Checkout

1. User opens the cart.
2. User proceeds to checkout.
3. `CheckoutService` validates:
   - Cart is active.
   - Cart is not empty.
   - All courses are published.
   - User is not already enrolled.
   - All courses use the same currency.
4. Create an Order with status `pending`.
5. Create OrderItems using price and title snapshots.
6. Keep cart active until payment succeeds.

### Phase C: Payment initialization

1. User submits billing details.
2. `OrderPaymentsController#create` validates billing information.
3. `PaymentIntentService`:
   - Creates or retrieves the Stripe customer.
   - Creates a Payment record.
   - Creates or reuses a PaymentIntent.
   - Stores the Stripe PaymentIntent ID.
4. Render the Stripe Payment Element.
5. Browser confirms payment through Stripe.js.

### Phase D: Payment confirmation

Two independent channels:

**Browser channel**

```text
Stripe.js
   |
   v
Stripe confirms payment
   |
   v
Browser redirects to Mini-LMS
   |
   v
OrderPaymentsController#show
   |
   v
Displays persisted payment/order status
```

**Webhook channel**

```text
Stripe
   |
   v
POST /webhooks/stripe
   |
   v
StripeWebhooksController
   |
   v
Verify signature
   |
   v
Persist StripeWebhookEvent
   |
   v
Background Job (Sidekiq)
   |
   v
PaymentSuccessService
   |
   v
Verify PaymentIntent
   |
   v
Update Payment and Order
   |
   v
Create Enrollments
   |
   v
Update Cart
```

The webhook channel is authoritative for normal payment fulfillment. Browser redirection is not proof of payment.

### Phase E: Successful payment

Inside a database transaction:

1. Verify PaymentIntent ID, status, amount and currency.
2. Verify the PaymentIntent belongs to the expected order.
3. Mark Payment `succeeded`.
4. Mark Order `paid`.
5. Create one Enrollment per OrderItem.
6. Remove purchased courses from the user's active cart.
7. Mark cart `checked_out` if empty.
8. Commit the transaction.

All operations must be safe to repeat.

### Phase F: Order confirmation

`OrdersController#show` retrieves the persisted order, payment and enrollment information.

The page displays:

- Order number.
- Purchased courses.
- Item prices and total.
- Payment status.
- Order status.
- Enrollment status.

---

## 4. Controllers, Services and Jobs

### Controllers

| Component | Responsibility |
|---|---|
| SessionsController | Mini-AMS OIDC authentication |
| CoursesController | Course catalogue |
| CartsController | Cart display |
| CartItemsController | Add/remove cart items |
| CheckoutsController | Checkout initiation |
| OrderPaymentsController | Billing and Stripe Payment Element |
| OrdersController | Order confirmation |
| StripeWebhooksController | Receive and authenticate Stripe events |

### Services

| Service | Responsibility |
|---|---|
| CheckoutService | Validate cart and create order |
| PaymentIntentService | Create/reuse Stripe PaymentIntent |
| PaymentSuccessService | Fulfill successfully paid order |
| PaymentFailureService | Process failed/canceled payment events |
| PaymentReconciliationService | Recover payments missed by webhook processing |
| RefundService | Process refunds and enrollment consequences |

### Background jobs

| Job | Responsibility |
|---|---|
| ProcessStripeWebhookJob | Process persisted Stripe events |
| ReconcilePaymentsJob | Find and reconcile stale pending payments |
| ProcessRefundJob | Process refund-related events if needed |

---

## 5. Edge Case Test Matrix

### Group A — Successful payment

| ID | Scenario | Expected result |
|---|---|---|
| PAY-001 | Successful card payment | Payment succeeded, order paid |
| PAY-002 | Successful payment creates enrollment | One enrollment per order item |
| PAY-003 | Successful payment removes purchased cart items | Purchased items removed |
| PAY-004 | Cart becomes empty | Cart checked_out |
| PAY-005 | Cart contains additional courses | Unpurchased items remain |
| PAY-006 | User refreshes confirmation page | No duplicate enrollment |
| PAY-007 | Browser closes after successful payment | Webhook completes purchase |

### Group B — Webhook reliability

| ID | Scenario | Expected result |
|---|---|---|
| WH-001 | Valid webhook signature | Event accepted |
| WH-002 | Invalid webhook signature | HTTP 400 |
| WH-003 | Duplicate event ID | Process once |
| WH-004 | Two different events for same PaymentIntent | No duplicate fulfillment |
| WH-005 | Webhook processing fails | Event remains retryable |
| WH-006 | Sidekiq unavailable | Persisted event can be processed later |
| WH-007 | Rails unavailable during payment | Stripe retries delivery |
| WH-008 | Stripe exhausts automatic retries | Reconciliation recovers payment |
| WH-009 | Unknown event type | Acknowledge without fulfillment |
| WH-010 | Webhook arrives out of order | Do not downgrade successful payment |

### Group C — Payment failures and retries

| ID | Scenario | Expected result |
|---|---|---|
| PAY-008 | Card declined | Payment failed; order pending |
| PAY-009 | Customer retries with another card | Payment can succeed |
| PAY-010 | PaymentIntent requires another action | Remain awaiting customer action |
| PAY-011 | PaymentIntent canceled | Do not reuse canceled intent |
| PAY-012 | Multiple failed attempts | Preserve payment history |
| PAY-013 | Payment succeeds after a retry | Fulfill order exactly once |
| PAY-014 | Two payment attempts succeed | Detect duplicate charge |

### Group D — Data integrity and concurrency

| ID | Scenario | Expected result |
|---|---|---|
| DB-001 | Amount mismatch | Reject fulfillment |
| DB-002 | Currency mismatch | Reject fulfillment |
| DB-003 | PaymentIntent belongs to another order | Reject fulfillment |
| DB-004 | Order already canceled | Do not automatically fulfill |
| DB-005 | Order already refunded | Do not fulfill |
| DB-006 | Enrollment already exists | No duplicate enrollment |
| DB-007 | Enrollment previously revoked | Apply re-enrollment policy |
| DB-008 | Two orders contain same course | Prevent duplicate purchase or reconcile |
| DB-009 | Cart modified during payment | Remove only purchased courses |
| DB-010 | Two webhooks processed concurrently | No duplicate fulfillment |

### Group E — Refunds and cancellation

| ID | Scenario | Expected result |
|---|---|---|
| REF-001 | Full refund | Refund recorded and order refunded |
| REF-002 | Partial refund | Refunded amount tracked |
| REF-003 | Refund webhook delivered twice | No duplicate refund processing |
| REF-004 | Refund after enrollment | Apply enrollment revocation policy |
| REF-005 | Admin cancels pending order | Payment and cart handled safely |
| REF-006 | Payment succeeds after cancellation | Manual reconciliation/refund path |

### Group F — Reconciliation and monitoring

| ID | Scenario | Expected result |
|---|---|---|
| REC-001 | Pending order with succeeded PaymentIntent | Mark paid and fulfill |
| REC-002 | Pending order with processing PaymentIntent | Keep pending |
| REC-003 | Pending order with failed PaymentIntent | Keep retryable |
| REC-004 | Reconciliation runs twice | No duplicate fulfillment |
| REC-005 | Stripe API unavailable | Retry reconciliation later |
| REC-006 | Payment cannot be matched locally | Log and alert for investigation |

---

## 6. Non-functional requirements

- Verify all Stripe webhook signatures.
- Never trust browser query parameters as proof of payment.
- Keep Stripe secrets out of source control.
- Use database transactions for fulfillment.
- Use unique database constraints for event and enrollment deduplication.
- Make background jobs idempotent.
- Keep webhook responses fast.
- Log Stripe event IDs, PaymentIntent IDs, order IDs and processing errors.
- Avoid logging payment secrets or client secrets.
- Provide recovery for failed jobs and missed webhook deliveries.

---

## 7. Implementation Progress

| Area | Status |
|---|---|
| Mini-AMS OIDC login | Complete |
| Course catalogue | Complete |
| Shopping cart | Implemented |
| CheckoutService | Implemented |
| Stripe customer creation | Implemented |
| PaymentIntent creation | Implemented |
| Stripe Payment Element | Implemented |
| Stripe webhook route | Added |
| Stripe webhook event model | Planned/being implemented |
| PaymentSuccessService | Initial implementation |
| Asynchronous webhook processing | Pending |
| Payment failure handling | Pending |
| Payment reconciliation | Pending |
| Refund lifecycle | Pending |
| Automated edge-case tests | Pending |

---

## 8. Implementation Roadmap

We will implement and test one case at a time.

1. WH-001: Valid webhook signature and event persistence.
2. WH-003: Duplicate webhook event handling.
3. PAY-001: Successful payment updates Payment and Order.
4. PAY-002: Idempotent enrollment creation.
5. PAY-003–005: Cart cleanup.
6. WH-005–006: Background job reliability.
7. PAY-007 / WH-007: Browser and network failure recovery.
8. PAY-008–013: Payment failure and retry lifecycle.
9. DB-001–010: Data integrity and concurrency.
10. REC-001–006: Reconciliation.
11. REF-001–006: Refund and cancellation lifecycle.

For every test case:

- Understand the scenario.
- Write the failing automated test.
- Implement the smallest required change.
- Run the test.
- Verify database state.
- Update this document.
- Move to the next case.

**Definition of done:** Every critical payment lifecycle scenario has an automated test and a verified expected result.