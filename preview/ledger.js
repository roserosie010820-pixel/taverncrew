'use strict';
// The browser never signs or sends a transaction. Both the UI and import path
// rebuild balances from contributions and ordered receipt events on every edit.
const Ledger = (() => {
  const realm = 'gno.land/r/g17stqn4r64yltmyvmdwz63ml8xc80fu33svdwrn/taverncrew';
  const endpoint = 'https://rpc.onyx.testnets.gno.land/abci_query?' + new URLSearchParams({
    path: '"vm/qrender"', data: '0x' + Array.from(new TextEncoder().encode(realm + ':'), b => b.toString(16).padStart(2,'0')).join(''), height: '0'
  });
  const integer = (n, lo, hi) => Number.isSafeInteger(n) && n >= lo && n <= hi;
  function check(ok, reason) { if (!ok) throw new Error(reason); }
  function validate(title, bill, people) {
    const size = s => new TextEncoder().encode(s).length;
    check(typeof title === 'string' && title.trim().length && title.length <= 48 && size(title) <= 64 &&
      !/[\u0000-\u001f\u007f-\u009f<>|\[\]*_~&`\\\u200b-\u200f\u2028-\u202e\u2066-\u2069]/u.test(title), 'Use a short title with plain punctuation.');
    check(integer(bill, 1, 99999999), 'Use a whole amount from 1 to 99,999,999.');
    check(Array.isArray(people) && integer(people.length, 2, 6) && people.every(n => typeof n === 'string' && /^[\p{L}\p{N}][\p{L}\p{N} -]{0,11}$/u.test(n) && size(n) <= 32) &&
      new Set(people.map(n => n.trim().toLowerCase())).size === people.length, 'Use 2–6 different names of up to 12 letters or numbers each.');
  }
  function make(title, bill, names, payments = [], receiver = -1) {
    validate(title, bill, names);
    return {title, bill, names, payments, closed:false, receiver, events:[]};
  }
  function sample(key) {
    if (key === 'three') return make('One extra unit',101,['Alice','Bob','Cy'],[[0,70],[1,31]]);
    if (key === 'four') return make('Four at the bar',40,['Alice','Bob','Cy','Dee'],[[0,16],[1,14],[2,6],[3,4]]);
    if (key === 'guest') return make('Alice confirms',100,['Alice','Bob'],[[0,60],[1,40]],0);
    return make('Dinner for two',100,['Alice','Bob'],[[0,60],[1,40]]);
  }
  function match(deltas, exact) {
    const remaining = deltas.slice(), lines = [];
    function pair(from,to) {
      const sum = Math.min(-remaining[from],remaining[to]);
      remaining[from] += sum;
      remaining[to] -= sum;
      lines.push({from,to,sum,due:sum,log:[]});
    }
    if (exact) remaining.forEach((d,i) => {
      if (d >= 0) return;
      const j = remaining.indexOf(-d);
      if (j >= 0) pair(i,j);
    });
    for (let i=0; i<remaining.length; i++) {
      while (remaining[i] < 0) {
        const j = remaining.findIndex(n => n > 0);
        check(j >= 0,'Unbalanced plan.');
        pair(i,j);
      }
    }
    return lines;
  }
  function derive(tab) {
    const {title,bill,names,payments,closed,receiver,events} = tab;
    validate(title,bill,names);
    check(typeof closed === 'boolean' && integer(receiver,-1,names.length-1) && Array.isArray(payments) && payments.length <= 128 && Array.isArray(events), 'Invalid table data.');
    const paid = names.map(() => 0), shares = names.map((_,i) => Math.floor(bill/names.length) + Number(i < bill % names.length));
    let left = bill;
    for (const p of payments) {
      check(Array.isArray(p) && p.length === 2 && integer(p[0],0,names.length-1) && integer(p[1],1,left),'Invalid contribution.');
      paid[p[0]] += p[1]; left -= p[1];
    }
    check((!closed || !left) && (closed || !events.length),'Invalid venue status.');
    const delta = paid.map((p,i) => p-shares[i]);
    const lines = left ? [] : match(delta, !tab.legacy);
    const net = delta.slice();
    for (const e of events) {
      check(e && integer(e.line,0,lines.length-1),'Unknown line.');
      const row = lines[e.line], {log} = row;
      check(e.seq === log.length+1,'Receipt changed. Review the balance again.');
      check(e.actor === (receiver === row.to ? receiver : -1),'Only the assigned receiver can change this line.');
      if (e.reverse !== undefined) {
        check(integer(e.reverse,1,log.length),'Unknown receipt.');
        const original = log[e.reverse-1];
        check(!original.reverse && !original.voided && e.amount === -original.amount,'Invalid reversal.');
        original.voided = true;
      } else check(integer(e.amount,1,row.due),'Enter a positive whole amount up to the balance.');
      log.push({...e});
      row.due -= e.amount; net[row.from] += e.amount; net[row.to] -= e.amount;
    }
    const due = lines.reduce((v,l)=>v+l.due,0);
    const saved = left || tab.legacy ? 0 : match(delta,false).length-lines.length;
    return {left,paid,shares,delta,lines,net,due,saved,settled:closed && due === 0};
  }
  function migrate(data) {
    check(data?.version === 2 && Array.isArray(data.historyList) && Array.isArray(data.receipts) && ['dinner','three','new'].includes(data.mode),'Invalid earlier version.');
    const tab = make(data.tableName,data.bill,data.names,data.historyList);
    tab.closed = data.closed;
    // Old receipts refer to the old line order. Preserve it on closed bills.
    if (tab.closed) tab.legacy = true;
    const counters = new Map();
    for (const e of data.receipts) {
      const seq = (counters.get(e.i) || 0)+1;
      tab.events.push({line:e.i,amount:e.v,seq,actor:-1}); counters.set(e.i,seq);
    }
    derive(tab);
    return tab;
  }
  // Parse exactly one legacy receipt. Never mount network Markdown as HTML.
  // Title, seat order, arithmetic and recorded data must all match the sample.
  function parseOnyx(json) {
    const base = json?.result?.response?.ResponseBase;
    check(!json?.error && base?.Error === null && typeof base.Data==='string' && base.Data.length < 1500000,'Onyx returned no usable receipt.');
    const text = new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(atob(base.Data),c=>c.charCodeAt(0))).replaceAll('\r','');
    const section = text.split('\n## Tab ');
    check(section[0].startsWith('# TavernCrew —') && section.filter(s=>s.startsWith('1: ')).length===1,'Tab 1 could not be identified.');
    const raw = section[1].split('\nBuilt on gno.land')[0].trim();
    const lines = raw.split('\n').filter(Boolean);
    const header = /^1: demo dinner — total (\d+), paid (\d+) \(settled\)$/.exec(lines[0]);
    check(header && lines.length === 5 && lines[1]==='| member | share | paid | balance |' && lines[2]==='|---|---|---|---|','The original receipt has changed.');
    const rows = lines.slice(3).map(x=>/^\| ([a-z]+) \| (\d+) \| (\d+) \| (-?\d+) \|$/.exec(x));
    check(rows.every(Boolean),'The original seats have changed.');
    const tab = make('Onyx #1 · local copy',Number(header[1]),rows.map(r=>r[1]),rows.map((r,i)=>[i,Number(r[3])]));
    tab.closed = true;
    const calc = derive(tab);
    check(Number(header[2])===tab.bill && tab.bill===100 && tab.names.join(',')==='alice,bob' && calc.paid.join(',')==='60,40' &&
      rows.every((r,i)=>Number(r[2])===calc.shares[i] && Number(r[4])===calc.delta[i]), 'The amounts differ from the published dinner.');
    return {raw:'## Tab '+raw,tab};
  }
  return {make,derive,sample,migrate,parseOnyx,realm,endpoint,integer};
})();
if (typeof module !== 'undefined') module.exports = Ledger;
