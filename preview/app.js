'use strict';
const $ = id => document.getElementById(id);
const escapeText = s => String(s).replace(/[&<>"']/g, c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const fmt = n => n.toLocaleString('en-US');
const signed = n => n>0 ? '+'+fmt(n) : n<0 ? '−'+fmt(-n) : '0';
const key = 'taverncrew.book.v3';
const oldKey = 'taverncrew.receipt.v2';
const dialog = $('modal');
let book, snapshot = null, unsaved = '', selected = 0, actor = -1, request;
const current = () => book.tabs[book.active];
function openPanel(kicker, heading, content) {
  $('kicker').textContent = kicker;
  $('heading').textContent = heading;
  $('body').innerHTML = content;
  if (!dialog.open) dialog.showModal();
  dialog.scrollTop = 0;
}
function alertSave(text) {
  unsaved = text;
  $('warning').hidden = false;
  $('warning').textContent = text + ' Changes stay in this window. Export a receipt before leaving.';
  $('save').textContent = 'Unsaved';
}
function save() {
  if (unsaved) return;
  try {
    if (localStorage.getItem(key) !== snapshot) {
      alertSave('Another window changed your tabs. Reload for its version.'); return;
    }
    const data = JSON.stringify(book);
    localStorage.setItem(key,data); snapshot = data;
    $('save').textContent = 'Saved in this browser';
  } catch { alertSave('Storage unavailable or full.'); }
}
function restore() {
  let earlier;
  try {
    snapshot = localStorage.getItem(key);
    if (snapshot !== null) {
      const data = JSON.parse(snapshot);
      if (data?.version !== 3 || !Array.isArray(data.tabs) || !Ledger.integer(data.active,0,data.tabs.length-1)) throw new Error();
      data.tabs.forEach(Ledger.derive);
      book = data; $('save').textContent = 'Restored from this browser'; return;
    }
    earlier = localStorage.getItem(oldKey);
    if (earlier !== null) {
      book = {version:3,active:0,tabs:[Ledger.migrate(JSON.parse(earlier))]};
      save(); if (!unsaved) $('save').textContent = 'Copied your earlier tab. Original kept.'; return;
    }
  } catch {
    if (snapshot !== null) alertSave('Your saved book is unreadable. The original has been left intact.');
    else if (earlier != null) alertSave('Your earlier tab could not be read. The original has been left intact.');
    else alertSave('Storage is unavailable.');
  }
  book = {version:3,active:0,tabs:[Ledger.sample('dinner')]}; save();
}
function edit(change, message, focusId) {
  const updated = structuredClone(current());
  try { change(updated); Ledger.derive(updated); }
  catch (err) { $('msg').textContent = err.message; return; }
  book.tabs[book.active] = updated;
  save(); draw(message);
  if (focusId) $(focusId)?.focus({preventScroll:true});
}
function activate(i) {
  if (dialog.open) dialog.close();
  book.active = i; selected = 0; actor = -1;
  save(); draw(''); window.scrollTo(0,0);
}
function add(tab) {
  Ledger.derive(tab); book.tabs.push(tab); activate(book.tabs.length-1);
}
function showTabs() {
  openPanel('Saved here','My tabs',`<div class="list">${book.tabs.map((t,i)=>{
    const d = Ledger.derive(t);
    const state = d.settled?'Settled':t.closed ? fmt(d.due)+' to repay' : d.left ? fmt(d.left)+' at venue' : 'Ready to close';
    return `<button data-tab="${i}" aria-pressed="${i===book.active}"><span class="micro">#${i+1}</span><span><b>${escapeText(t.title)}</b><small>${fmt(t.bill)} total · ${t.names.length} seats · ${state}</small></span>${icon(i===book.active?'check':'arrow')}</button>`;
  }).reverse().join('')}</div><p>Every new tab and example keeps a separate receipt on this device.</p><button class="primary" id="another">${icon('plus')} New tab</button>`);
  $('another').onclick = newTab;
  for (const b of dialog.querySelectorAll('[data-tab]')) b.onclick=()=>activate(Number(b.dataset.tab));
}
function newTab() {
  openPanel('Local ledger','Open a tab',`<form id="create">
    <label>Tab name<input id="title" maxlength="48" value="Friday dinner" required></label>
    <label>Bill in whole units<input id="total" inputmode="numeric" maxlength="8" value="100" required></label>
    <label>Names in seat order<input id="names" maxlength="110" value="Alice, Bob" required></label>
    <p>Separate 2–6 aliases with commas. Use one unit, such as cents. Earlier seats take the extra units.</p>
    <label class="tick"><input type="checkbox" id="guest"> Simulate the first seat confirming their own receipts</label>
    <p class="error" role="alert" id="issue"></p><button class="primary">Open empty tab ${icon('arrow')}</button></form>`);
  $('title').select();
  $('create').onsubmit = e => {
    e.preventDefault();
    try {
      const names = $('names').value.split(/[,，]/).map(n=>n.trim());
      add(Ledger.make($('title').value.trim(),amount($('total')),names,[],$('guest').checked?0:-1));
    } catch (error) { $('issue').textContent = error.message; }
  };
}
function amount(input) { return /^\d{1,8}$/.test(input.value.trim()) ? Number(input.value) : NaN; }
function amountField(value,id='amount') {
  return `<input id="${id}" aria-label="Whole amount" type="text" maxlength="8" inputmode="numeric" value="${value}" autocomplete="off" required>`;
}
function label(t,i) { return escapeText(t.names[i]); }
function pair(t,r) { return `${label(t,r.from)} <span class="arrow">→</span> ${label(t,r.to)}`; }
function person(tab,i) { return `<div class="person">${portrait(i)}<b>${label(tab,i)}</b></div>`; }
function scene(t,d,r) {
  if (r && !d.settled) return `<div class="pair">${person(t,r.from)}<div class="sum" style="--digits:${String(fmt(r.due)).length}"><strong>${fmt(r.due)}</strong><svg aria-hidden="true" viewBox="0 0 160 17" width="160" height="17"><path fill="currentColor" d="M0 8 144 7 142 1 160 8 142 16 144 10Z"/><path fill="currentColor" d="m14 4 4 4-4 5-4-5Z"/></svg><span>${t.closed?'left to repay':'to repay'}</span></div>${person(t,r.to)}</div>`;
  if (d.left) return `<div class="center-stat">${flourish()}<strong>${fmt(d.left)}</strong><span>left at the tavern</span></div>`;
  return `<div class="cheers"><img src="mug.svg" alt=""><img src="mug.svg" alt="">${flourish()}</div>`;
}
function draw(message='') {
  const t = current(), d = Ledger.derive(t);
  if (!d.lines[selected]?.due) selected = Math.max(0,d.lines.findIndex(l=>l.due));
  const line = d.lines[selected];
  $('count').textContent = book.tabs.length;
  $('msg').textContent = message;
  for (const [i,step] of [...$('steps').children].entries()) {
    const phase = d.settled?2:t.closed?1:0;
    step.setAttribute('aria-current',phase===i?'step':'false');
    step.classList.toggle('done',i<phase);
  }
  $('scene').innerHTML = scene(t,d,line);
  const undo = t.payments.length?`<button type="button" id="undo" class="bare">${icon('undo')} Undo last</button>`:'';
  if (d.left) {
    const last = t.payments.at(-1);
    $('action').innerHTML = `<h1>Who paid the tavern?</h1><p>${last?`${label(t,last[0])} paid ${fmt(last[1])}. `:''}Record what each person contributed.</p>
      <form id="pay" class="row"><select aria-label="Paid by" id="payer">${t.names.map((n,i)=>`<option value="${i}">${escapeText(n)}</option>`).join('')}</select>${amountField(d.left)}<button class="bright">Add payment</button></form>${undo}`;
    $('payer').value = last?String((last[0]+1)%t.names.length):'0';
    $('pay').onsubmit = e => {
      e.preventDefault(); const n=amount($('amount')), seat=Number($('payer').value);
      if (!Ledger.integer(n,1,d.left)) { $('msg').textContent=`Use 1 to ${fmt(d.left)} whole units.`; return; }
      if (t.payments.length>=128 || (t.payments.length===127 && n!==d.left)) { $('msg').textContent='Combine payments or use the last slot for the full balance.'; return; }
      edit(x=>x.payments.push([seat,n]),'',n===d.left?'close':'payer');
    };
  } else if (!t.closed) {
    const explanation = !line ? 'Everybody paid their share. Close the bill to finish.' : d.saved>0 ? `Matching equal balances first takes ${d.lines.length} transfers instead of ${d.lines.length+d.saved}.` : d.lines.length>1 ? `${fmt(d.due)} still to repay across ${d.lines.length} transfers. Close the bill to track them.` : `${label(t,line.from)} owes ${label(t,line.to)} ${fmt(line.due)}. Close the bill to lock the split.`;
    $('action').innerHTML = `<h1>The tavern is paid.</h1><p>${explanation}</p><div class="row"><button class="bright" id="close">Close bill ${icon('arrow')}</button>${undo}</div>`;
    $('close').onclick = () => edit(x=>{x.closed=true;},'','amount');
  } else if (d.settled) {
    $('action').innerHTML = `<h1>Everyone’s square.</h1><p>${fmt(t.bill)} to the tavern. ${d.lines.length?'All repayments recorded.':'No repayments needed.'}</p><div class="row"><button class="bright" id="finish">${icon('down')} Save receipt</button><button class="bare" id="correct">Review history</button></div>`;
    $('finish').onclick=download; $('correct').onclick=showHistory;
  } else {
    const receiver = t.receiver===line.to;
    const canWrite = actor === (receiver ? line.to : -1);
    const switchTo = receiver ? line.to : -1;
    const role = actor<0 ? 'opener' : label(t,actor);
    const which = d.lines.length > 1 ? `<div class="chooser">${d.lines.map((r,i)=>r.due?`<button data-line="${i}" aria-pressed="${i===selected}">${pair(t,r)} · ${fmt(r.due)}</button>`:'').join('')}</div>` : '';
    $('action').innerHTML = `<h1>${canWrite?'Record a repayment':'Waiting for '+(receiver?label(t,line.to):'the opener')}</h1>
      <p>${t.receiver>=0?`Simulating ${role}. `:''}${canWrite?`Enter what ${label(t,line.to)} received from ${label(t,line.from)}.`:`Only ${receiver?label(t,line.to):'the opener'} can confirm this line.`}</p>${which}
      ${canWrite?`<form id="repay" class="row">${amountField(line.due)}<button class="bright">Review ${icon('arrow')}</button></form>`:`<button id="role" class="bright">Simulate ${switchTo<0?'opener':label(t,switchTo)} ${icon('arrow')}</button>`}`;
    for (const b of $('action').querySelectorAll('[data-line]')) b.onclick=()=>{ selected=Number(b.dataset.line); draw(); };
    if (!canWrite) $('role').onclick = () => {actor=switchTo;draw();};
    else $('repay').onsubmit = e => {
      e.preventDefault(); const n = amount($('amount'));
      if (!Ledger.integer(n,1,line.due)) { $('msg').textContent=`Enter 1 to ${fmt(line.due)} whole units.`;return; }
      review(selected,n);
    };
  }
  if ($('undo')) $('undo').onclick=()=>edit(x=>x.payments.pop(),'Last venue payment removed.','amount');
  if ($('amount')) $('amount').onfocus=e=>e.target.select();
  drawPaper(t,d);
}
function drawPaper(t,d) {
  const stamped = !d.left;
  $('bill').innerHTML = `<div class="head"><span class="micro">Local tab № ${String(book.active+1).padStart(3,'0')}</span><span class="micro">${t.names.length} seats</span></div>
    <h2>${escapeText(t.title)}</h2>
    <div class="total ${t.bill>=1000000?'wide-total':''}"><div><span>Paid to venue</span><b>${fmt(t.bill-d.left)} <small>/ ${fmt(t.bill)}</small></b></div>
    ${stamped?`<div class="stamp">${icon('check')} Venue paid</div>`:''}</div>
    <div class="track"><div style="width:${(t.bill-d.left)*100/t.bill}%"></div></div>
    <table class="${t.bill>=1000000?'large':''}" aria-label="Venue contributions"><thead><tr><th>Guest</th><th>Share</th><th>Paid</th><th>Paid − share</th></tr></thead><tbody>
    ${t.names.map((_,i)=>`<tr><th scope="row"><span class="guest">${label(t,i)}${t.receiver===i?icon('shield'):''}</span></th><td>${fmt(d.shares[i])}</td><td>${fmt(d.paid[i])}</td><td class="${d.delta[i]<0?'negative':'positive'}">${signed(d.delta[i])}</td></tr>`).join('')}</tbody></table>
    <p class="note">${t.bill%t.names.length ? `${d.shares.map(fmt).join(' + ')} = ${fmt(t.bill)}. Extra units go to earlier seats.` : `Equal shares · ${fmt(t.bill)} ÷ ${t.names.length} = ${fmt(d.shares[0])} each.`} ${t.receiver>=0?`${label(t,t.receiver)} confirms their own receipts (simulation).`:''}</p>
    <div class="below"><div class="head"><span class="micro">${d.left?'Repayments':t.closed?'Between guests':'After closing'}</span><b>${d.left?'Pending':d.settled?'Settled':fmt(d.due)+' left'}</b></div>
    ${d.left?`<p class="note">Record the last ${fmt(d.left)} before closing.</p>`:!d.lines.length?'<p class="note">No transfers needed.</p>':d.lines.map((r,i)=>`<div class="route"><b>${pair(t,r)}</b><span>${r.log.length?`${fmt(r.sum-r.due)} of ${fmt(r.sum)} received`:''}</span><strong>${r.due?fmt(r.due):'✓'}</strong></div>`).join('')}
    ${t.closed && t.events.length?`<details><summary>Remaining per guest</summary>${t.names.map((n,i)=>`<div class="balance"><b>${escapeText(n)}</b><span>${d.net[i]?`${d.net[i]>0?'Collect':'Repay'} ${fmt(Math.abs(d.net[i]))}`:'Square'}</span></div>`).join('')}</details>`:''}</div>`;
}
function review(i,n,original) {
  const t=current(), r=Ledger.derive(t).lines[i];
  const who = t.receiver===r.to ? r.to : -1;
  const seq = r.log.length+1;
  const event = {line:i, amount:n, seq, actor};
  if (original) event.reverse=original;
  const role = who===-1 ? 'the opener' : label(t,who);
  const headline = original ? `Reverse receipt #${original}?` : `Confirm ${fmt(n)} received?`;
  openPanel(`Local record · Line ${i+1} / Entry ${seq}`,headline,`<div class="review"><b>${pair(t,r)}</b><strong>${signed(n)}</strong></div>
    <p>${fmt(r.due-n)} will remain on this line. ${original?'The original entry stays in the history.':'Only record money already received.'}</p>
    <p>Simulating ${role}. No payment or signature is sent.</p><button class="primary" id="confirm">${original?'Reverse receipt':'Confirm receipt'} ${icon('check')}</button>`);
  $('confirm').onclick = e => {
    e.currentTarget.disabled=true;
    dialog.close(); selected=i;
    if (current()!==t || who!==actor) { draw('Table changed. Check the amount again.'); return; }
    edit(x=>x.events.push(event),original ? `Reversed receipt #${original}. Original kept.`:`Recorded ${fmt(n)} from ${t.names[r.from]}.`);
  };
}
function showHistory() {
  const t=current(), d=Ledger.derive(t);
  const records = t.events.slice().reverse().map(e=>{
    const r=d.lines[e.line], item=r.log[e.seq-1];
    const role = item.actor===-1 ? 'opener' : label(t,item.actor);
    const desc = item.reverse ? `Reversed #${e.reverse}` : item.voided ? 'Reversed' : 'Received';
    const act = item.actor===actor ? 'Reverse' : `Simulate ${role}`;
    return `<div class="record"><div><b>${pair(t,r)} · ${signed(e.amount)}</b><small>Line ${e.line+1} / #${e.seq} · ${desc} · ${role}</small></div>
      ${!item.voided && !item.reverse ? `<button data-correct="${e.line}-${e.seq}">${act}</button>`:''}</div>`;
  }).join('');
  openPanel('Local preview · Audit trail','History',`${t.legacy?'<p>Imported from v2. Original repayment order preserved.</p>':''}
    ${records?'<h3>Repayments</h3>'+records:''}<h3>Venue contributions</h3>${t.payments.map(([seat,n])=>`<div class="record"><b>${label(t,seat)}</b><span>${fmt(n)}</span></div>`).join('') || '<p>No payments yet.</p>'}
    <p>${t.closed?'The venue bill is locked. Corrections add a new entry.':'You can undo the last contribution before closing.'}</p>`);
  for (const b of dialog.querySelectorAll('[data-correct]')) b.onclick=()=>{
    const [i,seq]=b.dataset.correct.split('-').map(Number), item=d.lines[i].log[seq-1];
    if (actor!==item.actor) {actor=item.actor;draw();showHistory();return;}
    review(i,-item.amount,seq);
  };
}
function download() {
  const t=current(),d=Ledger.derive(t);
  const lines=['TavernCrew | Local preview | No funds moved',t.title, `Venue ${t.bill-d.left}/${t.bill} | ${t.closed?'closed':'open'} | whole units`,
    'Names and roles are simulated. This receipt is not proof of payment.', '', 'Guest | Share | Paid | Paid minus share',
    ...t.names.map((n,i)=>[n,d.shares[i],d.paid[i],d.delta[i]].join(' | ')), '', 'Venue contributions', ...t.payments.map(([i,n])=>`${t.names[i]} paid ${n}`),
    '', t.closed?'Repayments':'Preliminary split', ...d.lines.map((r,i)=>`${i+1}. ${t.names[r.from]} -> ${t.names[r.to]} | original ${r.sum} | received ${r.sum-r.due} | left ${r.due}`),
    ...t.events.map(e=>`Line ${e.line+1} #${e.seq} | ${e.reverse?'reversal of #'+e.reverse:'receipt'} | ${e.amount} | ${e.actor===-1?'opener':t.names[e.actor]}`)];
  if(t.closed) lines.push('',`Remaining ${d.due} | positive collects, negative repays`, ...t.names.map((n,i)=>`${n} | ${d.net[i]}`));
  const a=document.createElement('a');
  a.href=URL.createObjectURL(new Blob([lines.join('\n')],{type:'text/plain;charset=utf-8'}));
  a.download=`TavernCrew-${book.active+1}.txt`;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),10000);
}
function showCalls() {
  const tab=current(), calls=makeReplay(tab,false);
  openPanel('Gno · Development only','Replay this tab',`
    ${tab.legacy?'<p>Imported v2 bill. This earlier line order cannot be replayed on v3.</p>':`<p>Compare this receipt with the actual Gno code. Save the test beside <code>taverncrew.gno</code> on the v3 branch and run <code>gno test -v .</code> locally.</p>
    <button class="primary" id="download-test">${icon('down')} Download Gno test</button><p id="replay-status" role="status">Includes this tab’s names and amounts. Uses test accounts only.</p>`}
    <details><summary>View development calls</summary><p>Use the returned tab ID and replace any address placeholder. This version is undeployed.</p>
    <pre id="calltext"></pre><button id="copy">Copy calls</button></details>`);
  $('calltext').textContent=calls;
  if ($('download-test')) $('download-test').onclick=()=>{
    const a=document.createElement('a');
    a.href=URL.createObjectURL(new Blob([makeReplay(tab,true)],{type:'text/plain;charset=utf-8'}));
    a.download='browser_receipt_test.gno'; a.click();setTimeout(()=>URL.revokeObjectURL(a.href),10000);
    $('replay-status').textContent='Test prepared. Run it locally to compare balances and receipts.';
  };
  $('copy').onclick=async()=>{
    try { await navigator.clipboard.writeText(calls); $('copy').textContent='Copied'; }
    catch { const range=document.createRange(); range.selectNodeContents($('calltext')); getSelection().removeAllRanges();getSelection().addRange(range);$('copy').textContent='Selected · Copy manually'; }
  };
}
async function onyx() {
  request?.abort();
  const active = new AbortController(); request=active;
  const timeout = setTimeout(()=>active.abort(),10000);
  const original = `<a class="source" href="https://onyx.testnets.${Ledger.realm}" target="_blank" rel="noopener">View original realm ↗</a>`;
  openPanel('Onyx testnet · Read only','Checking tab #1…',`<p role="status">Reading the public receipt directly from the Onyx node. Your local tables stay on this device.</p>${original}`);
  try {
    const res=await fetch(Ledger.endpoint,{signal:active.signal,credentials:'omit',cache:'no-store',referrerPolicy:'no-referrer',redirect:'error'});
    if(!res.ok) throw new Error('Connection failed.');
    const result=Ledger.parseOnyx(await res.json());
    if(!dialog.open || active!==request) return;
    const split = Ledger.derive(result.tab);
    const time = new Date().toISOString().slice(11,19);
    openPanel('Onyx testnet · Read only','Tab #1 matches',`<div class="proof">${icon('check')} Read at ${time} UTC · Amounts match</div>
      <p>Onyx shows ${label(result.tab,0)} paid ${split.paid[0]} and ${label(result.tab,1)} paid ${split.paid[1]}. The venue received ${result.tab.bill}. The original “settled” label only covers the venue.</p>
      <div class="review"><b>${pair(result.tab,split.lines[0])}</b><strong>${split.due}</strong></div>
      <p>We calculate this difference locally. The original has no repayment history.</p>
      <details><summary>Read the node response</summary><pre id="raw"></pre></details>
      <button class="primary" id="practice">Try repayments on a local copy ${icon('arrow')}</button>${original}`);
    $('raw').textContent=result.raw;
    $('practice').onclick=()=>{ add(result.tab); $('msg').textContent='New local copy. The original is unchanged.'; };
  } catch {
    if(dialog.open && active===request) {
      openPanel('Onyx testnet · Read only','Couldn’t verify tab #1',`<p role="alert">The node is unavailable or the receipt has changed. No local data was used as a substitute.</p><button class="primary" id="retry">Try again</button>${original}`);
      $('retry').onclick=onyx;
    }
  } finally { clearTimeout(timeout); }
}
for (const node of document.querySelectorAll('[data-icon]')) node.innerHTML=icon(node.dataset.icon);
for (const button of document.querySelectorAll('[data-demo]')) button.onclick=()=>{
  const example=Ledger.sample(button.dataset.demo);
  const same=book.tabs.findIndex(t=>JSON.stringify(t)===JSON.stringify(example));
  if (same>=0) activate(same); else add(example);
};
$('dismiss').onclick=()=>dialog.close();
dialog.addEventListener('close',()=>{ if(!dialog.open){request?.abort();request=null;} });
window.addEventListener('storage',e=>{if ((e.key===key || e.key===null) && e.newValue!==snapshot) alertSave('Another window changed your tabs. Reload for its version.');});
$('tabs').onclick=showTabs; $('new').onclick=newTab; $('history').onclick=showHistory;
$('export').onclick=download; $('calls').onclick=showCalls; $('onyx').onclick=onyx;
restore();draw();
