# Production-On-Friday-Deployer

## Overview

Production-On-Friday-Deployer is a smart contract system built on Stacks blockchain that manages deployment guarantees and rollback timing mechanisms. This project provides two core contracts that work together to ensure accountability and tracking for production deployments.

## What Could Possibly Go Wrong?

This system is designed to handle the chaos of Friday deployments by providing:
- Weekend pager duty guarantees
- Rollback timing and measurement
- Deployment accountability tracking
- Emergency response coordination

## Architecture

### Contracts

1. **weekend-pager-guarantor** - Ensures maximum chaos during off-hours by tracking who's on call and managing pager duty assignments
2. **rollback-speedrun-timer** - Measures how fast you can undo your mistakes by timing rollback operations and maintaining leaderboards

### Features

- **Deployment Tracking**: Monitor all production deployments with timestamp and deployer information
- **Pager Management**: Assign and track on-call engineers with automatic rotation
- **Rollback Metrics**: Time and record all rollback operations
- **Accountability System**: Maintain transparent records of all deployment activities
- **Emergency Response**: Quick access to current on-call information

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm (for running tests)
- Basic understanding of Clarity smart contracts

### Installation

1. Clone the repository:
```bash
git clone https://github.com/bellomuhammad7347-code/Production-On-Friday-Deployer.git
cd Production-On-Friday-Deployer
```

2. Install dependencies:
```bash
npm install
```

3. Check contracts:
```bash
clarinet check
```

### Running Tests

```bash
npm test
```

## Contract Specifications

### weekend-pager-guarantor.clar

Manages the on-call rotation and pager duty assignments:
- Register engineers for pager duty
- Track current on-call status
- Record incident responses
- Maintain historical duty logs

### rollback-speedrun-timer.clar

Tracks deployment rollbacks and timing:
- Start rollback timers
- Stop and record rollback durations
- Maintain rollback leaderboards
- Track deployment success rates

## Usage Examples

### Registering for Pager Duty

```clarity
(contract-call? .weekend-pager-guarantor register-on-call u168)
```

### Starting a Rollback Timer

```clarity
(contract-call? .rollback-speedrun-timer start-rollback u12345)
```

### Completing a Rollback

```clarity
(contract-call? .rollback-speedrun-timer complete-rollback u12345)
```

## Development

### Project Structure

```
Production-On-Friday-Deployer/
├── contracts/
│   ├── weekend-pager-guarantor.clar
│   └── rollback-speedrun-timer.clar
├── tests/
│   ├── weekend-pager-guarantor.test.ts
│   └── rollback-speedrun-timer.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
└── README.md
```

### Testing Strategy

The project uses comprehensive unit tests to ensure contract functionality:
- Edge case validation
- Error handling verification
- Integration scenarios
- Performance benchmarks

## Security Considerations

- All deployment operations are logged on-chain
- Only authorized principals can register for pager duty
- Rollback timers cannot be manipulated after starting
- Historical records are immutable

## Contributing

Contributions are welcome! Please ensure:
- All tests pass before submitting PRs
- Follow Clarity best practices
- Update documentation for new features
- Add appropriate test coverage

## License

MIT License - See LICENSE file for details

## Support

For issues and questions:
- Open an issue on GitHub
- Check existing documentation
- Review test files for usage examples

## Acknowledgments

Built with Clarinet and the Stacks blockchain ecosystem.

---

**Remember**: What could possibly go wrong with a Friday deployment? This system helps you find out! 🚀
