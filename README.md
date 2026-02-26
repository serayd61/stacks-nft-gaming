# Stacks NFT Gaming

An on-chain NFT gaming platform built on the Stacks blockchain using Clarity smart contracts. Players can mint unique characters, battle other players, open loot boxes, trade items on a marketplace, and compete on seasonal leaderboards.

## Architecture

The project consists of 5 interconnected smart contracts:

### game-nft

SIP-009 compliant NFT contract for gaming characters. Each character has four core attributes (strength, defense, speed, luck) generated semi-randomly at mint time. Players can level up characters (up to level 50) by paying STX, earning upgrade points to boost individual attributes.

### battle-arena

PvP battle system where players wager STX on the outcome. Create open or targeted challenges, accept challenges by putting up a matching wager, and resolve battles. Battle resolution uses character attribute totals combined with block-height-based randomness. A 5% platform fee is taken from the prize pool. Win/loss stats are tracked per player.

### loot-box

Loot box system with four price tiers (Bronze 2 STX, Silver 5 STX, Gold 10 STX, Diamond 25 STX). When opened, boxes produce loot with rarity determined by block-height randomness: common (60%), rare (25%), epic (10%), legendary (5%). Higher tiers and rarities yield bigger attribute bonuses and STX rewards.

### marketplace-gaming

Gaming-specific NFT marketplace. List characters for sale with category tags, buy listed items (3% platform fee), or create direct trade offers (NFT-for-NFT with optional STX sweetener). Listings expire after approximately 30 days.

### leaderboard

On-chain seasonal leaderboard tracking wins, losses, points, current streak, and best streak per player per season. Seasons last approximately 30 days. The top player each season can claim a reward from the contract's balance. Season history is preserved on-chain.

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js 18+

### Setup

```bash
cd stacks-nft-gaming
clarinet check
npm install
npm test
```

### Running Locally

```bash
clarinet console
```

Then interact with the contracts:

```clarity
;; Mint a character
(contract-call? .game-nft mint-character "Warrior")

;; Level up
(contract-call? .game-nft level-up u1)

;; Buy a loot box (tier 1 = bronze)
(contract-call? .loot-box buy-loot-box u1)

;; Open the loot box
(contract-call? .loot-box open-loot-box u1)

;; Create a battle challenge with 5 STX wager
(contract-call? .battle-arena create-challenge u1 u5000000 none)
```

## Contract Addresses

Contracts are designed for deployment on Stacks mainnet/testnet. Update `settings/Mainnet.toml` and `settings/Testnet.toml` with your deployer address before deploying.

## Game Flow

1. **Mint** a character NFT with randomized base attributes
2. **Level up** your character by spending STX to earn upgrade points
3. **Upgrade** specific attributes (strength, defense, speed, luck)
4. **Buy loot boxes** for a chance at bonus stats and STX rewards
5. **Challenge** other players to PvP battles with STX wagers
6. **Trade** items on the marketplace or create direct trade offers
7. **Climb** the seasonal leaderboard and claim top-player rewards

## License

MIT
