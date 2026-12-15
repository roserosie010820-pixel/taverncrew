package taverncrew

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
	RecordRepayment(cross(cur), id, 1, 4)
	if remainingBalance(&tabs[id-1], 0) != 6 || remainingBalance(&tabs[id-1], 1) != -6 {
		t.Fatal("repayments did not reduce the remaining member balances")
	}
	if !strings.Contains(Render(strconv.Itoa(id)), "Bob → Alice · **10** · received 4 · left 6") {
		t.Fatal("wrong receipt")
	}
	RecordRepayment(cross(cur), id, 1, 6)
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
	rejects(t, msg, func() { RecordRepayment(cross(cur), id, 1, 5) })
	testing.SetRealm(owner)
	RecordRepayment(cross(cur), id, 1, 5)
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
	rejects(t, "close the venue bill first", func() { RecordRepayment(cross(cur), id, 1, 1) })
	CloseTab(cross(cur), id)
	rejects(t, "venue bill closed", func() { UndoPayment(cross(cur), id) })
	RecordRepayment(cross(cur), id, 2, 32)
	rejects(t, "repayment outside the outstanding balance", func() { RecordRepayment(cross(cur), id, 2, 2) })
	rejects(t, "unknown repayment line", func() { RecordRepayment(cross(cur), id, 0, 1) })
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
	rejects(t, "legacy tab is read-only", func() { RecordRepayment(cross(cur), id, 1, 5) })
	tabs[id-1].Closed = false
	rejects(t, "legacy tab is read-only", func() { UndoPayment(cross(cur), id) })
}
