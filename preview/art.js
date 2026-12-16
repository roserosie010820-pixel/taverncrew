'use strict';
const shapes = {
  link:'M8 15l8-8m-5-1 2-2a5 5 0 017 7l-3 3m-4 4-2 2a5 5 0 01-7-7l3-3',
  code:'M7 6l-6 6 6 6m10-12 6 6-6 6M14 4l-4 16',plus:'M4 12h16M12 4v16',x:'M5 5l14 14M19 5 5 19',
  clock:'M4 5v5h5M4 10a9 9 0 119 11 9 9 0 01-9-6m8-8v6l4 2', down:'M12 2v13m-6-6 6 6 6-6M3 15v6h18v-6',
  book:'M5 3h14v18H5q-2 0-2-2V5q0-2 2-2Zm2 0v18m4-13h4m-4 4h3', arrow:'M2 12h19m-7-7 7 7-7 7',
  undo:'M4 4v7h7M4 11Q7 5 14 6a7 7 0 010 14H9', check:'M3 12l6 6L21 5',
  shield:'M12 2 3 6v6q1 7 9 10 8-3 9-10V6Zm-4 10 3 3 5-6'
};
function icon(key) { return `<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"><path d="${shapes[key]}"/></svg>`; }
// Two original woodcut-style tavern regulars. A seat always keeps its portrait.
function portrait(i) {
  const ink='#182f2b', paper='#fff0c7', shade=['#bc5537','#518983','#bca75e','#937698','#57865c','#a66d47'][i%6];
  const left = i%2;
  const hatching = Array.from({length:13},(_,n)=>`M${14+n*7} 96l-12 23`).join('');
  const detail=left ? `
    <path d="M20 66Q8 69 12 50l18-12 29 1q18 9 10 40L47 97Q30 95 20 66Z" fill="${ink}"/>
    <path d="M33 46Q47 31 86 44L82 66Q78 83 61 88L42 68Q21 78 22 59q1-11 11-5Z" fill="#efb377"/>
    <path d="M23 57Q17 35 51 35L81 46Q65 48 50 58l-5 13-6-2-3-17Z" fill="${ink}"/>
    <path d="M29 58l5 5m25-6q3-4 8-2m8 0 5-1"/><path d="M61 60v3m16-3v3" stroke-width="3.8"/>
    <path d="M68 68Q73 58 82 63q12 8 0 11H68" fill="#e78b57"/>
    <path d="M39 63q11 14 25 9l11 2 9-1q10 18-25 34L28 82Q24 68 39 63Z" fill="${ink}"/>
    <path d="M71 71Q58 63 46 76q12 6 25-1 4 6 17 2-6-9-17-6Z" fill="${paper}"/>
    <path d="M38 73l4 7m4 2 6 7m13-6 8-1m-17 6 4 7m9-7 1 2" stroke="${paper}" stroke-width="1.6"/>
    <path d="M18 48Q7 24 36 19L71 7Q79 6 70 22q18 5 15 17Z" fill="${shade}"/>
    <path d="M31 32q12-14 30-13m-26 9 19-4M18 51q-9-2-2-10 22-10 63-11 11-1 8 14-31-1-69 7Z" fill="${shade}"/>
    <path d="M26 42l3 4m6-6 3 4m6-6 3 5m7-7 3 5m8-6 2 5m8-6 2 6" stroke="${paper}" stroke-width="1.8"/>`
  : `
    <path d="M28 68Q5 27 42 22q20-10 43 6 19 9 10 35 12 19-8 30L32 84Z" fill="${ink}"/>
    <path d="M44 66l3 24 14 6 15-15-4-13Z" fill="#e09857"/>
    <path d="M33 45Q44 25 69 42L79 55Q98 42 87 64l-12 3Q65 85 46 82 29 79 30 60Z" fill="#f6bf82"/>
    <path d="M33 42q18-9 26-13 8 25 21 26l-7-19q-21-23-40 6Z" fill="${ink}"/>
    <path d="M33 52l7-2m14 1q5-4 10 0M43 59l-7 7 7 1m3 6q6 3 10-3m23-11 5-3"/>
    <path d="M37 56v3m20-3v3" stroke-width="3.6"/>
    <path d="M60 64l-1 2m5-3-1 2m5-3-1 2" stroke="#a44f38" stroke-width="2.4"/>
    <path d="M24 46Q15 25 39 18q22-7 46 5l5 10q-21-10-34-3L31 47Z" fill="${shade}"/>
    <path d="M24 45Q33 21 64 26l-17 9Z" fill="${paper}"/>
    <path d="M75 27Q68 11 85 16q14-13 14 4 12 6 0 14-3 12-13 1Z" fill="${paper}"/>
    <path d="m84 23 5 4 7-4m-9 4-4 2"/>
    <path d="M85 40q8 2 5 10m-12 22 10-5m-9 10 13-5m-8 10 6-3" stroke="${paper}" stroke-width="1.7"/>
    <circle cx="80" cy="67" r="4.5" fill="#f3bb4b"/><path d="M43 84l16 10 14-14 6 9-18 14-23-9Z" fill="${paper}"/>`;
  return `<svg class="face ${left?'rightward':'leftward'}" aria-hidden="true" viewBox="0 0 120 120" stroke="${ink}" stroke-width="2.7" stroke-linejoin="round" stroke-linecap="round" fill="none">
    <circle cx="60" cy="60" r="58" stroke="#d2b877" stroke-width="1.3"/><circle cx="60" cy="60" r="53" fill="${paper}"/>
    <g style="clip-path:circle(52px at 60px 60px)"><path d="M9 119Q17 80 51 79L71 81Q99 87 110 119Z" fill="${shade}"/><path d="${hatching}" stroke-width="1.4"/>${detail}</g></svg>`;
}
function flourish() {
  return `<svg viewBox="0 0 100 19" aria-hidden="true" width="94" height="19" fill="currentColor"><path d="M1 9l37-1 6 1-6 1Zm98 0L62 8l-6 1 6 1ZM50 1q1 7 7 8-6 1-7 8-1-7-7-8 6-1 7-8Z"/></svg>`;
}
