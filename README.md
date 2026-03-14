# RallyDAO

**Version:** 1.0.0

Decentralized group-activity planning, entertainment slates, and social-calendar coordination on the Stacks blockchain.

RallyDAO enables communities to propose activities, vote on entertainment slates, RSVP to events, and coordinate shared social calendars entirely on-chain using Clarity smart contracts.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Error Codes](#error-codes)
- [Contract Functions](#contract-functions)
  - [Group Management](#group-management)
  - [Event Management](#event-management)
  - [Entertainment Slates](#entertainment-slates)
  - [Read-Only Functions](#read-only-functions)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [License](#license)

---

## Features

- **Group Management** -- Create communities, join existing groups, and promote members to admin roles.
- **Event Planning** -- Organize events within groups with capacity limits, location details, and time scheduling.
- **RSVP System** -- Members can RSVP to events with automatic capacity enforcement and cancellation support.
- **Entertainment Slates** -- Propose curated sets of activity options (up to 4 per slate) for group members to vote on.
- **On-Chain Voting** -- One-member-one-vote governance for slate options with deadline enforcement and finalization.
- **Access Control** -- Role-based permissions with group admins and event organizers controlling lifecycle operations.
- **Platform Analytics** -- Read-only functions to query platform-wide statistics, membership, and voting data.

---

## Architecture Overview

RallyDAO is structured around three core entities:

| Entity | Description |
|--------|-------------|
| **Groups** | Communities of members who plan activities together. Each group has admins and regular members. |
| **Events** | Planned activities tied to a group, with capacity limits and an open/closed/cancelled lifecycle. |
| **Slates** | Curated sets of up to 4 activity options that group members vote on before a deadline. |

### Data Model

- `groups` -- Stores group metadata (name, description, creator, member count).
- `group-members` -- Tracks membership and admin status per group.
- `events` -- Stores event details (title, location, time, capacity, RSVP count, status).
- `rsvps` -- Records which members have RSVP'd to which events.
- `slates` -- Stores entertainment slate metadata and voting state.
- `slate-options` -- Stores individual voting options within a slate.
- `slate-votes` -- Records each member's vote per slate.

---

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| `u100` | `ERR_NOT_AUTHORIZED` | Caller lacks permission for this action |
| `u101` | `ERR_NOT_FOUND` | Requested resource does not exist |
| `u102` | `ERR_ALREADY_EXISTS` | Resource or membership already exists |
| `u103` | `ERR_INVALID_PARAMS` | One or more parameters are invalid |
| `u104` | `ERR_EVENT_CLOSED` | Event is no longer open for RSVPs |
| `u105` | `ERR_ALREADY_RSVPD` | Caller has already RSVP'd to this event |
| `u106` | `ERR_VOTING_CLOSED` | Voting deadline has passed |
| `u107` | `ERR_ALREADY_VOTED` | Caller has already voted on this slate |
| `u108` | `ERR_SLATE_FINALIZED` | Slate has already been finalized |
| `u109` | `ERR_NOT_MEMBER` | Caller is not a member of the required group |
| `u110` | `ERR_CAPACITY_REACHED` | Event has reached its maximum capacity |
| `u111` | `ERR_EVENT_NOT_STARTED` | Voting deadline has not yet passed (used during finalization) |

---

## Contract Functions

### Group Management

#### `create-group`

Creates a new group. The caller becomes the first member and is automatically assigned admin privileges.

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | `string-ascii 64` | Name of the group (must be non-empty) |
| `description` | `string-ascii 256` | Description of the group |

**Returns:** `(ok uint)` -- The newly assigned group ID.

---

#### `join-group`

Allows any principal to join an existing group as a regular (non-admin) member.

| Parameter | Type | Description |
|-----------|------|-------------|
| `group-id` | `uint` | ID of the group to join |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_NOT_FOUND` if the group does not exist; `ERR_ALREADY_EXISTS` if the caller is already a member.

---

#### `promote-to-admin`

Promotes an existing group member to admin status. Only callable by a current admin of the group.

| Parameter | Type | Description |
|-----------|------|-------------|
| `group-id` | `uint` | ID of the group |
| `member` | `principal` | The member to promote |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_NOT_MEMBER` if the target is not a member; `ERR_NOT_AUTHORIZED` if the caller is not an admin.

---

### Event Management

#### `create-event`

Creates a new event within a group. Only group members can create events.

| Parameter | Type | Description |
|-----------|------|-------------|
| `group-id` | `uint` | ID of the group this event belongs to |
| `title` | `string-ascii 128` | Event title (must be non-empty) |
| `description` | `string-ascii 256` | Event description |
| `location` | `string-ascii 128` | Event location |
| `event-time` | `uint` | Block height or timestamp representing the event time |
| `capacity` | `uint` | Maximum number of attendees (must be greater than 0) |

**Returns:** `(ok uint)` -- The newly assigned event ID.

---

#### `rsvp-event`

RSVP to an open event. The caller must be a member of the event's group, must not have already RSVP'd, and the event must not be at capacity.

| Parameter | Type | Description |
|-----------|------|-------------|
| `event-id` | `uint` | ID of the event to RSVP to |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_EVENT_CLOSED`, `ERR_NOT_MEMBER`, `ERR_ALREADY_RSVPD`, `ERR_CAPACITY_REACHED`.

---

#### `cancel-rsvp`

Cancels the caller's existing RSVP to an event and decrements the RSVP count.

| Parameter | Type | Description |
|-----------|------|-------------|
| `event-id` | `uint` | ID of the event |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_NOT_FOUND` if the event does not exist or the caller has no RSVP.

---

#### `close-event`

Closes an event so no further RSVPs are accepted. Only the event organizer or a group admin can perform this action.

| Parameter | Type | Description |
|-----------|------|-------------|
| `event-id` | `uint` | ID of the event to close |

**Returns:** `(ok true)` on success.

---

#### `cancel-event`

Cancels an event entirely. Only the event organizer or a group admin can perform this action.

| Parameter | Type | Description |
|-----------|------|-------------|
| `event-id` | `uint` | ID of the event to cancel |

**Returns:** `(ok true)` on success.

---

### Entertainment Slates

#### `create-slate`

Creates a new entertainment slate with exactly 4 voting options and a vote deadline. Only group members can create slates.

| Parameter | Type | Description |
|-----------|------|-------------|
| `group-id` | `uint` | ID of the group |
| `title` | `string-ascii 128` | Slate title (must be non-empty) |
| `option-1` | `string-ascii 128` | Description of the first option |
| `option-2` | `string-ascii 128` | Description of the second option |
| `option-3` | `string-ascii 128` | Description of the third option |
| `option-4` | `string-ascii 128` | Description of the fourth option |
| `vote-deadline` | `uint` | Block height after which voting closes (must be in the future) |

**Returns:** `(ok uint)` -- The newly assigned slate ID.

---

#### `vote-on-slate`

Casts a vote for a specific option on a slate. Each member may only vote once per slate. Voting must be open (before the deadline) and the slate must not be finalized.

| Parameter | Type | Description |
|-----------|------|-------------|
| `slate-id` | `uint` | ID of the slate |
| `option-id` | `uint` | ID of the option to vote for (1-4) |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_NOT_MEMBER`, `ERR_VOTING_CLOSED`, `ERR_SLATE_FINALIZED`, `ERR_ALREADY_VOTED`.

---

#### `finalize-slate`

Finalizes a slate after the voting deadline has passed and records the winning option. Only the slate creator or a group admin can finalize.

| Parameter | Type | Description |
|-----------|------|-------------|
| `slate-id` | `uint` | ID of the slate |
| `winning-option` | `uint` | The option ID declared as the winner (1-4) |

**Returns:** `(ok true)` on success.

**Errors:** `ERR_NOT_AUTHORIZED`, `ERR_EVENT_NOT_STARTED` (deadline not yet passed), `ERR_SLATE_FINALIZED`, `ERR_INVALID_PARAMS`.

**Note:** The winning option is specified by the caller rather than computed automatically. The caller is responsible for selecting the option with the most votes. Vote counts for each option can be verified using the `get-slate-option` read-only function.

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-group` | `group-id: uint` | `(optional {...})` | Returns group metadata |
| `get-event` | `event-id: uint` | `(optional {...})` | Returns event details |
| `get-rsvp` | `event-id: uint, attendee: principal` | `(optional {...})` | Returns RSVP record for a user/event pair |
| `get-slate` | `slate-id: uint` | `(optional {...})` | Returns slate metadata and voting state |
| `get-slate-option` | `slate-id: uint, option-id: uint` | `(optional {...})` | Returns a specific option's description and vote count |
| `get-user-vote` | `slate-id: uint, voter: principal` | `(optional {...})` | Returns which option a user voted for on a slate |
| `get-membership` | `group-id: uint, member: principal` | `(optional {...})` | Returns membership details including admin status |
| `check-is-member` | `group-id: uint, who: principal` | `bool` | Returns whether a principal is a group member |
| `check-is-admin` | `group-id: uint, who: principal` | `bool` | Returns whether a principal is a group admin |
| `get-stats` | _(none)_ | `{...}` | Returns platform-wide counters (total events, groups, next IDs) |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet/testnet deployment)
- Node.js v18+ (optional, for integration tests)

### Setup

1. **Install Clarinet:**

```bash
brew install hirosystems/tap/clarinet
```

Or follow the official [Clarinet installation guide](https://github.com/hirosystems/clarinet#installation) for your platform.

2. **Create a new Clarinet project:**

```bash
clarinet new rallydao
cd rallydao
```

3. **Add the contract:**

Place the RallyDAO contract source into `contracts/rallydao.clar`.

4. **Register the contract in `Clarinet.toml`:**

Ensure the following entry exists under `[contracts]`:

```toml
[contracts.rallydao]
path = "contracts/rallydao.clar"
clarity_version = 2
epoch = 2.5
```

5. **Verify the setup:**

```bash
clarinet check
```

This will parse and type-check the contract, reporting any errors.

---

## Testing

### Using the Clarinet Console

Launch an interactive REPL with the contract deployed locally:

```bash
clarinet console
```

Example session:

```clarity
;; Create a group
(contract-call? .rallydao create-group "Weekend Crew" "Friends who plan weekend activities")
;; => (ok u1)

;; Join the group from a different address
::set_tx_sender ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
(contract-call? .rallydao join-group u1)
;; => (ok true)

;; Create an event
::set_tx_sender ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
(contract-call? .rallydao create-event u1 "Board Game Night" "Bring your favorites" "123 Main St" u100 u10)
;; => (ok u1)

;; RSVP to the event
(contract-call? .rallydao rsvp-event u1)
;; => (ok true)
```

### Writing Unit Tests

Create test files in the `tests/` directory. Example using Clarinet's Vitest integration:

```typescript
// tests/rallydao.test.ts
import { describe, it, expect } from "vitest";
import { Cl } from "@stacks/transactions";

describe("RallyDAO", () => {
  it("allows a user to create a group", () => {
    const result = simnet.callPublicFn(
      "rallydao",
      "create-group",
      [Cl.stringAscii("Test Group"), Cl.stringAscii("A test group")],
      simnet.deployer
    );
    expect(result.result).toBeOk(Cl.uint(1));
  });

  it("prevents double RSVP", () => {
    // Create group and event first, then RSVP twice
    simnet.callPublicFn("rallydao", "create-group",
      [Cl.stringAscii("Group"), Cl.stringAscii("Desc")], simnet.deployer);
    simnet.callPublicFn("rallydao", "create-event",
      [Cl.uint(1), Cl.stringAscii("Event"), Cl.stringAscii("Desc"),
       Cl.stringAscii("Location"), Cl.uint(100), Cl.uint(10)], simnet.deployer);
    simnet.callPublicFn("rallydao", "rsvp-event", [Cl.uint(1)], simnet.deployer);

    const result = simnet.callPublicFn("rallydao", "rsvp-event",
      [Cl.uint(1)], simnet.deployer);
    expect(result.result).toBeErr(Cl.uint(105));
  });
});
```

Run the tests:

```bash
clarinet test
```

---

## Deployment

### Deploy to Stacks Testnet

1. **Configure your deployment plan:**

```bash
clarinet deployments generate --testnet
```

This creates a deployment plan in `deployments/default.testnet-plan.yaml`.

2. **Review and customize the plan**, ensuring the correct contract paths and sender addresses.

3. **Deploy:**

```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

4. **Verify on the Stacks Explorer:**

Visit `https://explorer.hiro.so/txid/<your-tx-id>?chain=testnet` to confirm the deployment.

### Deploy to Stacks Mainnet

1. **Generate a mainnet deployment plan:**

```bash
clarinet deployments generate --mainnet
```

2. **Review the plan carefully.** Ensure the deployer wallet has sufficient STX to cover transaction fees.

3. **Deploy:**

```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Verification

After deployment, confirm the contract is live by calling a read-only function:

```bash
stx call_read_only_contract_func \
  <deployer-address> \
  rallydao \
  get-stats \
  --network testnet
```

---

## Usage Examples

### Full Workflow: Group to Event to Slate

```
1. Alice creates a group:          create-group("Movie Club", "Weekly movie picks")
2. Bob joins the group:            join-group(1)
3. Alice creates a slate:          create-slate(1, "This Week's Movie", "Action Film", "Comedy", "Documentary", "Horror", 150)
4. Alice and Bob vote:             vote-on-slate(1, 2)  -- both pick Comedy
5. After the deadline, finalize:   finalize-slate(1, 2)  -- Comedy wins
6. Alice creates an event:         create-event(1, "Comedy Movie Night", "Watching the winner", "Alice's Place", 200, 8)
7. Bob RSVPs:                      rsvp-event(1)
```

### Event Status Lifecycle

```
OPEN (u1)  -->  CLOSED (u2)     via close-event
OPEN (u1)  -->  CANCELLED (u3)  via cancel-event
```

---

## Security Considerations

- **Access Control:** Group membership is required for creating events, slates, and voting. Admin actions (promote, close/cancel events, finalize slates) are restricted to authorized roles.
- **Single Vote Enforcement:** Each member can vote only once per slate, preventing vote manipulation.
- **Capacity Enforcement:** RSVP counts are validated against event capacity on-chain.
- **Deadline Enforcement:** Slates cannot be voted on after the deadline block height, and cannot be finalized before it passes.
- **Manual Finalization:** The `finalize-slate` function accepts the winning option as a parameter rather than computing it on-chain. Integrators should verify vote counts using `get-slate-option` before finalization.

---

## License

This project is open source. See the repository for license details.