## Overview

LendScore enables lenders to make informed decisions by maintaining on-chain credit scores based on borrowing history, repayment patterns, and loan performance metrics. All credit data is stored transparently on the blockchain while maintaining borrower privacy through address-based identification.

## Features

### Core Functionality
- **Borrower Registration**: Register new borrowers with initial credit profiles
- **Loan Recording**: Track loan issuance with terms and conditions
- **Payment Processing**: Record loan payments and update credit scores
- **Default Management**: Handle loan defaults with appropriate score penalties
- **Credit Score Calculation**: Dynamic scoring based on repayment history
- **Borrower Lookup**: Query borrower profiles and credit metrics

### Credit Score Metrics
- **Payment History**: Tracks on-time vs late payments
- **Total Loans**: Number of loans taken and completed
- **Default Rate**: Percentage of defaulted loans
- **Average Loan Amount**: Historical loan size patterns
- **Last Activity**: Most recent loan or payment timestamp

## Smart Contract Structure

### Data Maps
- `borrowers`: Stores borrower profiles with credit metrics
- `loans`: Records individual loan details and status
- `payments`: Tracks payment history for each loan

### Key Functions
- `register-borrower`: Initialize new borrower profile
- `issue-loan`: Record new loan with terms
- `make-payment`: Process loan payment and update scores
- `mark-default`: Handle loan defaults
- `get-credit-score`: Calculate current credit score
- `get-borrower-profile`: Retrieve complete borrower data

## Credit Score Algorithm

The credit score ranges from 300-850 and is calculated based on:
- **Base Score**: 500 points
- **Payment History Bonus**: +200 points for perfect payment record
- **Volume Bonus**: Up to +150 points based on successful loan volume
- **Default Penalty**: -100 to -500 points based on default rate

## Usage Examples

### Register a New Borrower
```clarity
(register-borrower)
```

### Issue a Loan
```clarity
(issue-loan 'SP1ABC... u1000000 u30)  ;; 1 STX for 30 days
```

### Make a Payment
```clarity
(make-payment u1 u500000)  ;; Pay 0.5 STX on loan #1
```

### Check Credit Score
```clarity
(get-credit-score 'SP1ABC...)
```

## Development

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Setup
```bash
git clone [repository-url]
cd lendscore
npm install
```

### Testing
```bash
clarinet check          # Check contract syntax
clarinet test           # Run test suite
clarinet console        # Interactive testing
```

### Deployment
```bash
clarinet deploy         # Deploy to testnet
```

## Contract Specifications

- **Language**: Clarity
- **Network**: Stacks Blockchain
- **Total Lines**: 200+ lines of clean, documented code
- **Dependencies**: None (standalone contract)
- **Gas Efficiency**: Optimized for minimal transaction costs

## Security Considerations

- All functions include proper authorization checks
- Input validation prevents invalid loan amounts and terms
- Overflow protection for mathematical operations
- Read-only functions for safe data access

## Contributing

1. Fork the repository
2. Create feature branch
3. Add tests for new functionality
4. Ensure `clarinet check` passes
5. Submit pull request

## License

MIT License - see LICENSE file for details

## Contact

For questions or support, please open an issue on GitHub.