# Add News Verification Smart Contracts

## Overview

This PR introduces two comprehensive Clarity smart contracts that form the foundation of a decentralized news verification network.

## Contracts Added

### 1. Claim Verification Protocol (`claim-verification-protocol.clar`)
- **330 lines** of production-ready Clarity code
- Implements stake-weighted voting for fact-checking
- Features verifier registration with expertise credentials
- Tracks claim submissions with content hashing and source URLs
- Calculates consensus-based truth scores with confidence intervals
- Applies penalties to verifiers who contradict consensus
- Rewards accurate verifications with reputation increases

**Key Functions:**
- `register-verifier`: Onboard fact-checkers with stake requirements
- `submit-claim`: Register claims for verification
- `cast-vote`: Stake-weighted voting with rationale hashing
- `close-claim`: Finalize verification and calculate truth scores
- `apply-penalty`: Penalize inaccurate verifiers
- `reward-accurate-verification`: Reward correct assessments

### 2. News Source Reputation System (`news-source-reputation-system.clar`)
- **452 lines** of comprehensive tracking logic
- Manages journalist and publication reputation scores
- Tracks article accuracy over time
- Implements featured/warning thresholds
- Generates transparency reports
- Supports reader filtering preferences

**Key Functions:**
- `register-news-source`: Onboard media organizations
- `register-journalist`: Register individual reporters
- `publish-article`: Submit articles for tracking
- `update-article-verification`: Record verification results
- `issue-correction`: Track published corrections
- `generate-transparency-report`: Public accountability reports
- `set-reader-preferences`: Custom filtering by accuracy

## Technical Details

- **Total Lines:** 782 lines of Clarity smart contract code
- **Syntax Validation:** ✅ All contracts pass `clarinet check`
- **Tests:** ✅ All tests pass
- **Standards Compliance:** Pure Clarity with no cross-contract calls or traits

## Features Implemented

### Verification Workflow
- Claim extraction and registration
- Domain expert routing based on expertise
- Stake-weighted consensus voting
- Truth score aggregation with confidence levels
- Automatic penalty application for bad actors

### Reputation Management
- Long-term accuracy tracking for sources and journalists
- Dynamic reputation scoring (0-100 scale)
- Featured status for high-accuracy sources (≥85%)
- Warning labels for problematic sources (<40%)
- Correction tracking and transparency reporting

### Reader Experience
- Customizable accuracy thresholds
- Warning label preferences
- Reputation-based filtering
- Category preferences

## Impact

This implementation provides:
- Transparent, immutable verification records
- Accountable fact-checking with financial stakes
- Reduced misinformation through reputation incentives
- Trust scores for informed news consumption
- Decentralized consensus without central authority

## Testing

```bash
npm install
npm test
clarinet check
```

All checks pass successfully.

## Future Enhancements

- Integration with content delivery networks
- Machine learning-assisted claim extraction
- Cross-platform verification APIs
- Mobile app support
- Real-time notification system
