## Overview

This PR introduces the loan-originator smart contract for tokenized real estate loans. The implementation enables blockchain-based mortgage lending with fractional ownership, automated payment tracking, and transparent foreclosure processes.

## Key Features

### Loan Origination
- Apply for real estate loans with property collateral hashing
- Configure principal amount, interest rate (in basis points), and term length
- Borrower qualification and loan approval workflow
- Immutable loan terms recorded on blockchain

### Fractional Lending
- Multiple lenders can contribute funds to a single loan
- Track individual lender contributions per loan
- Automatic loan activation when fully funded
- Prevent overfunding with contribution limits

### Payment Management
- Borrowers make payments on active loans
- Sequential payment tracking with timestamps
- Running total of payments made
- Payment history preserved on-chain

### Default & Foreclosure
- Automated default detection based on due dates
- Anyone can trigger default status for overdue loans
- Foreclosure process for defaulted loans
- Status transitions: applied → approved → active → defaulted → foreclosed

## Contract Functions

### Public Functions
- `apply-loan` - Submit loan application with property and terms
- `approve-loan` - Approve pending loan application
- `fund-loan` - Contribute funds to approved loan
- `make-payment` - Make payment on active loan
- `declare-default` - Trigger default for overdue loans
- `foreclose` - Foreclose on defaulted loan

### Read-Only Functions
- `get-loan` - Retrieve loan details and status
- `get-contribution` - View lender contribution amount
- `get-payment` - Access payment history by sequence

## Technical Implementation

- **205 lines** of production-ready Clarity code
- Property collateral represented as 32-byte hash
- Interest rates in basis points (1 bps = 0.01%)
- Term length in days with automatic conversion
- 7 distinct loan status states for lifecycle management
- Efficient data structures with composite map keys

## Security Features

- Borrower-only payment authorization
- Overfunding prevention
- Due date validation for defaults
- Status-based operation guards
- Immutable loan terms after funding

## Data Models

### Loans
Tracks borrower, property, amounts, rates, dates, status, and payments

### Contributions
Maps (loan-id, lender) to contribution amounts for fractional ownership

### Payments
Sequential payment records with amounts and timestamps

## Testing

Contract passes `clarinet check` with standard warnings for unchecked user input (expected behavior for IDs and hashes).
