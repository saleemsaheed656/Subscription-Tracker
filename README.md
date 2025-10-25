# Subscription Tracker Smart Contract

A robust Clarity smart contract for managing recurring blockchain-based subscriptions on the Stacks blockchain.

## Overview

The Subscription Tracker enables decentralized subscription management where subscribers can create recurring payment agreements with service providers. Payments are processed automatically based on block intervals, with built-in platform fee collection.

## Features

### Core Capabilities
- **Create Subscriptions**: Set up recurring payments with custom amounts and intervals
- **Automated Processing**: Block-based payment scheduling and execution
- **Flexible Management**: Cancel, reactivate, or update subscriptions
- **Payment History**: Complete tracking of all transactions
- **Multi-Party Support**: Users can manage multiple subscriptions as both subscriber and provider

### Security Features
- Owner-only administrative controls
- Authorization checks on all sensitive operations
- Input validation for amounts and intervals
- Active status verification before payments
- Safe STX transfer handling

## Key Functions

### Public Functions

#### `create-subscription`
```clarity
(create-subscription (provider principal) (amount uint) (interval uint) (metadata (string-ascii 256)))
```
Creates a new subscription. Returns subscription ID.
- **provider**: The service provider's principal
- **amount**: Payment amount in microSTX
- **interval**: Payment interval in blocks (~10 min per block)
- **metadata**: Description or reference data

#### `process-payment`
```clarity
(process-payment (subscription-id uint))
```
Processes a due payment for an active subscription. Can be called by anyone when payment is due.
- Transfers payment to provider
- Deducts platform fee
- Updates payment schedule

#### `cancel-subscription`
```clarity
(cancel-subscription (subscription-id uint))
```
Cancels an active subscription. Can be called by subscriber or provider.

#### `reactivate-subscription`
```clarity
(reactivate-subscription (subscription-id uint))
```
Reactivates a cancelled subscription. Only callable by subscriber.

#### `update-subscription-amount`
```clarity
(update-subscription-amount (subscription-id uint) (new-amount uint))
```
Updates subscription payment amount. Only callable by provider.

#### `process-multiple-payments`
```clarity
(process-multiple-payments (subscription-ids (list 10 uint)))
```
Batch processes up to 10 subscription payments in one transaction.

### Read-Only Functions

- `get-subscription`: Retrieve subscription details
- `get-user-subscriptions`: List all subscriptions for a user
- `get-provider-subscriptions`: List all subscriptions for a provider
- `get-payment-details`: Get specific payment information
- `is-payment-due`: Check if payment is currently due
- `get-next-payment-amount`: View upcoming payment amount
- `get-platform-fee`: Current platform fee percentage

### Admin Functions

#### `set-platform-fee`
```clarity
(set-platform-fee (new-fee uint))
```
Updates platform fee (owner only). Maximum 10% (1000 basis points).

## Data Structures

### Subscription Object
```clarity
{
    subscriber: principal,          // User making payments
    provider: principal,            // Service provider
    amount: uint,                   // Payment amount in microSTX
    interval: uint,                 // Blocks between payments
    start-block: uint,              // Creation block
    last-payment-block: uint,       // Last successful payment
    next-payment-block: uint,       // When next payment is due
    is-active: bool,                // Active status
    total-payments: uint,           // Number of payments made
    metadata: (string-ascii 256)    // Additional information
}
```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-owner-only | Operation requires contract owner |
| u101 | err-not-found | Subscription doesn't exist |
| u102 | err-unauthorized | Caller lacks permission |
| u103 | err-already-exists | Resource already exists |
| u104 | err-invalid-amount | Invalid payment amount |
| u105 | err-invalid-interval | Invalid time interval |
| u106 | err-subscription-inactive | Subscription not active |
| u107 | err-payment-failed | Payment transfer failed |
| u108 | err-not-due | Payment not yet due |
| u109 | err-already-cancelled | Already cancelled |

## Usage Examples

### Creating a Monthly Subscription
```clarity
;; Create subscription for 100 STX every ~30 days (4320 blocks)
(contract-call? .subscription-tracker create-subscription 
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
    u100000000  ;; 100 STX in microSTX
    u4320       ;; ~30 days in blocks
    "Premium Service Plan"
)
```

### Processing Payment
```clarity
;; Anyone can trigger payment when due
(contract-call? .subscription-tracker process-payment u1)
```

### Cancelling Subscription
```clarity
;; Subscriber or provider can cancel
(contract-call? .subscription-tracker cancel-subscription u1)
```

## Platform Economics

- **Default Fee**: 2.5% (250 basis points)
- **Fee Distribution**: Automatically deducted and sent to contract owner
- **Provider Receives**: Payment amount minus platform fee
- **Adjustable**: Owner can modify fee (max 10%)

## Block Time Reference

Stacks blocks are approximately 10 minutes each:
- **1 hour**: ~6 blocks
- **1 day**: ~144 blocks
- **1 week**: ~1,008 blocks
- **1 month**: ~4,320 blocks
- **1 year**: ~52,560 blocks

## Deployment Notes

1. Contract owner is set to deployer's address
2. Initial platform fee: 2.5%
3. Maximum 50 subscriptions tracked per user/provider
4. Batch processing limited to 10 subscriptions per call
5. All amounts in microSTX (1 STX = 1,000,000 microSTX)

## Security Considerations

- Always verify subscription details before creation
- Ensure sufficient STX balance before payment due dates
- Providers should notify subscribers before amount updates
- Use metadata field for external reference tracking
- Monitor payment schedules to avoid failed transactions
