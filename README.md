# TavernCrew — split the bill, keep the peace

A split-bill state machine for a tavern table, built as a Gno realm.
Open a tab, seat your crew, record who paid what, and settle up —
every state change lives on-chain, so the whole crew can audit the bill.

Built on gno.land. Written from scratch for the Gnome Tavern hackathon.

## Live deployment

- Testnet (Onyx): https://onyx.testnets.gno.land/r/g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn/taverncrew
- Realm path: `gno.land/r/g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn/taverncrew`
- Mainnet: deployment pending (link will be added before the deadline)

## How it works

Four calls drive the whole state machine:

| Call | What it does |
|---|---|
| `OpenTab(title, total)` | Start a new bill. `total` is in the smallest unit the crew agrees on (e.g. cents). Returns the tab ID. |
| `AddMember(tabID, name)` | Seat a crew member at an open tab. Duplicate names are rejected. |
| `Pay(tabID, name, amount)` | Record a payment by a seated member toward the tab. |
| `CloseTab(tabID)` | Settle the tab — refused until payments cover the total. |

`Render("")` shows every tab with per-member share, paid, and balance.
Shares are equal splits; the remainder is handed out one unit at a time
to the first members, so shares always sum exactly to the total —
no cent ever appears or vanishes.

## Demo (already on-chain)

Tab #1 "demo dinner", total 100: alice paid 60, bob paid 40, tab settled.
Alice's balance is +10, bob's is −10 — the table shows exactly who owes whom.

## Why on-chain

Group bills die in chat threads: who paid, who still owes, did we settle?
TavernCrew makes the tab itself the record. The state machine enforces the
rules (no seating twice, no paying for strangers, no closing an unpaid tab),
and Render is the receipt everyone can check.

## Source

- `taverncrew.gno` — the realm (single file, no dependencies beyond `strconv`)
- `gnomod.toml` — module declaration matching the realm path
