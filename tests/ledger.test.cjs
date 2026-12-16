'use strict';
// Run with `node --test tests/ledger.test.cjs`. No packages or RPC needed.
const test = require('node:test');
const assert = require('node:assert/strict');
const {derive, make, sample, migrate, parseOnyx} = require('../preview/ledger.js');
test('whole units are conserved through full repayment, 2–6 seats', () => {
  let seed = 1216;
  const roll = n => (seed = Math.imul(seed,1664525)+1013904223 >>> 0) % n;
  for(let seats=2; seats<=6; seats++) for(let trial=0;trial<1000;trial++) {
    const names='ABCDEF'.slice(0,seats).split('');
    const total=trial===0 ? 99999999 : trial<30 ? trial : 1+roll(1000000);
    let left=total; const payments=[];
    names.forEach((_,i)=>{const n=i===seats-1?left:roll(left+1); if(n) payments.push([i,n]); left-=n;});
    const t=make('Table',total,names,payments);t.closed=true;
    const {shares,lines}=derive(t);
    assert.equal(shares.reduce((a,b)=>a+b,0),total);
    assert.ok(Math.max(...shares)-Math.min(...shares)<=1 && lines.length<seats);
    for(const [i,r] of lines.entries()) {
      assert.ok(r.sum>0 && r.from!==r.to);
      t.events.push({line:i,actor:-1,amount:r.sum,seq:1});
    }
    assert.deepEqual(derive(t).net,names.map(()=>0));assert.ok(derive(t).settled);
  }
});
test('legacy migration preserves line identity when a better route exists',()=>{
  const t=sample('four');
  const legacy=migrate({version:2,mode:'new',tableName:t.title,names:t.names,bill:t.bill,historyList:t.payments,closed:true,receipts:[{i:0,v:3}]});
  const first=derive(legacy).lines[0];
  assert.deepEqual([first.from,first.to,first.due],[2,0,1]);
  assert.deepEqual(derive(t).lines.map(r=>[r.from,r.to,r.sum]),[[2,1,4],[3,0,6]]);
  assert.equal(derive(t).saved,1);
});
test('partial receipt, retry, wrong actor, reversal and stale retry',()=>{
  const t=sample('guest');t.closed=true;
  const e={line:0,seq:1,amount:4,actor:0};
  t.events=[{...e,actor:-1}];assert.throws(()=>derive(t),/assigned/);
  t.events=[e];assert.equal(derive(t).due,6);
  t.events.push(e);assert.throws(()=>derive(t),/changed/);
  t.events[1]={...e,seq:2,amount:6};assert.ok(derive(t).settled);
  t.events.push({...e,seq:3,amount:-4,reverse:1});assert.deepEqual(derive(t).net,[4,-4]);
  t.events.push({...e,seq:4,amount:-4,reverse:1});assert.throws(()=>derive(t),/reversal/);
  t.events[3]=e;assert.throws(()=>derive(t),/changed/);
});
test('reject malformed payments, seats, titles and invalid history',()=>{
  const t=sample('dinner');
  for(const bad of [{payments:[[0,-1]]},{payments:[[0,101]]},{payments:[[4,1]]},{bill:NaN},{bill:0},{title:'<tag>'},{names:['A','a']},{names:['A','B\u202e']},{payments:[],closed:true},{events:[{}]},{receiver:2}]) assert.throws(()=>derive({...t,...bad}));
});
test('node receipt must agree on amounts, shares, identity, and status',()=>{
  const text='# TavernCrew — split the bill, keep the peace\n\n## Tab 1: demo dinner — total 100, paid 100 (settled)\n\n| member | share | paid | balance |\n|---|---|---|---|\n| alice | 50 | 60 | 10 |\n| bob | 50 | 40 | -10 |\n\nBuilt on gno.land\n';
  const wrap=(s,Error=null)=>({result:{response:{ResponseBase:{Error,Data:Buffer.from(s).toString('base64')}}}});
  assert.equal(derive(parseOnyx(wrap(text)).tab).due,10);
  for(const s of [text.replace('60','62'),text.replace('50','51'),text.replace('-10','10'),text.replace('bob','eve'),text.replace('settled','open'),text+text,'']) assert.throws(()=>parseOnyx(wrap(s)));
  assert.throws(()=>parseOnyx(wrap(text,'RPC error')));
});
