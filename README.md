# AllianceDAO

Strategic partnership coordination with time-locked voting and competing proposal arbitration mechanics.

AllianceDAO is a Clarity smart contract deployed on the Stacks blockchain that enables on-chain governance for strategic alliance management. It provides a complete lifecycle for partnership proposals, including weighted voting, configurable time locks, competing proposal detection, arbitrator-mediated conflict resolution, and on-chain partnership recording.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Proposal Lifecycle](#proposal-lifecycle)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**Role-Based Access Control**
Three distinct roles govern the system. Admins manage membership and configuration. Partners submit and vote on proposals. Arbitrators resolve conflicts between competing proposals.

**Weighted Voting**
Each member carries an integer voting weight (1-100 or higher). All vote tallies are weight-adjusted, so partners with greater stake in the alliance exert proportionally greater influence over outcomes.

**Time-Locked Execution**
Proposals that pass the voting stage enter a mandatory time-lock period before they can be executed. This provides a window for review or cancellation before on-chain actions become final.

**Competing Proposal Arbitration**
When two proposals conflict, an admin may flag them as competing. Both proposals are placed in a shared voting window and, once that window closes, an arbitrator resolves the conflict by selecting the dominant proposal based on accumulated yes-vote weight. The losing proposal is rejected automatically.

**Quorum and Pass Thresholds**
A proposal requires at least 30% of total voting weight to have participated (quorum) and greater than 50% of non-abstain votes to be YES (pass threshold) before it can advance.

**On-Chain Partnership Registry**
Successfully executed proposals record a formal partnership entry between the proposer and a designated partner principal, including terms and establishment block height.

**Proposal Cancellation**
Proposers may cancel their own proposals while they are still in active or pending state. Admins may cancel any proposal.

**DAO Lifecycle Control**
The contract admin can halt new proposal submissions by deactivating the DAO, which is useful during upgrades or governance crises.

---

## Technical Specifications

| Property              | Value                                      |
|-----------------------|--------------------------------------------|
| Blockchain            | Stacks                                     |
| Language              | Clarity 3                                  |
| Epoch                 | Latest                                     |
| Contract Name         | AllianceDAO                                |
| Contract File         | `AllianceDAO_contract/contracts/AllianceDAO.clar` |
| Testing Framework     | Vitest + Clarinet JS SDK                   |
| Clarinet SDK Version  | ^3.6.0                                     |

### Timing Constants (in Stacks blocks, ~10 seconds each)

| Constant              | Blocks | Approximate Duration     |
|-----------------------|--------|--------------------------|
| `VOTING-DURATION`     | 144    | ~24 hours                |
| `TIMELOCK-DURATION`   | 72     | ~12 hours                |
| `ARBITRATION-WINDOW`  | 72     | ~12 hours                |
| `EXECUTION-DELAY`     | 144    | ~24 hours after timelock |

### Governance Thresholds

| Threshold             | Value | Description                                              |
|-----------------------|-------|----------------------------------------------------------|
| `QUORUM-THRESHOLD`    | 30%   | Minimum share of total voting weight that must participate |
| `PASS-THRESHOLD`      | 51%   | Minimum YES share of non-abstain votes for a proposal to pass |
| `COMPETING-THRESHOLD` | 10%   | Percentage gap that may trigger a competing-state review  |

### Proposal States

| State ID | Name          | Description                                         |
|----------|---------------|-----------------------------------------------------|
| 0        | PENDING       | Created but voting not yet open                     |
| 1        | ACTIVE        | Open for voting                                     |
| 2        | TIMELOCKED    | Vote passed; waiting out the time lock              |
| 3        | COMPETING     | Flagged as competing with another proposal          |
| 4        | PASSED        | Passed (intermediate; transitions to TIMELOCKED)    |
| 5        | REJECTED      | Failed quorum, vote, or lost arbitration            |
| 6        | ARBITRATED    | Won arbitration; in execution pipeline              |
| 7        | EXECUTED      | Partnership has been recorded on-chain              |
| 8        | CANCELLED     | Withdrawn by proposer or admin                      |

### Role Constants

| Role ID | Name        |
|---------|-------------|
| 1       | ADMIN       |
| 2       | PARTNER     |
| 3       | ARBITRATOR  |

### Vote Options

| Option ID | Name    |
|-----------|---------|
| 1         | YES     |
| 2         | NO      |
| 3         | ABSTAIN |

### Error Codes

| Code | Constant                      | Description                                      |
|------|-------------------------------|--------------------------------------------------|
| 100  | ERR-NOT-AUTHORIZED            | Caller lacks required role                       |
| 101  | ERR-ALREADY-MEMBER            | Principal is already a member                    |
| 102  | ERR-NOT-MEMBER                | Principal is not an active member                |
| 103  | ERR-PROPOSAL-NOT-FOUND        | No proposal exists for the given ID              |
| 104  | ERR-INVALID-STATE             | Proposal is in the wrong state for this action   |
| 105  | ERR-VOTING-CLOSED             | Voting window has not started or has ended       |
| 106  | ERR-ALREADY-VOTED             | Caller has already cast a vote on this proposal  |
| 107  | ERR-INVALID-VOTE              | Vote option is not YES, NO, or ABSTAIN           |
| 108  | ERR-TIMELOCK-ACTIVE           | Time lock has not yet expired                    |
| 109  | ERR-TIMELOCK-NOT-PASSED       | Time lock period has not been reached            |
| 110  | ERR-NO-COMPETING-PROPOSAL     | Expected a competing proposal link but none found|
| 111  | ERR-COMPETING-ALREADY-SET     | Proposal is already linked to a competitor       |
| 112  | ERR-ARBITRATION-WINDOW-OPEN   | Voting window is still open; arbitration blocked |
| 113  | ERR-SAME-PROPOSAL             | Both proposal IDs are identical                  |
| 114  | ERR-ZERO-WEIGHT               | Voting weight must be greater than zero          |
| 115  | ERR-INVALID-PARAM             | A parameter value is outside acceptable bounds   |
| 116  | ERR-EXECUTION-DELAY           | Execution delay has not yet elapsed              |
| 117  | ERR-ALREADY-ARBITRATOR        | Principal is already registered as arbitrator    |
| 118  | ERR-NOT-ARBITRATOR            | Caller is not a registered arbitrator            |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- Node.js v18 or later
- npm v9 or later

### Install Clarinet

```bash
# macOS (Homebrew)
brew install clarinet

# Using cargo
cargo install clarinet

# Or download the binary from:
# https://github.com/hirosystems/clarinet/releases
```

### Clone and Set Up the Project

```bash
git clone <repository-url>
cd AllianceDAO/AllianceDAO_contract

npm install
```

### Verify the Setup

```bash
clarinet check
```

A successful check produces output confirming that `AllianceDAO.clar` passes static analysis with no errors.

---

## Usage Examples

All examples use the Clarinet console (`clarinet console`) or the Clarinet JS SDK for scripted interaction.

### Open the Clarinet Console

```bash
cd AllianceDAO/AllianceDAO_contract
clarinet console
```

### Add a Partner Member

Only the contract deployer (admin) can add new members.

```clarity
(contract-call? .AllianceDAO add-member
    'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
    u2    ;; ROLE-PARTNER
    u10)  ;; voting weight
```

### Add an Arbitrator

```clarity
(contract-call? .AllianceDAO add-member
    'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
    u3    ;; ROLE-ARBITRATOR
    u5)   ;; voting weight
```

### Submit a Proposal

Any active member may submit a proposal.

```clarity
(contract-call? .AllianceDAO submit-proposal
    "Technology Integration Alliance"
    u"Proposal to integrate shared development infrastructure and co-fund a joint technical roadmap.")
```

The call returns `(ok <proposal-id>)` where `<proposal-id>` is the new proposal's integer identifier.

### Cast a Vote

```clarity
(contract-call? .AllianceDAO cast-vote u1 u1)  ;; proposal-id=1, VOTE-YES
(contract-call? .AllianceDAO cast-vote u1 u2)  ;; proposal-id=1, VOTE-NO
(contract-call? .AllianceDAO cast-vote u1 u3)  ;; proposal-id=1, VOTE-ABSTAIN
```

### Check Voting Status

```clarity
(contract-call? .AllianceDAO is-voting-open u1)
(contract-call? .AllianceDAO get-vote-summary u1)
```

### Finalize a Vote

After the voting window closes and quorum is met, any active member may finalize the vote:

```clarity
(contract-call? .AllianceDAO finalize-vote u1)
```

Returns `(ok true)` if the proposal passed into TIMELOCKED state, or `(ok false)` if rejected.

### Execute a Passed Proposal

After the time lock and execution delay have elapsed:

```clarity
(contract-call? .AllianceDAO execute-proposal
    u1
    'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC
    u"Technology integration terms: equal IP ownership, 50/50 revenue share on joint products.")
```

### Flag Two Proposals as Competing

Admin only. Both proposals must be in ACTIVE or TIMELOCKED state.

```clarity
(contract-call? .AllianceDAO flag-competing u1 u2)
```

### Arbitrate Competing Proposals

An arbitrator resolves the conflict after the shared voting window closes:

```clarity
(contract-call? .AllianceDAO arbitrate u1 u2)
```

Returns `(ok <winner-id>)`.

### Query the DAO State

```clarity
(contract-call? .AllianceDAO get-dao-stats)
(contract-call? .AllianceDAO get-proposal u1)
(contract-call? .AllianceDAO get-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
(contract-call? .AllianceDAO get-vote u1 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
(contract-call? .AllianceDAO get-partnership
    'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
    'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC)
(contract-call? .AllianceDAO timelock-remaining u1)
```

### Run Tests

```bash
cd AllianceDAO/AllianceDAO_contract
npm test
```

For coverage and cost reporting:

```bash
npm run test:report
```

For watch mode (re-runs on file changes):

```bash
npm run test:watch
```

---

## Contract Functions Documentation

### Public Functions

---

#### `add-member`

Registers a new member in the DAO.

**Authorization:** Admin only

**Parameters:**

| Parameter    | Type      | Description                              |
|--------------|-----------|------------------------------------------|
| `new-member` | principal | Stacks address to register               |
| `role`       | uint      | 1 = ADMIN, 2 = PARTNER, 3 = ARBITRATOR  |
| `weight`     | uint      | Voting weight; must be greater than zero |

**Returns:** `(ok true)` on success

**Side effects:**
- Inserts the principal into the `members` map with the given role and weight
- If role is ARBITRATOR, also inserts into the `arbitrators` map
- Increments `member-count` and adds `weight` to `total-weight`

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ALREADY-MEMBER`, `ERR-INVALID-PARAM`, `ERR-ZERO-WEIGHT`

---

#### `remove-member`

Deactivates an existing member. Their weight is removed from the total but the record is retained.

**Authorization:** Admin only

**Parameters:**

| Parameter | Type      | Description                      |
|-----------|-----------|----------------------------------|
| `target`  | principal | Address of the member to remove  |

**Returns:** `(ok true)` on success

**Side effects:**
- Sets `active: false` on the member record
- Subtracts the member's weight from `total-weight`
- Removes any arbitrator entry for this principal

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-NOT-MEMBER`

---

#### `update-member-weight`

Changes the voting weight of an existing member.

**Authorization:** Admin only

**Parameters:**

| Parameter    | Type      | Description                        |
|--------------|-----------|------------------------------------|
| `target`     | principal | Address of the member to update    |
| `new-weight` | uint      | New voting weight; must be > 0     |

**Returns:** `(ok true)` on success

**Side effects:** Updates `total-weight` to reflect the difference between old and new weight.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ZERO-WEIGHT`, `ERR-NOT-MEMBER`

---

#### `submit-proposal`

Creates a new governance proposal and opens a voting window.

**Authorization:** Any active member; DAO must be active

**Parameters:**

| Parameter     | Type              | Description                                |
|---------------|-------------------|--------------------------------------------|
| `title`       | string-ascii 128  | Short human-readable proposal title        |
| `description` | string-utf8 1024  | Full proposal description (supports UTF-8) |

**Returns:** `(ok <proposal-id>)` where `<proposal-id>` is the new proposal's uint identifier

**Timing:**
- Voting starts at: `current-block + 1`
- Voting ends at: `current-block + 144` (VOTING-DURATION)
- Time lock expires at: `current-block + 144 + 72` (VOTING + TIMELOCK)
- Earliest execution at: `current-block + 144 + 72 + 144` (VOTING + TIMELOCK + EXECUTION-DELAY)

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-NOT-MEMBER`

---

#### `cancel-proposal`

Cancels a proposal that is still in ACTIVE or PENDING state.

**Authorization:** Proposer (own proposals) or Admin (any proposal)

**Parameters:**

| Parameter     | Type | Description                   |
|---------------|------|-------------------------------|
| `proposal-id` | uint | ID of the proposal to cancel  |

**Returns:** `(ok true)` on success

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-INVALID-STATE`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `cast-vote`

Records a weighted vote on an active proposal during its voting window.

**Authorization:** Any active member with non-zero voting weight

**Parameters:**

| Parameter     | Type | Description                              |
|---------------|------|------------------------------------------|
| `proposal-id` | uint | ID of the proposal to vote on            |
| `vote-option` | uint | 1 = YES, 2 = NO, 3 = ABSTAIN            |

**Returns:** `(ok true)` on success

**Constraints:**
- Proposal must be in STATE-ACTIVE
- Current block must be within the voting window (`voting-start` to `voting-end`)
- Each member may vote only once per proposal

**Side effects:** Adds the caller's weight to the corresponding vote tally (`yes-votes`, `no-votes`, or `abstain-votes`).

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-VOTE`, `ERR-ALREADY-VOTED`, `ERR-INVALID-STATE`, `ERR-VOTING-CLOSED`, `ERR-ZERO-WEIGHT`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `finalize-vote`

Transitions a proposal from ACTIVE to TIMELOCKED (passed) or REJECTED after its voting window closes.

**Authorization:** Any active member

**Parameters:**

| Parameter     | Type | Description                     |
|---------------|------|---------------------------------|
| `proposal-id` | uint | ID of the proposal to finalize  |

**Returns:** `(ok true)` if passed, `(ok false)` if rejected

**Constraints:**
- Proposal must be in STATE-ACTIVE
- Current block must be past `voting-end`
- Quorum must have been reached (30% of `total-weight`)

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-STATE`, `ERR-VOTING-CLOSED`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `execute-proposal`

Executes a passed or arbitrated proposal after all delay periods have elapsed, recording an on-chain partnership.

**Authorization:** Any active member

**Parameters:**

| Parameter     | Type             | Description                                          |
|---------------|------------------|------------------------------------------------------|
| `proposal-id` | uint             | ID of the proposal to execute                        |
| `partner`     | principal        | Stacks address of the external partner               |
| `terms`       | string-utf8 512  | Partnership terms to record on-chain                 |

**Returns:** `(ok true)` on success

**Constraints:**
- Proposal must be in STATE-TIMELOCKED or STATE-ARBITRATED
- Proposal must not have been previously executed
- Current block must be past `timelock-end`
- Current block must be at or past `execution-after`

**Side effects:**
- Creates or updates a record in the `partnerships` map
- Sets `executed: true` and transitions state to STATE-EXECUTED

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-STATE`, `ERR-TIMELOCK-ACTIVE`, `ERR-EXECUTION-DELAY`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `flag-competing`

Marks two proposals as competitors, placing them both in STATE-COMPETING and setting a shared arbitration voting window.

**Authorization:** Admin only

**Parameters:**

| Parameter    | Type | Description              |
|--------------|------|--------------------------|
| `proposal-a` | uint | First competing proposal |
| `proposal-b` | uint | Second competing proposal|

**Returns:** `(ok true)` on success

**Constraints:**
- Both proposals must be distinct
- Both must be in STATE-ACTIVE or STATE-TIMELOCKED
- Neither may already have a competing-with link

**Side effects:** Both proposals receive `state: STATE-COMPETING`, `competing-with` set to the other's ID, and a new shared `voting-end` of `current-block + ARBITRATION-WINDOW`.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-SAME-PROPOSAL`, `ERR-INVALID-STATE`, `ERR-COMPETING-ALREADY-SET`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `arbitrate`

Resolves a competing-proposal conflict by selecting the winner based on yes-vote totals.

**Authorization:** Registered arbitrator only

**Parameters:**

| Parameter    | Type | Description                     |
|--------------|------|---------------------------------|
| `proposal-a` | uint | First of the competing proposals|
| `proposal-b` | uint | Second of the competing proposals|

**Returns:** `(ok <winner-id>)` where `<winner-id>` is the ID of the winning proposal

**Constraints:**
- Caller must be a registered arbitrator
- Both proposals must be in STATE-COMPETING
- Current block must be past the shared `voting-end` (arbitration window closed)
- `proposal-a.competing-with` must equal `proposal-b`

**Resolution logic:** The proposal with the higher `yes-votes` weight total wins. In case of a tie, `proposal-a` wins.

**Side effects:**
- Winner transitions to STATE-ARBITRATED with a fresh time lock and execution delay
- Loser transitions to STATE-REJECTED
- Both records have `arbitrated-winner` set to the winner's ID

**Errors:** `ERR-NOT-ARBITRATOR`, `ERR-SAME-PROPOSAL`, `ERR-INVALID-STATE`, `ERR-ARBITRATION-WINDOW-OPEN`, `ERR-NO-COMPETING-PROPOSAL`, `ERR-PROPOSAL-NOT-FOUND`

---

#### `dissolve-partnership`

Marks an existing on-chain partnership as inactive.

**Authorization:** Admin only

**Parameters:**

| Parameter   | Type      | Description                                         |
|-------------|-----------|-----------------------------------------------------|
| `partner-a` | principal | First partner in the partnership key                |
| `partner-b` | principal | Second partner in the partnership key               |

**Returns:** `(ok true)` on success

**Errors:** `ERR-NOT-AUTHORIZED`, `(err u404)` if the partnership record does not exist

---

### Read-Only Functions

---

#### `get-proposal`

```clarity
(define-read-only (get-proposal (proposal-id uint)))
```

Returns the full proposal record as an optional tuple, or `none` if not found.

---

#### `get-member`

```clarity
(define-read-only (get-member (who principal)))
```

Returns the member record (role, voting-weight, joined-at, active) for a given principal, or `none`.

---

#### `get-vote`

```clarity
(define-read-only (get-vote (proposal-id uint) (voter principal)))
```

Returns the vote record (option, weight, cast-at) for a specific voter on a specific proposal, or `none`.

---

#### `get-partnership`

```clarity
(define-read-only (get-partnership (partner-a principal) (partner-b principal)))
```

Returns the partnership record (proposal-id, established-at, active, terms), or `none`.

---

#### `get-dao-stats`

```clarity
(define-read-only (get-dao-stats))
```

Returns aggregate DAO statistics: name, active flag, member count, total voting weight, and total proposal count.

---

#### `is-voting-open`

```clarity
(define-read-only (is-voting-open (proposal-id uint)))
```

Returns `true` if the specified proposal is in STATE-ACTIVE and the current block is within its voting window; `false` otherwise.

---

#### `get-vote-summary`

```clarity
(define-read-only (get-vote-summary (proposal-id uint)))
```

Returns an optional tuple containing:
- `yes-votes` - total weight of YES votes
- `no-votes` - total weight of NO votes
- `abstain-votes` - total weight of ABSTAIN votes
- `total-cast` - combined weight of all votes
- `quorum-met` - boolean indicating whether quorum threshold is satisfied
- `would-pass` - boolean indicating whether YES votes currently exceed the pass threshold
- `state` - current proposal state

---

#### `timelock-remaining`

```clarity
(define-read-only (timelock-remaining (proposal-id uint)))
```

Returns `(some <blocks>)` indicating how many blocks remain before the time lock expires. Returns `(some u0)` if the time lock has already passed. Returns `none` if the proposal does not exist.

---

## Proposal Lifecycle

```
submit-proposal
       |
       v
   [ACTIVE] <-- voting open (144 blocks)
       |
       |-- cast-vote (members cast weighted votes)
       |
       v (voting-end passed + quorum met)
   finalize-vote
       |
       |-- YES wins --> [TIMELOCKED] --> (timelock + delay elapsed) --> execute-proposal --> [EXECUTED]
       |
       |-- NO wins  --> [REJECTED]
       |
       |-- (admin flags conflict) --> [COMPETING]
                                          |
                                          |-- cast-vote (shared window, 72 blocks)
                                          |
                                          v (voting-end passed)
                                      arbitrate (arbitrator)
                                          |
                                          |-- winner --> [ARBITRATED] --> (timelock + delay) --> execute-proposal --> [EXECUTED]
                                          |-- loser  --> [REJECTED]

Any stage:  cancel-proposal --> [CANCELLED]  (proposer or admin, while ACTIVE/PENDING)
```

---

## Deployment Guide

### Devnet (Local Development)

Start a local Stacks devnet environment with Clarinet:

```bash
cd AllianceDAO/AllianceDAO_contract
clarinet devnet start
```

This launches a local Bitcoin and Stacks node using Docker. The deployer account is automatically funded. Refer to `settings/Devnet.toml` for pre-configured test wallet addresses and mnemonics.

### Testnet

1. Edit `settings/Testnet.toml` to add your funded testnet account mnemonic.

2. Deploy using the Clarinet CLI:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Verify the deployment on the [Hiro Explorer (Testnet)](https://explorer.hiro.so/?chain=testnet).

### Mainnet

> **Warning:** Mainnet deployment is irreversible. Audit the contract thoroughly before proceeding.

1. Populate `settings/Mainnet.toml` with your funded mainnet account mnemonic.

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Inspect the generated plan, then apply:

```bash
clarinet deployments apply --mainnet
```

4. After deployment, call `get-dao-stats` to confirm the contract is live and the initial admin has been registered.

### Post-Deployment Setup Checklist

- [ ] Confirm the deployer address is registered as admin via `get-member`
- [ ] Add partner members using `add-member` with `ROLE-PARTNER`
- [ ] Add at least one arbitrator using `add-member` with `ROLE-ARBITRATOR`
- [ ] Verify `get-dao-stats` reports `active: true` and correct member count
- [ ] Submit a test proposal and confirm the returned proposal-id is `u1`

---

## Security Notes

**Admin Key Management**
The contract deployer becomes the sole initial admin at deployment time. The admin key controls membership changes, proposal cancellation, competing-proposal flagging, and partnership dissolution. Compromise of this key is equivalent to full governance takeover. Use a hardware wallet or multi-sig setup for the deployer account.

**No Admin Transfer Mechanism**
The current implementation does not include a function to transfer the admin role. If the admin key is lost or compromised, there is no recovery path. Plan key rotation procedures before mainnet deployment.

**Tied Arbitration Favors Proposal A**
In `arbitrate`, when `yes-votes` for both proposals are equal, `proposal-a` wins. The admin who calls `flag-competing` determines which proposal is `a` and which is `b`, creating a subtle ordering bias that should be understood and governed carefully.

**No Duplicate Vote Prevention Across State Changes**
The vote ledger is keyed by `(proposal-id, voter)`. A voter cannot revise their vote, but if a proposal transitions to COMPETING with an extended voting window, members who did not yet vote may still do so. Members who already voted cannot vote again.

**Execution Caller is Not Restricted**
Any active member may call `execute-proposal` once the time lock and execution delay have elapsed. The `partner` principal and `terms` string supplied at execution time are recorded as-is. Governance processes should ensure social agreement on these values before execution.

**Integer Arithmetic and Overflow**
Clarity uses checked arithmetic that traps on overflow; there is no risk of silent integer overflow. The `pct` helper returns `u0` when the denominator is zero, preventing division-by-zero panics.

**Deactivated Members Retain Vote Records**
Removing a member via `remove-member` sets `active: false` and deducts their weight from `total-weight`, but does not delete past votes. Historical vote records remain in the `votes` map.

**Partnership Key Ordering**
The `partnerships` map is keyed by `{ partner-a, partner-b }`. The key is ordered by the values passed to `execute-proposal`. If the same two principals are involved in a second proposal executed with the order swapped, a new partnership entry is created rather than updating the existing one.

**Clarity Version and Epoch**
The contract targets Clarity version 3 at the latest supported epoch. Deploying to a node running an older epoch may result in deployment failure or unexpected behavior. Verify node compatibility before deploying to testnet or mainnet.

**Static Analysis**
The project is configured to run Clarinet's `check_checker` analysis pass on every `clarinet check` invocation. The current configuration runs in non-strict mode (`strict = false`). For production deployments, enabling strict mode is recommended to surface additional taint-tracking warnings.
