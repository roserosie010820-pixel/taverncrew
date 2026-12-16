// Package taverncrew_v3 records equal shares, venue contributions and repayments.
// No bank or token transfer is performed by this realm.
package taverncrew_v3

import (
	"crypto/bech32"
	"strconv"
	"strings"
)

const maxSeats = 32
const maxPayments = 128

type Member struct {
	Name     string
	Paid     int
	Receiver address
	Accepted bool
}

type payment struct {
	Seat   int
	Amount int
}

// A reversal points at the earlier receipt. No event is edited in place.
type event struct {
	Amount   int
	Reverses int
}

type transfer struct {
	From, To int
	Amount   int
	Received int
	Journal  []event
	Voided   []bool // derived index for constant-time duplicate checks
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

// InviteReceiver is optional. A pending invitation may be corrected or
// cleared with an empty string. An accepted seat cannot be reassigned.
func InviteReceiver(cur realm, tabID int, name, account string) {
	t := open(tabID, cur.Previous().Address())
	i := seat(t, label(name, 32))
	if i < 0 || t.Members[i].Accepted || len(t.Payments) != 0 {
		panic("seat unavailable")
	}
	if account != "" {
		hrp, raw, err := bech32.DecodeToBase256(account)
		if err != nil || hrp != "g" || len(raw) != 20 || account != strings.ToLower(account) || account == string(t.Owner) {
			panic("use a separate Gno account")
		}
		for j, m := range t.Members {
			if j != i && string(m.Receiver) == account {
				panic("account already invited")
			}
		}
	}
	t.Members[i].Receiver = address(account)
}

// AcceptSeat binds only the invited caller. This acknowledges the seat,
// not the expenses, the off-chain identity or any transfer of funds.
func AcceptSeat(cur realm, tabID int, name string) {
	if tabID < 1 || tabID > len(tabs) {
		panic("tab not found")
	}
	t := &tabs[tabID-1]
	i := seat(t, label(name, 32))
	if t.Owner == "" || t.Closed || len(t.Payments) != 0 || i < 0 || t.Members[i].Accepted || t.Members[i].Receiver == "" || t.Members[i].Receiver != cur.Previous().Address() {
		panic("no pending invitation for this caller")
	}
	t.Members[i].Accepted = true
}

// Pay logs a contribution to the venue. Check the remaining balance before addition.
func Pay(cur realm, tabID int, name string, amount int) {
	t := open(tabID, cur.Previous().Address())
	if len(t.Payments) == 0 {
		for _, m := range t.Members {
			if m.Receiver != "" && !m.Accepted {
				panic("accept or clear pending invitations")
			}
		}
	}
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
	// Clear exact pairs first. This can remove a transfer without a
	// combinatorial search. Seat order is the stable tie-breaker.
	for i, b := range balances {
		if b < 0 {
			for j, c := range balances {
				if c == -b {
					plan = append(plan, transfer{From: i, To: j, Amount: c})
					balances[i] = 0
					balances[j] = 0
					break
				}
			}
		}
	}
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

// Sequence numbers are local to a line. A retried request cannot count
// twice, even after a later reversal restores the same outstanding amount.
func writableLine(id, line, next int, caller address) *transfer {
	if id < 1 || id > len(tabs) {
		panic("tab not found")
	}
	t := &tabs[id-1]
	if t.Owner == "" {
		panic("legacy tab is read-only")
	}
	if !t.Closed {
		panic("close the venue bill first")
	}
	if line < 1 || line > len(t.Plan) {
		panic("unknown repayment line")
	}
	r := &t.Plan[line-1]
	m := t.Members[r.To]
	if m.Accepted {
		if m.Receiver != caller {
			panic("only the receiving seat can confirm")
		}
	} else if t.Owner != caller {
		panic("only the opener may record changes")
	}
	if next != len(r.Journal)+1 {
		panic("stale event number")
	}
	return r
}

func RecordRepayment(cur realm, tabID, line, amount, next int) {
	r := writableLine(tabID, line, next, cur.Previous().Address())
	if amount <= 0 || amount > r.Amount-r.Received {
		panic("repayment outside the outstanding balance")
	}
	r.Journal = append(r.Journal, event{Amount: amount})
	r.Voided = append(r.Voided, false)
	r.Received += amount
}

// ReverseReceipt cancels one live receipt. Its original and correction
// stay visible, including when the correction reopens a settled balance.
func ReverseReceipt(cur realm, tabID, line, original, next int) {
	r := writableLine(tabID, line, next, cur.Previous().Address())
	if original < 1 || original > len(r.Journal) || r.Journal[original-1].Reverses != 0 {
		panic("unknown receipt")
	}
	if r.Voided[original-1] {
		panic("already reversed")
	}
	r.Voided[original-1] = true
	r.Voided = append(r.Voided, false)
	amount := r.Journal[original-1].Amount
	r.Journal = append(r.Journal, event{Amount: -amount, Reverses: original})
	r.Received -= amount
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
		parts := strings.Split(key, "/")
		id, err := strconv.Atoi(parts[0])
		if err != nil || id < 1 || id > len(tabs) {
			return "# TavernCrew\n\nTab not found. Use a numeric tab ID."
		}
		if len(parts) > 1 {
			return journal(&tabs[id-1], parts)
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
	s += "Recorder `" + string(t.Owner) + "` · Records venue payments. Accepted receivers control their own receipts.\n\n"
	if len(t.Members) == 0 {
		return s + "Seat everyone with AddMember before recording the first payment."
	}
	s += "Member | Share | Paid to venue | Paid − share\n---|---:|---:|---:\n"
	for i, m := range t.Members {
		share := shareOf(t, i)
		s += m.Name + " | " + strconv.Itoa(share) + " | " + strconv.Itoa(m.Paid) + " | " + strconv.Itoa(m.Paid-share) + "\n"
	}
	s += "\nExtra units go to the earliest seats. Differences above exclude repayments.\n\n"
	for _, m := range t.Members {
		if m.Receiver != "" {
			state := "Invited"
			if m.Accepted {
				state = "Accepted"
			}
			s += state + " · " + m.Name + " · `" + string(m.Receiver) + "`\n\n"
		}
	}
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
		s += strconv.Itoa(i+1) + ". " + t.Members[r.From].Name + " → " + t.Members[r.To].Name + " · **" + strconv.Itoa(r.Amount) + "** · received " + strconv.Itoa(r.Received) + " · left " + strconv.Itoa(r.Amount-r.Received) + " · " + authority(t, r) + " · next " + strconv.Itoa(len(r.Journal)+1) + " · history `" + strconv.Itoa(t.ID) + "/" + strconv.Itoa(i+1) + "`\n"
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
	return s + "\nUse RecordRepayment(tabID, line, amount, next) or ReverseReceipt(tabID, line, original, next). These are reports of off-chain payments. No funds move."
}

func authority(t *Tab, r transfer) string {
	if t.Members[r.To].Accepted {
		return "receiver only"
	}
	return "opener only"
}

// Render("tab/line[/page]") reads at most eight events. Event numbers
// count up from one. Explicit pages stay stable as new events arrive.
func journal(t *Tab, parts []string) string {
	line, err := strconv.Atoi(parts[1])
	if err != nil || line < 1 || line > len(t.Plan) || len(parts) > 3 || t.Owner == "" {
		return "Unknown repayment line."
	}
	r := t.Plan[line-1]
	n := len(r.Journal)
	pages := 1
	if n > 0 {
		pages = 1 + (n-1)/8
	}
	page := pages
	if len(parts) == 3 {
		page, err = strconv.Atoi(parts[2])
		if err != nil || page < 1 || page > pages {
			return "Unknown page."
		}
	}
	who := t.Owner
	if t.Members[r.To].Accepted {
		who = t.Members[r.To].Receiver
	}
	s := "## Tab " + parts[0] + " · line " + parts[1] + " · " + t.Members[r.From].Name + " → " + t.Members[r.To].Name + "\n\n"
	s += authority(t, r) + " · `" + string(who) + "` · page " + strconv.Itoa(page) + " of " + strconv.Itoa(pages) + " · next " + strconv.Itoa(n+1) + "\n\n"
	for i := (page - 1) * 8; i < n && i < page*8; i++ {
		e := r.Journal[i]
		kind := "received"
		if r.Voided[i] {
			kind = "received (reversed)"
		}
		if e.Reverses != 0 {
			kind = "reversed #" + strconv.Itoa(e.Reverses)
		}
		s += "- #" + strconv.Itoa(i+1) + " · " + kind + " · " + strconv.Itoa(e.Amount) + "\n"
	}
	return s
}
