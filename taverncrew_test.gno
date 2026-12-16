package taverncrew_v3

import (
	"strconv"
	"strings"
	"testing"
)

func TestDinner(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Dinner", 100)
	AddMember(cross(cur), id, "Alice")
	AddMember(cross(cur), id, "Bob")
	Pay(cross(cur), id, "alice", 70)
	UndoPayment(cross(cur), id)
	Pay(cross(cur), id, "Alice", 60)
	Pay(cross(cur), id, "Bob", 40)
	CloseTab(cross(cur), id)
	RecordRepayment(cross(cur), id, 1, 4, 1)
	if remainingBalance(&tabs[id-1], 0) != 6 || remainingBalance(&tabs[id-1], 1) != -6 {
		t.Fatal("repayments did not reduce the remaining member balances")
	}
	if !strings.Contains(Render(strconv.Itoa(id)), "Bob → Alice · **10** · received 4 · left 6") {
		t.Fatal("wrong receipt")
	}
	RecordRepayment(cross(cur), id, 1, 6, 2)
	if remainingBalance(&tabs[id-1], 0) != 0 || remainingBalance(&tabs[id-1], 1) != 0 {
		t.Fatal("settled members have a nonzero remaining balance")
	}
	if !strings.Contains(Render(strconv.Itoa(id)), "Settled") || paidTotal(&tabs[id-1]) != 100 {
		t.Fatal("wrong settlement")
	}
}

func TestRemainders(t *testing.T) {
	for total := 1; total <= 21; total++ {
		for a := 0; a <= total; a++ {
			for b := 0; b <= total-a; b++ {
				tab := Tab{Total: total, Members: []Member{Member{Paid: a}, Member{Paid: b}, Member{Paid: total - a - b}}}
				plan := match(&tab)
				if len(plan) > 2 {
					t.Fatal("too many transfers")
				}
				for _, r := range plan {
					tab.Members[r.From].Paid += r.Amount
					tab.Members[r.To].Paid -= r.Amount
				}
				for i, m := range tab.Members {
					if m.Paid != (total+2-i)/3 {
						t.Fatal("lost a unit")
					}
				}
			}
		}
	}
}

// A failed cross-realm call aborts the subtransaction. Check both its exact
// reason and its public effect, including rollback, in the native VM.
func rejects(t *testing.T, msg string, f func()) {
	before := Render("")
	if actual := revive(f); actual != msg {
		t.Fatalf("want abort %q, got %v", msg, actual)
	}
	if Render("") != before {
		t.Fatal("the rejected call changed the receipt")
	}
}

func TestOverpay(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Lunch", 10)
	AddMember(cross(cur), id, "A")
	rejects(t, "amount outside the outstanding balance", func() { Pay(cross(cur), id, "A", 11) })
	Pay(cross(cur), id, "A", 10)
	CloseTab(cross(cur), id)
	if paidTotal(&tabs[id-1]) != 10 || status(&tabs[id-1]) != "Settled" {
		t.Fatal("exact payment after rejection failed")
	}
}

func TestOwner(cur realm, t *testing.T) {
	owner := testing.NewUserRealm("g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5")
	other := testing.NewUserRealm("g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn")
	testing.SetRealm(owner)
	id := OpenTab(cross(cur), "Tea", 10)
	if tabs[id-1].Owner != owner.Address() {
		t.Fatal("incorrect opener")
	}
	AddMember(cross(cur), id, "A")
	AddMember(cross(cur), id, "B")
	Pay(cross(cur), id, "A", 10)
	testing.SetRealm(other)
	msg := "only the opener may record changes"
	rejects(t, msg, func() { AddMember(cross(cur), id, "C") })
	rejects(t, msg, func() { Pay(cross(cur), id, "B", 1) })
	rejects(t, msg, func() { UndoPayment(cross(cur), id) })
	rejects(t, msg, func() { CloseTab(cross(cur), id) })
	testing.SetRealm(owner)
	CloseTab(cross(cur), id)
	testing.SetRealm(other)
	rejects(t, msg, func() { RecordRepayment(cross(cur), id, 1, 5, 1) })
	testing.SetRealm(owner)
	RecordRepayment(cross(cur), id, 1, 5, 1)
	if status(&tabs[id-1]) != "Settled" {
		t.Fatal("rightful recorder could not finish")
	}
}

func TestLifecycle(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Brunch", 101)
	AddMember(cross(cur), id, "A")
	rejects(t, "member already seated", func() { AddMember(cross(cur), id, " a ") })
	Pay(cross(cur), id, "A", 80)
	rejects(t, "undo contributions before changing seats", func() { AddMember(cross(cur), id, "B") })
	rejects(t, "venue bill not fully paid", func() { CloseTab(cross(cur), id) })
	UndoPayment(cross(cur), id)
	AddMember(cross(cur), id, "B")
	AddMember(cross(cur), id, "C")
	Pay(cross(cur), id, "A", 101)
	rejects(t, "close the venue bill first", func() { RecordRepayment(cross(cur), id, 1, 1, 1) })
	CloseTab(cross(cur), id)
	rejects(t, "venue bill closed", func() { UndoPayment(cross(cur), id) })
	RecordRepayment(cross(cur), id, 2, 32, 1)
	rejects(t, "repayment outside the outstanding balance", func() { RecordRepayment(cross(cur), id, 2, 2, 2) })
	rejects(t, "unknown repayment line", func() { RecordRepayment(cross(cur), id, 0, 1, 1) })
	if outstanding(&tabs[id-1]) != 35 || paidTotal(&tabs[id-1]) != 101 {
		t.Fatal("venue and repayment balances diverged")
	}
	if remainingBalance(&tabs[id-1], 0) != 35 || remainingBalance(&tabs[id-1], 1) != -34 || remainingBalance(&tabs[id-1], 2) != -1 {
		t.Fatal("multi-member remaining balances are incorrect")
	}
}

func TestLegacyTab(cur realm, t *testing.T) {
	id := len(tabs) + 1
	tabs = append(tabs, Tab{ID: id, Title: "Old bill", Total: 10, Closed: true,
		Members: []Member{Member{Name: "A", Paid: 10}, Member{Name: "B"}}})
	r := Render(strconv.Itoa(id))
	if !strings.Contains(r, "Read-only archive") || strings.Contains(r, "Settled") {
		t.Fatal("missing history cannot prove a settlement")
	}
	rejects(t, "legacy tab is read-only", func() { RecordRepayment(cross(cur), id, 1, 5, 1) })
	tabs[id-1].Closed = false
	rejects(t, "legacy tab is read-only", func() { UndoPayment(cross(cur), id) })
}

func TestReceiverAuthority(cur realm, t *testing.T) {
	opener := testing.NewUserRealm("g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5")
	alice := testing.NewUserRealm("g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn")
	testing.SetRealm(opener)
	id := OpenTab(cross(cur), "Sunday", 100)
	AddMember(cross(cur), id, "Alice")
	AddMember(cross(cur), id, "Bob")
	rejects(t, "use a separate Gno account", func() { InviteReceiver(cross(cur), id, "Alice", "g1invalid") })
	rejects(t, "use a separate Gno account", func() { InviteReceiver(cross(cur), id, "Alice", string(opener.Address())) })
	InviteReceiver(cross(cur), id, "Bob", string(alice.Address()))
	rejects(t, "account already invited", func() { InviteReceiver(cross(cur), id, "Alice", string(alice.Address())) })
	InviteReceiver(cross(cur), id, "Bob", "")
	InviteReceiver(cross(cur), id, "Alice", string(alice.Address()))
	rejects(t, "accept or clear pending invitations", func() { Pay(cross(cur), id, "Alice", 60) })
	rejects(t, "no pending invitation for this caller", func() { AcceptSeat(cross(cur), id, "Alice") })
	testing.SetRealm(alice)
	AcceptSeat(cross(cur), id, "Alice")
	rejects(t, "only the opener may record changes", func() { Pay(cross(cur), id, "Alice", 60) })
	testing.SetRealm(opener)
	rejects(t, "seat unavailable", func() { InviteReceiver(cross(cur), id, "Alice", "") })
	Pay(cross(cur), id, "Alice", 60)
	Pay(cross(cur), id, "Bob", 40)
	CloseTab(cross(cur), id)
	rejects(t, "only the receiving seat can confirm", func() { RecordRepayment(cross(cur), id, 1, 4, 1) })
	testing.SetRealm(alice)
	RecordRepayment(cross(cur), id, 1, 4, 1)
	rejects(t, "stale event number", func() { RecordRepayment(cross(cur), id, 1, 4, 1) })
	RecordRepayment(cross(cur), id, 1, 6, 2)
	testing.SetRealm(opener)
	rejects(t, "only the receiving seat can confirm", func() { ReverseReceipt(cross(cur), id, 1, 1, 3) })
	testing.SetRealm(alice)
	ReverseReceipt(cross(cur), id, 1, 1, 3)
	rejects(t, "already reversed", func() { ReverseReceipt(cross(cur), id, 1, 1, 4) })
	rejects(t, "unknown receipt", func() { ReverseReceipt(cross(cur), id, 1, 3, 4) })
	rejects(t, "stale event number", func() { RecordRepayment(cross(cur), id, 1, 4, 1) })
	if outstanding(&tabs[id-1]) != 4 || paidTotal(&tabs[id-1]) != 100 {
		t.Fatal("wrong amount after reopening")
	}
	RecordRepayment(cross(cur), id, 1, 4, 4)
	s := Render(strconv.Itoa(id) + "/1")
	if status(&tabs[id-1]) != "Settled" || !strings.Contains(s, "#3 · reversed #1 · -4") || !strings.Contains(s, string(alice.Address())) || !strings.Contains(s, "next 5") {
		t.Fatal("missing journal or authority", s)
	}
	testing.SetRealm(opener)
}

func TestJournalPages(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Friday", 20)
	AddMember(cross(cur), id, "A")
	AddMember(cross(cur), id, "B")
	Pay(cross(cur), id, "A", 20)
	CloseTab(cross(cur), id)
	for n := 1; n <= 10; n++ {
		RecordRepayment(cross(cur), id, 1, 1, n)
	}
	k := strconv.Itoa(id) + "/1"
	if !strings.Contains(Render(k), "page 2 of 2") || strings.Contains(Render(k), "#8 ·") || !strings.Contains(Render(k+"/1"), "#8 ·") || Render(k+"/1000000000") != "Unknown page." {
		t.Fatal("journal pages overlap or skip a receipt")
	}
	ReverseReceipt(cross(cur), id, 1, 3, 11)
	if !strings.Contains(Render(k+"/1"), "#3 · received (reversed)") || outstanding(&tabs[id-1]) != 1 {
		t.Fatal("earlier page must show the correction")
	}
}

func TestExactPairs(t *testing.T) {
	tab := Tab{Total: 40, Members: []Member{Member{Paid: 16}, Member{Paid: 14}, Member{Paid: 6}, Member{Paid: 4}}}
	plan := match(&tab)
	if len(plan) != 2 || plan[0].From != 2 || plan[0].To != 1 || plan[0].Amount != 4 || plan[1].From != 3 || plan[1].To != 0 || plan[1].Amount != 6 {
		t.Fatal("expected two transfers instead of three")
	}
}

func TestAcrossTableSizes(t *testing.T) {
	for size := 2; size <= maxSeats; size++ {
		for trial := 0; trial < 4; trial++ {
			tab := Tab{Members: make([]Member, size)}
			for i := 0; i < size; i++ {
				x := ((i+trial)*37 + i*i*13 + 1) % 71
				tab.Members[i].Paid = x
				tab.Total += x
			}
			tab.Plan = match(&tab)
			if len(tab.Plan) >= size {
				t.Fatal("too many lines")
			}
			for i, r := range tab.Plan {
				if r.From == r.To || r.Amount <= 0 {
					t.Fatal("invalid transfer")
				}
				tab.Plan[i].Received = r.Amount
			}
			for i := range tab.Members {
				if remainingBalance(&tab, i) != 0 {
					t.Fatal("balance left over")
				}
			}
		}
	}
}
