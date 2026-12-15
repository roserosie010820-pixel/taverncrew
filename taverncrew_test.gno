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
	if !strings.Contains(Render(strconv.Itoa(id)), "Bob → Alice · **10** · received 4 · left 6") {
		t.Fatal("wrong receipt")
	}
	RecordRepayment(cross(cur), id, 1, 6)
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
func TestOverpay(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Lunch", 10)
	AddMember(cross(cur), id, "A")
	defer func() {
		if recover() == nil || paidTotal(&tabs[id-1]) != 0 {
			t.Fatal("overpayment accepted")
		}
	}()
	Pay(cross(cur), id, "A", 11)
}
func TestOwner(cur realm, t *testing.T) {
	id := OpenTab(cross(cur), "Tea", 5)
	defer func() {
		if recover() == nil {
			t.Fatal("wrong recorder accepted")
		}
	}()
	owned(id, address(""))
}
