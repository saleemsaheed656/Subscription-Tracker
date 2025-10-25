;; Subscription Tracker Smart Contract
;; A robust contract for managing recurring subscriptions with payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-interval (err u105))
(define-constant err-subscription-inactive (err u106))
(define-constant err-payment-failed (err u107))
(define-constant err-not-due (err u108))
(define-constant err-already-cancelled (err u109))

;; Data Variables
(define-data-var subscription-nonce uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5% (basis points)

;; Data Maps
(define-map subscriptions
    uint
    {
        subscriber: principal,
        provider: principal,
        amount: uint,
        interval: uint,
        start-block: uint,
        last-payment-block: uint,
        next-payment-block: uint,
        is-active: bool,
        total-payments: uint,
        metadata: (string-ascii 256)
    }
)

(define-map user-subscriptions
    principal
    (list 50 uint)
)

(define-map provider-subscriptions
    principal
    (list 50 uint)
)

(define-map subscription-payments
    {subscription-id: uint, payment-index: uint}
    {
        amount: uint,
        block-height: uint,
        timestamp: uint
    }
)

;; Private Functions
(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) u10000)
)

(define-private (add-to-list (item uint) (existing-list (list 50 uint)))
    (unwrap! (as-max-len? (append existing-list item) u50) existing-list)
)

;; Read-Only Functions
(define-read-only (get-subscription (subscription-id uint))
    (ok (map-get? subscriptions subscription-id))
)

(define-read-only (get-user-subscriptions (user principal))
    (ok (default-to (list) (map-get? user-subscriptions user)))
)

(define-read-only (get-provider-subscriptions (provider principal))
    (ok (default-to (list) (map-get? provider-subscriptions provider)))
)

(define-read-only (get-payment-details (subscription-id uint) (payment-index uint))
    (ok (map-get? subscription-payments {subscription-id: subscription-id, payment-index: payment-index}))
)

(define-read-only (is-payment-due (subscription-id uint))
    (match (map-get? subscriptions subscription-id)
        subscription
        (ok (and 
            (get is-active subscription)
            (>= block-height (get next-payment-block subscription))
        ))
        (err err-not-found)
    )
)

(define-read-only (get-next-payment-amount (subscription-id uint))
    (match (map-get? subscriptions subscription-id)
        subscription
        (ok (get amount subscription))
        (err err-not-found)
    )
)

(define-read-only (get-platform-fee)
    (ok (var-get platform-fee-percentage))
)

;; Public Functions
(define-public (create-subscription 
    (provider principal)
    (amount uint)
    (interval uint)
    (metadata (string-ascii 256))
)
    (let
        (
            (subscription-id (+ (var-get subscription-nonce) u1))
            (current-block block-height)
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (> interval u0) err-invalid-interval)
        (asserts! (not (is-eq tx-sender provider)) err-unauthorized)
        
        ;; Store subscription
        (map-set subscriptions subscription-id {
            subscriber: tx-sender,
            provider: provider,
            amount: amount,
            interval: interval,
            start-block: current-block,
            last-payment-block: u0,
            next-payment-block: (+ current-block interval),
            is-active: true,
            total-payments: u0,
            metadata: metadata
        })
        
        ;; Update user subscriptions list
        (map-set user-subscriptions tx-sender
            (add-to-list subscription-id 
                (default-to (list) (map-get? user-subscriptions tx-sender))
            )
        )
        
        ;; Update provider subscriptions list
        (map-set provider-subscriptions provider
            (add-to-list subscription-id 
                (default-to (list) (map-get? provider-subscriptions provider))
            )
        )
        
        ;; Increment nonce
        (var-set subscription-nonce subscription-id)
        
        (ok subscription-id)
    )
)

(define-public (process-payment (subscription-id uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions subscription-id) err-not-found))
            (subscriber (get subscriber subscription))
            (provider (get provider subscription))
            (amount (get amount subscription))
            (fee (calculate-platform-fee amount))
            (provider-amount (- amount fee))
            (payment-index (+ (get total-payments subscription) u1))
        )
        (asserts! (get is-active subscription) err-subscription-inactive)
        (asserts! (>= block-height (get next-payment-block subscription)) err-not-due)
        
        ;; Transfer payment from subscriber to provider
        (try! (stx-transfer? provider-amount subscriber provider))
        
        ;; Transfer platform fee to contract owner
        (try! (stx-transfer? fee subscriber contract-owner))
        
        ;; Record payment
        (map-set subscription-payments 
            {subscription-id: subscription-id, payment-index: payment-index}
            {
                amount: amount,
                block-height: block-height,
                timestamp: block-height
            }
        )
        
        ;; Update subscription
        (map-set subscriptions subscription-id
            (merge subscription {
                last-payment-block: block-height,
                next-payment-block: (+ block-height (get interval subscription)),
                total-payments: payment-index
            })
        )
        
        (ok {payment-index: payment-index, amount: amount, fee: fee})
    )
)

(define-public (cancel-subscription (subscription-id uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions subscription-id) err-not-found))
        )
        (asserts! (or 
            (is-eq tx-sender (get subscriber subscription))
            (is-eq tx-sender (get provider subscription))
        ) err-unauthorized)
        (asserts! (get is-active subscription) err-already-cancelled)
        
        (map-set subscriptions subscription-id
            (merge subscription {is-active: false})
        )
        
        (ok true)
    )
)

(define-public (reactivate-subscription (subscription-id uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions subscription-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get subscriber subscription)) err-unauthorized)
        (asserts! (not (get is-active subscription)) err-already-exists)
        
        (map-set subscriptions subscription-id
            (merge subscription {
                is-active: true,
                next-payment-block: (+ block-height (get interval subscription))
            })
        )
        
        (ok true)
    )
)

(define-public (update-subscription-amount (subscription-id uint) (new-amount uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions subscription-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get provider subscription)) err-unauthorized)
        (asserts! (> new-amount u0) err-invalid-amount)
        
        (map-set subscriptions subscription-id
            (merge subscription {amount: new-amount})
        )
        
        (ok true)
    )
)

;; Admin Functions
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
        (var-set platform-fee-percentage new-fee)
        (ok true)
    )
)

;; Batch payment processing
(define-public (process-multiple-payments (subscription-ids (list 10 uint)))
    (ok (map process-payment subscription-ids))
)