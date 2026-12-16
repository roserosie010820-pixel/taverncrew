# TavernCrew · Who can mark a dinner paid?

Alice paid 60, Bob paid 40. The tavern has its 100. Bob still owes Alice 10. A single “settled” flag hides that second balance.

[Check the Onyx dinner](https://onyx.testnets.gno.land/r/g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn/taverncrew) · [Try the ledger](https://roserosie010820-pixel.github.io/taverncrew/preview/) · [Watch 48 seconds](https://roserosie010820-pixel.github.io/taverncrew/preview/watch.html) · [Read the Gno code](taverncrew.gno)

![Dinner for two, with Bob owing Alice 10 and the venue marked paid](preview/poster.jpg)

## What you can verify

| Version | How to check it | Scope |
|---|---|---|
| [Original realm](https://github.com/roserosie010820-pixel/taverncrew/tree/c3b2f4b671e27d3624e88f1cfbf702cca3554c07) | Onyx testnet, `taverncrew` | Deployed. Tab 1 shows venue contributions and equal shares. “Settled” means the venue bill is closed. |
| [Earlier preview](https://github.com/roserosie010820-pixel/taverncrew/tree/714cbdcea56e35783cd70450066b75505bdf6cc2) | `demo.html` at repository root | Preserved v2 simulation and original film. |
| [New browser preview](preview/index.html) | Open `preview/index.html` with the rest of its folder | A local ledger with one optional read-only Onyx query. Role changes are simulations. |
| [New Gno realm](taverncrew.gno) | This branch, `taverncrew_v3` | Development code tested in the local Gno VM. Undeployed. The new schema requires a fresh path. |

The project records reports of payments. No funds move. There is no wallet connection. No mainnet deployment is claimed.

## Try it in one minute

1. Choose **Check Onyx #1**. The browser requests `vm/qrender` for the original public realm. Expand **Read the node response** to see the receipt. The parser checks the tab, status, names, seat order, amounts, shares and balances. An unavailable node or changed bill blocks copying. A match relies on the public RPC response and does not prove finality.
2. Choose **Try repayments on a local copy**. Record 4, review and confirm. Both guests now have 6 left. Reload, confirm the final 6, then open **History** and reverse receipt #2. The outstanding 6 returns and all three entries remain visible.
3. Choose **Receiver signs off** and close the bill. The opener has no confirmation control. Simulate Alice to record a receipt. Choose **Gno replay** to export a native test of this tab. See the instructions below.
4. Try **Fewer transfers**. Four friends paid 16, 14, 6 and 4 on a bill of 40. Matching equal balances first pairs Cy with Bob and Dee with Alice in two transfers. A seat-order-only pass needs three here. The heuristic makes no global minimum guarantee.

**Offline use.** The browser stores separate tabs on the current origin and never sends their contents to the node. A readable v2 tab on the same origin is copied once. Closed v2 tabs keep their existing transfer order and cannot generate v3 tests. File URLs may have separate storage. Corrupt storage, unavailable space and detected changes in another window trigger a warning. An exported text receipt includes the aliases and amounts. Use fictional names, especially when sharing.

## Why use a realm?

A shared tab needs a consistent answer to “who is allowed to say this debt was paid?” The caller crossing into the realm controls which actions can change state. The opener manages venue contributions. A guest can accept an invitation to become the only account allowed to confirm repayments due to that seat. For unbound seats, the opener remains the recorder. Seat acceptance does not certify the bill or prove that money changed hands.

| Operation | Caller and effect |
|---|---|
| `OpenTab(title, total)` | Returns a tab ID. Use positive whole units throughout, such as cents. |
| `AddMember(id, name)` | Opener, up to 32 seats. The preview supports 2–6. Early seats receive any remainder, so 101 splits into 34, 34, 33. |
| `InviteReceiver(id, name, account)` | Opener, before venue payments. Assign a separate Gno address or pass an empty string to clear a pending invitation. |
| `AcceptSeat(id, name)` | Invited account. Binding is permanent on that tab. Pending invitations block contributions. An unavailable bound receiver can leave a line open. |
| `Pay(id, name, amount)` and `UndoPayment(id)` | Opener. Record up to 128 active contributions or undo the latest while open. Overpayment is rejected. |
| `CloseTab(id)` | Opener. Requires exact funding. Locks contributions and builds a deterministic plan with at most seats minus one lines. |
| `RecordRepayment(id, line, amount, next)` | Bound receiver or, for an unbound seat, opener. Use the next event number shown for that line. Replaying a stale request fails. |
| `ReverseReceipt(id, line, original, next)` | Same authority. Cancels one live receipt by adding a negative entry that references it. No erasure. |
| `Render("")`, `Render("1")`, `Render("1/2")`, `Render("1/2/1")` | Latest eight tabs, tab 1, latest history of its second line, or page one of that line. Each page has up to eight events. All IDs, lines, events and pages start at one. |

The original Onyx state has not been migrated. A test fixture with an empty owner checks read-only behavior for incomplete data. It does not establish upgrade compatibility.

## Run the checks

Use Gno v1.9.0 with its matching standard library and Node.js for the browser logic tests. From this branch’s root, run

```sh
gno test -v .
gno lint .
node --test tests/ledger.test.cjs
```

The ten native tests cover caller boundaries, consent, reversal after settlement, stale retries, pagination, all three-seat allocations for totals 1–21, and tables up to 32 seats. The JavaScript suite includes 5,000 deterministic splits, legacy line order, receipt validation and invalid inputs.

For a direct comparison, open **Gno replay → Download Gno test**. Inspect `browser_receipt_test.gno` and save it beside `taverncrew.gno` in a local copy of this branch. Keep only one exported test with that name. Run `gno test -v .` again. `TestBrowserReceipt` reconstructs the tab with test accounts and compares the amounts, line order, journal and guest balances. The browser does not run Gno itself.

[Film transcript](preview/transcript.txt) · [Font notices](preview/FONT-LICENSES.txt) · [Tests](taverncrew_test.gno)

TavernCrew was developed with AI assistance for design, code, testing and demo production. The preview uses original SVG illustrations and locally bundled DM Sans and Cormorant Garamond under SIL OFL 1.1.
