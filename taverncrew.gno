// Package taverncrew records equal shares, venue contributions and repayments.
// No bank or token transfer is performed by this realm.
package taverncrew

import (
	"strconv"
	"strings"
)

const maxSeats = 32
const maxPayments = 128

type Member struct {
	Name string
	Paid int
}

type payment struct {
	Seat   int
	Amount int
}

type transfer struct {
	From, To int
	Amount   int
	Received int
}

type Tab struct {
	ID       int
	Title    string
	Total    int
	Members  []Member
	Closed   bool
	Owner    address
	Payments []payment
	Plan     []transfer
}

var tabs []Tab

// OpenTab starts a public tab, in whole units chosen by the table.
func OpenTab(cur realm, title string, total int) int {
	if total <= 0 {
		panic("total must be positive")
	}
	id := len(tabs) + 1
	title = label(title, 64)
	tabs = append(tabs, Tab{ID: id, Owner: cur.Previous().Address(), Title: title, Total: total})
	return id
}

// Reject characters that can break a Markdown row or disguise an amount.
func label(raw string, limit int) string {
	v := strings.TrimSpace(raw)
	if v == "" || len(v) > limit {
		panic("empty or long label")
	}
	for _, c := range v {
		if c < 32 || (c >= 127 && c <= 159) || (c >= 0x200b && c <= 0x200f) || (c >= 0x2028 && c <= 0x202e) || (c >= 0x2066 && c <= 0x2069) || strings.ContainsRune("|<>[]*_`~&\\", c) {
			panic("invalid label character")
		}
	}
	return v
}

func owned(id int, who address) *Tab {
	if id < 1 || id > len(tabs) {
		panic("tab not found")
	}
	t := &tabs[id-1]
	if t.Owner == "" {
		panic("legacy tab is read-only")
	}
	if t.Owner != who {
		panic("only the opener may record changes")
	}
	return t
}

func open(id int, who address) *Tab {
	t := owned(id, who)
	if t.Closed {
		panic("venue bill closed")
	}
	return t
}

func seat(t *Tab, name string) int {
	key := strings.ToLower(name)
	for i, m := range t.Members {
		if strings.ToLower(m.Name) == key {
			return i
		}
	}
	return -1
}

// AddMember seats someone before any contribution. Seating order breaks ties.
func AddMember(cur realm, tabID int, name string) {
	t := open(tabID, cur.Previous().Address())
	if len(t.Payments) > 0 {
		panic("undo contributions before changing seats")
	}
	if len(t.Members) >= maxSeats {
		panic("table full")
	}
	name = label(name, 32)
	if seat(t, name) >= 0 {
		panic("member already seated")
	}
	t.Members = append(t.Members, Member{Name: name})
}

// Pay logs a contribution to the venue. Check the remaining balance before addition.
func Pay(cur realm, tabID int, name string, amount int) {
	t := open(tabID, cur.Previous().Address())
	if amount <= 0 || amount > t.Total-paidTotal(t) {
		panic("amount outside the outstanding balance")
	}
	if len(t.Payments) >= maxPayments {
		panic("payment limit reached")
	}
	i := seat(t, label(name, 32))
	if i < 0 {
		panic("member not seated")
	}
	t.Payments = append(t.Payments, payment{Seat: i, Amount: amount})
	t.Members[i].Paid += amount
}

// UndoPayment corrects the last contribution while the bill is open.
func UndoPayment(cur realm, tabID int) {
	t := open(tabID, cur.Previous().Address())
	i := len(t.Payments) - 1
	if i < 0 {
		panic("no contribution to undo")
	}
	last := t.Payments[i]
	t.Members[last.Seat].Paid -= last.Amount
	t.Payments = t.Payments[:i]
}

func paidTotal(t *Tab) int {
	n := 0
	for _, m := range t.Members {
		n += m.Paid
	}
	return n
}

func shareOf(t *Tab, i int) int {
	n := len(t.Members)
	base := t.Total / n
	if i < t.Total%n {
		base++
	}
	return base
}

// Only called on fully funded bills. The balances sum to zero. Each step
// extinguishes at least one balance, yielding at most seats-1 transfers.
func match(t *Tab) []transfer {
	balances := make([]int, len(t.Members))
	for i, m := range t.Members {
		balances[i] = m.Paid - shareOf(t, i)
	}
	var plan []transfer
	j := 0
	for i := 0; i < len(balances); i++ {
		for balances[i] < 0 {
			for balances[j] <= 0 {
				j++
			}
			amount := -balances[i]
			if amount > balances[j] {
				amount = balances[j]
			}
			plan = append(plan, transfer{From: i, To: j, Amount: amount})
			balances[i] += amount
			balances[j] -= amount
		}
	}
	return plan
}

// CloseTab freezes contributions and creates a stable repayment schedule.
func CloseTab(cur realm, tabID int) {
	t := open(tabID, cur.Previous().Address())
	if paidTotal(t) != t.Total {
		panic("venue bill not fully paid")
	}
	t.Plan = match(t)
	t.Closed = true
}

// RecordRepayment logs a separate off-chain payment against a numbered line.
// It leaves the venue contributions and original repayment plan intact.
func RecordRepayment(cur realm, tabID, line, amount int) {
	t := owned(tabID, cur.Previous().Address())
	if !t.Closed {
		panic("close the venue bill first")
	}
	if line < 1 || line > len(t.Plan) {
		panic("unknown repayment line")
	}
	r := &t.Plan[line-1]
	if amount <= 0 || amount > r.Amount-r.Received {
		panic("repayment outside the outstanding balance")
	}
	r.Received += amount
}

func outstanding(t *Tab) int {
	left := 0
	for _, r := range t.Plan {
		left += r.Amount - r.Received
	}
	return left
}

// The original contribution difference stays fixed. Repayments reduce the
// amount still owed without rewriting what the table paid to the venue.
func remainingBalance(t *Tab, seat int) int {
	balance := t.Members[seat].Paid - shareOf(t, seat)
	for _, r := range t.Plan {
		if r.From == seat {
			balance += r.Received
		}
		if r.To == seat {
			balance -= r.Received
		}
	}
	return balance
}

// Render shows a bounded index or one complete receipt by decimal tab ID.
func Render(path string) string {
	key := strings.Trim(path, "/ ")
	if len(tabs) == 0 {
		return "# TavernCrew\n\nOpen a tab with OpenTab(title, total). Use aliases and a single unit, such as cents. Records are public. No funds move."
	}
	if key != "" {
		id, err := strconv.Atoi(key)
		if err != nil || id < 1 || id > len(tabs) {
			return "# TavernCrew\n\nTab not found. Use a numeric tab ID."
		}
		return receipt(&tabs[id-1])
	}
	s := "# TavernCrew · recent tables\n\nUse `Render(\"ID\")` for any receipt. Public records only. No funds move.\n\n"
	for i := len(tabs) - 1; i >= 0 && i >= len(tabs)-8; i-- {
		t := &tabs[i]
		s += "- #" + strconv.Itoa(t.ID) + " · " + t.Title + " · " + status(t) + "\n"
	}
	return s + "\n---\n\n" + receipt(&tabs[len(tabs)-1])
}

func status(t *Tab) string {
	if t.Owner == "" {
		return "Legacy record · repayments unverified"
	}
	if !t.Closed {
		left := t.Total - paidTotal(t)
		if left == 0 {
			return "Venue paid · ready to close"
		}
		return strconv.Itoa(left) + " remaining at venue"
	}
	if outstanding(t) > 0 {
		return "Venue closed · " + strconv.Itoa(outstanding(t)) + " between members"
	}
	return "Settled"
}

func receipt(t *Tab) string {
	s := "## #" + strconv.Itoa(t.ID) + " · " + t.Title + "\n\n**" + status(t) + "** · Venue paid " + strconv.Itoa(paidTotal(t)) + " / " + strconv.Itoa(t.Total) + "\n\n"
	if t.Owner == "" {
		return s + "Read-only archive. The original bill has no verified recorder or repayment history. Check the original receipt before settling."
	}
	s += "Recorder `" + string(t.Owner) + "` · Only this account can edit.\n\n"
	if len(t.Members) == 0 {
		return s + "Seat everyone with AddMember before recording the first payment."
	}
	s += "Member | Share | Paid to venue | Paid − share\n---|---:|---:|---:\n"
	for i, m := range t.Members {
		share := shareOf(t, i)
		s += m.Name + " | " + strconv.Itoa(share) + " | " + strconv.Itoa(m.Paid) + " | " + strconv.Itoa(m.Paid-share) + "\n"
	}
	s += "\nExtra units go to the earliest seats. Differences above exclude repayments.\n\n"
	if !t.Closed {
		if len(t.Payments) > 0 {
			last := t.Payments[len(t.Payments)-1]
			s += "Last payment · " + t.Members[last.Seat].Name + " · " + strconv.Itoa(last.Amount) + ". Use UndoPayment to correct it.\n\n"
		}
		if paidTotal(t) == t.Total {
			return s + "Call CloseTab to freeze the split and see repayments."
		}
		return s + "Use Pay to record contributions. The first payment locks the seats."
	}
	if len(t.Plan) == 0 {
		return s + "Everyone paid their share directly."
	}
	s += "### Between members\n\n"
	for i, r := range t.Plan {
		s += strconv.Itoa(i+1) + ". " + t.Members[r.From].Name + " → " + t.Members[r.To].Name + " · **" + strconv.Itoa(r.Amount) + "** · received " + strconv.Itoa(r.Received) + " · left " + strconv.Itoa(r.Amount-r.Received) + "\n"
	}
	s += "\n### Remaining after repayments\n\nMember | Still to receive | Still to repay\n---|---:|---:\n"
	for i, m := range t.Members {
		balance := remainingBalance(t, i)
		receive, repay := 0, 0
		if balance > 0 {
			receive = balance
		}
		if balance < 0 {
			repay = -balance
		}
		s += m.Name + " | " + strconv.Itoa(receive) + " | " + strconv.Itoa(repay) + "\n"
	}
	return s + "\nRecordRepayment(tabID, line, amount) records an off-chain payment confirmed by its recipient. Contributions remain fixed. No funds move."
}
