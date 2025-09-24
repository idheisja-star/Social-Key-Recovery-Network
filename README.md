# Social Key Recovery Network

A decentralized social recovery system for wallet and account access with privacy-preserving guardian networks built on the Stacks blockchain.

## Overview

The Social Key Recovery Network provides a robust, privacy-preserving solution for recovering access to digital wallets and accounts through a decentralized network of trusted guardians. This system eliminates single points of failure while maintaining user privacy and security.

## Architecture

### Core Components

1. **Guardian Selection Protocol** - Privacy-preserving guardian selection and verification system
2. **Threshold Recovery Mechanism** - Multi-signature recovery requiring threshold guardian approval
3. **Identity Verification Layers** - Multi-layer identity verification without exposing personal information

## Features

### 🔐 Privacy-Preserving Guardian Selection
- Zero-knowledge proof based guardian verification
- Anonymous guardian selection without revealing identities
- Cryptographic commitment schemes for guardian enrollment

### 🎯 Threshold Recovery System
- Configurable threshold requirements (e.g., 3-of-5, 5-of-7)
- Multi-signature recovery process
- Time-locked recovery mechanisms for added security

### 🛡️ Identity Verification
- Multi-layer verification without exposing personal data
- Guardian attestation without revealing guardian identities
- Secure communication channels between parties

## Smart Contracts

### 1. Guardian Selection Protocol (`guardian-selection-protocol.clar`)

Manages the selection, verification, and enrollment of guardians in the recovery network.

**Key Functions:**
- Guardian enrollment and verification
- Privacy-preserving guardian discovery
- Guardian reputation and reliability tracking
- Cryptographic commitment management

### 2. Threshold Recovery Mechanism (`threshold-recovery-mechanism.clar`)

Implements the core recovery logic with configurable threshold requirements.

**Key Functions:**
- Recovery request initiation
- Guardian signature collection and verification
- Threshold validation and enforcement
- Time-locked recovery execution
- Emergency recovery procedures

## Security Model

### Trust Assumptions
- Guardians act in good faith majority of the time
- Threshold parameters are appropriately configured
- Cryptographic primitives remain secure
- Network participants follow protocol rules

### Attack Resistance
- **Collusion Resistance**: Threshold mechanisms prevent guardian collusion below threshold
- **Privacy Protection**: Zero-knowledge proofs protect sensitive information
- **Sybil Resistance**: Guardian verification prevents fake identity creation
- **Front-running Protection**: Time-locks and commitments prevent recovery manipulation

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm for testing
- Stacks wallet for deployment

### Installation

```bash
git clone https://github.com/idheisja-star/Social-Key-Recovery-Network.git
cd Social-Key-Recovery-Network
clarinet check
```

### Testing

```bash
npm test
```

### Deployment

```bash
clarinet deploy --testnet
```

## Usage

### Setting Up Recovery

1. **Enroll Guardians**: Select trusted individuals or services as guardians
2. **Configure Threshold**: Set the minimum number of guardian approvals required
3. **Deploy Recovery Configuration**: Initialize your recovery parameters on-chain

### Executing Recovery

1. **Initiate Recovery**: Submit a recovery request with your identity proof
2. **Guardian Verification**: Guardians verify the recovery request independently
3. **Threshold Confirmation**: Once threshold is met, recovery is executed
4. **Access Restoration**: Regain access to your account or wallet

## Configuration

### Guardian Selection Parameters
- `MIN_GUARDIANS`: Minimum number of guardians required
- `MAX_GUARDIANS`: Maximum number of guardians allowed
- `REPUTATION_THRESHOLD`: Minimum reputation score for guardian eligibility

### Recovery Parameters
- `THRESHOLD_RATIO`: Fraction of guardians required for approval
- `RECOVERY_DELAY`: Time delay before recovery execution
- `CHALLENGE_PERIOD`: Window for recovery dispute resolution

## Security Considerations

### Best Practices
- Choose diverse, independent guardians
- Regularly update guardian sets
- Use strong cryptographic parameters
- Monitor recovery network health

### Risk Mitigation
- Implement emergency recovery procedures
- Use graduated recovery thresholds
- Employ social verification mechanisms
- Maintain guardian communication channels

## Roadmap

- [ ] Enhanced privacy features with advanced zero-knowledge proofs
- [ ] Cross-chain recovery support
- [ ] Mobile guardian applications
- [ ] Decentralized guardian marketplace
- [ ] Integration with hardware security modules

## Contributing

We welcome contributions! Please read our [contributing guidelines](CONTRIBUTING.md) and submit pull requests for any improvements.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Contact

- GitHub: [@idheisja-star](https://github.com/idheisja-star)
- Project Repository: [Social-Key-Recovery-Network](https://github.com/idheisja-star/Social-Key-Recovery-Network)

## Acknowledgments

- Stacks Foundation for blockchain infrastructure
- Clarity language developers
- Open source cryptography community
- Beta testers and early adopters

---

**Disclaimer**: This software is experimental and should be thoroughly tested before use in production environments. Users are responsible for their own security practices and risk management.