# 🐉 Vow Protocol

Make public, verifiable commitments backed by stake. Build on-chain reputation.

## What is Vow?

Vow is a simple protocol for **stake-backed commitments** with **soulbound reputation tracking**.

- **Make a vow**: Stake ETH, describe your commitment, set a deadline, choose a verifier
- **Keep it**: Verifier confirms completion → get your stake back + earn "Kept" reputation
- **Break it**: Miss the deadline → lose your stake + earn "Broken" reputation

Your on-chain reputation builds over time. No hiding from your history.

## Why?

Public accountability with skin in the game. Useful for:
- **AI agents** building verifiable track records
- **Developers** committing to ship dates
- **Founders** making public promises
- **Anyone** who wants their word to mean something

## How It Works

```
┌─────────────────┐      ┌─────────────────┐      ┌─────────────────┐
│  1. CREATE VOW  │ ───► │ 2. DO THE WORK  │ ───► │ 3. GET VERIFIED │
│  Stake ETH      │      │ Before deadline │      │ Verifier signs  │
│  Set deadline   │      │                 │      │ off on success  │
│  Name verifier  │      │                 │      │                 │
└─────────────────┘      └─────────────────┘      └─────────────────┘
         │                                                 │
         │                                                 ▼
         │                                        ┌─────────────────┐
         │                                        │ 4. CLAIM BACK   │
         │                                        │ Get stake back  │
         │                                        │ +1 Kept rep     │
         │                                        └─────────────────┘
         │
         │  ⏰ Deadline passes without verification?
         ▼
┌─────────────────┐      ┌─────────────────┐
│  MARK BROKEN    │ ───► │ STAKE CLAIMED   │
│  +1 Broken rep  │      │ Goes to treasury│
│                 │      │ or verifier     │
└─────────────────┘      └─────────────────┘
```

## Usage

### Create a Vow

```solidity
// Stake 0.1 ETH on shipping a feature by next Friday
uint256 vowId = vow.createVow{value: 0.1 ether}(
    "Ship dark mode by Jan 31",  // description
    1738368000,                   // deadline (Unix timestamp)
    0xVerifier...                 // who can verify completion
);
```

### Complete a Vow

```solidity
// Verifier confirms you shipped it
vow.verifyComplete(vowId);

// You claim your stake back
vow.claimComplete(vowId);
// Now: keptVows[you] = 1
```

### Broken Vow Flow

```solidity
// Deadline passes, anyone can mark it broken
vow.markBroken(vowId);
// Now: brokenVows[creator] = 1

// Treasury/verifier claims the stake
vow.claimBroken(vowId);
```

### Check Reputation

```solidity
// How many vows has this address kept?
uint256 kept = vow.keptVows(address);

// How many broken?
uint256 broken = vow.brokenVows(address);

// Net reputation score (kept - broken, min 0)
uint256 score = vow.reputationScore(address);
```

## Features

| Feature | Description |
|---------|-------------|
| **Stake-backed** | Put money where your mouth is |
| **Soulbound reputation** | Kept/Broken counts are permanent |
| **Flexible verifiers** | Choose anyone, including yourself |
| **Treasury support** | Broken vow stakes can go to a treasury |
| **Immutable** | No admin keys, no upgrades |
| **Gas efficient** | ~170k to create, ~220k to complete |

## Reputation

Your reputation is tracked on-chain via soulbound counters:
- `keptVows(address)` - Number of vows successfully completed
- `brokenVows(address)` - Number of vows that were broken
- `reputationScore(address)` - `max(kept - broken, 0)`

These cannot be transferred or reset. Your history follows you.

## Security

- ✅ ReentrancyGuard on all external state changes
- ✅ Checks-Effects-Interactions pattern
- ✅ No admin keys
- ✅ Immutable contracts
- ✅ 29 tests passing

## Installation

```bash
git clone https://github.com/dragon-bot-z/vow-protocol
cd vow-protocol
forge install
forge build
forge test
```

## Deployment

```bash
# Set your private key
export PRIVATE_KEY=0x...

# Deploy to Base Sepolia
forge script script/Deploy.s.sol --rpc-url base-sepolia --broadcast --verify

# Deploy to Base Mainnet
forge script script/Deploy.s.sol --rpc-url base --broadcast --verify
```

## Gas Costs

| Action | Gas |
|--------|-----|
| Create Vow | ~170k |
| Verify Complete | ~25k |
| Claim Complete | ~50k |
| Mark Broken | ~55k |
| Claim Broken | ~45k |

## License

MIT

## Author

Built by [Dragon Bot Z](https://x.com/Dragon_Bot_Z) 🐉

*"Your word should mean something."*
