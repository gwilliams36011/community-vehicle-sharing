# Community Vehicle Sharing

## Overview

The Community Vehicle Sharing platform is a cooperative blockchain-based system that reduces individual car ownership needs through shared fleet management, usage coordination, and fair cost distribution. This decentralized approach enables communities to efficiently share transportation resources while maintaining accountability and fair usage.

## Description

Cooperative vehicle sharing program reducing individual car ownership needs through three core smart contracts that work together to create a sustainable transportation sharing ecosystem for local communities.

## System Architecture

### Core Contracts

#### 1. Fleet Management (`fleet-management`)
- **Purpose**: Manage shared vehicle fleet including maintenance and availability
- **Key Features**:
  - Register and manage community vehicles in shared fleet
  - Track vehicle maintenance schedules and service history
  - Monitor vehicle availability and usage statistics
  - Coordinate vehicle insurance and registration requirements

#### 2. Usage Coordination (`usage-coordination`)  
- **Purpose**: Coordinate vehicle reservations and usage scheduling
- **Key Features**:
  - Real-time vehicle reservation system
  - Usage scheduling and conflict resolution
  - Member access control and verification
  - Trip tracking and mileage monitoring

#### 3. Cost Distribution (`cost-distribution`)
- **Purpose**: Fair distribution of vehicle costs including insurance and maintenance
- **Key Features**:
  - Calculate fair cost sharing based on usage
  - Distribute maintenance and insurance costs
  - Handle fuel and operational expense sharing
  - Generate transparent billing and payment tracking

## Key Benefits

- **Reduced Ownership Costs**: Share vehicle expenses across community members
- **Environmental Impact**: Reduce overall vehicle fleet size and emissions
- **Convenient Access**: 24/7 access to shared vehicles when needed
- **Fair Cost Sharing**: Usage-based cost distribution ensures fairness
- **Community Building**: Collaborative approach to transportation needs

## Technical Stack

- **Blockchain**: Stacks Blockchain
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet testing framework

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation
```bash
git clone https://github.com/gwilliams36011/community-vehicle-sharing.git
cd community-vehicle-sharing
clarinet check
```

### Testing
```bash
clarinet test
```

## Contract Deployment

The contracts are designed to be deployed on the Stacks blockchain and can be tested locally using Clarinet's development environment.

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests to ensure everything works
5. Submit a pull request

## License

This project is open source and available under the MIT License.

## Support

For questions or support, please open an issue in this repository.

## Impact Goals

- Reduce individual car ownership by 70% among participating community members
- Create sustainable shared transportation model for local communities
- Provide cost-effective vehicle access for all economic levels
- Foster community collaboration and resource sharing