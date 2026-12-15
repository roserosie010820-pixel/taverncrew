# TavernCrew · Who owes whom?

Alice pays 60 and Bob pays 40. The tavern has its 100. Bob still owes Alice 10. TavernCrew keeps those two balances separate so everyone can check the same receipt.

[Original Onyx tab](https://onyx.testnets.gno.land/r/g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn/taverncrew) · [Offline demo](demo.html) · [Realm](taverncrew.gno)

The original deployment shows the dinner split. This revision adds recorder permissions, corrections and repayment tracking. It has not been deployed. Use a fresh realm path for this version. The original schema lacks the recorder and payment history. A record with an empty owner now displays a read-only archive warning. The original chain state has not been migrated.

## Try it in under a minute

Download and open `demo.html` locally. Undo Bob’s payment. Try closing early, then add the missing 40 for Bob. Close the venue bill. Record 4 received and check that 6 remains. Record the last 6 to settle. Choose Three seats to split 101 into 34, 34 and 33.

![Three people splitting 101 units in the offline simulator](receipt.png)

## Realm calls

1. `OpenTab(title, total)` returns a numeric ID. Use a positive integer in one unit such as cents. All labels are public. Use aliases.
2. `AddMember(tabID, name)` seats up to 32 people. The first seats take one extra unit each until the remainder is exhausted.
3. `Pay(tabID, name, amount)` records a contribution. The first contribution locks the seats. `UndoPayment(tabID)` reverses the latest entry before closure. At most 128 active contributions fit on a tab. Undo and combine entries if needed.
4. `CloseTab(tabID)` requires the exact total. It freezes contributions and matches debtors with creditors in seat order, producing at most one fewer transfer than there are seats.
5. `RecordRepayment(tabID, line, amount)` records a partial or full repayment against a numbered line. Check the amount before recording. This action is final.
6. `Render("")` lists the latest eight tabs with the newest receipt. `Render("1")` retrieves tab 1.

The opening caller controls edits. Members are labels. The recorder attests to payments, and the realm neither verifies external payments nor moves funds. The offline simulator uses preset seats and a separate in-memory implementation.

## Verification

Run `gno test -v .` from this directory with Gno v1.9.0 and its matching standard library. The native suite checks the sample dinner, every three-way contribution split for totals 1 through 21, overpayments, two distinct caller identities, rollback after rejected actions, and ownerless records. Rejected cross-realm calls are checked with `revive`. The legacy fixture uses the new in-memory type with missing fields. It does not test an on-chain schema upgrade.
