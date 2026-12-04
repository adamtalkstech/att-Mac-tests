// att-sheet-gaps.js (Nov 22 2026) - what a Mac still needs, read from the live Mac Tests sheet.
// Runs on the Mac with:  osascript -l JavaScript att-sheet-gaps.js <MR.csv> <NT.csv> <catalog> <MRrow> <NTrow> <ramGB> "<REDO keys>" "<SKIP keys>" "<HAND keys>"
// Dec 4: HAND= (from the Mac's section) is the list of hand-run tests a video still needs on that Mac (Video Blockers).
// When set, only those hand tests show (still only while their cell is blank, marked or REDO). HAND=none shows none.
// Hand tests left out print SKIPH|key. Without HAND= every blank hand cell shows (old behaviour).
// Dec 4 (Adam: "Why does this keep happening"): a REDO= entry is written key@snapshot, where the snapshot is
// a short fingerprint of that test's sheet cells when the rerun was asked for (made with --snap below). It stays forced only while the cells
// still hold that snapshot, so it clears itself the moment a new number is logged (only clean runs reach the sheet).
// A bare key (or REDO=all) still forces every time; Claude writes key@snapshot so nothing has to be removed by hand.
// Make snapshots:  node att-sheet-gaps.js --snap <MR.csv> <NT.csv> <catalog> <MRrow> <NTrow> key key ...
// Prints:  ROW|<tab>|<model name in that row>
//          WALK|key|step|label
//          HAND|key|step|label|command|why
//          SKIPH|key   (hand test with a gap that no video needs on this Mac)
function csv(t){var r=[],row=[],f='',q=false;for(var i=0;i<t.length;i++){var c=t[i];
  if(q){if(c=='"'){if(t[i+1]=='"'){f+='"';i++}else q=false}else f+=c}
  else if(c=='"')q=true;else if(c==','){row.push(f);f=''}else if(c=='\n'){row.push(f);r.push(row);row=[];f=''}else if(c!='\r')f+=c}
  row.push(f);r.push(row);return r}
function snapv(v){return String(v||'').toLowerCase().replace(/[\s,]/g,'')}
function hsh(t){var h=5381;for(var i=0;i<t.length;i++)h=((h*33)^t.charCodeAt(i))>>>0;return h.toString(36)}
function norm(s){return String(s||'').toLowerCase().replace(/\s+/g,' ').trim()}
var BAD=/RERUN|NOT CLEAN|NOT VALID|PROVISIONAL|REDO|WARM-UP|WARM UP|[Nn]ot downloaded/;
var SNAP={};
function gaps(mrText,ntText,catText,rowMR,rowNT,ram,redo,skip,hand){
  SNAP={};var out=[],tabs={MR:{rows:csv(mrText||''),row:+rowMR},NT:{rows:csv(ntText||''),row:+rowNT}};
  ['MR','NT'].forEach(function(k){var T=tabs[k];T.head=-1;
    for(var i=0;i<Math.min(T.rows.length,10);i++){if(norm(T.rows[i][0])=='computer model'){T.head=i;break}}
    T.h=T.head<0?[]:T.rows[T.head].map(norm);T.r=(T.row>0&&T.rows[T.row-1])||null;
    out.push('ROW|'+k+'|'+(T.r?String(T.r[0]||'').trim():'(no row)'))});
  var R=String(redo||'').split(/\s+/).filter(Boolean),S=String(skip||'').split(/\s+/).filter(Boolean),
    H=String(hand||'').trim()?String(hand).split(/\s+/).filter(function(x){return x&&x!='none'}):null;
  catText.split('\n').forEach(function(line){if(!line.trim()||line.charAt(0)=='#')return;var p=line.split('|');if(p.length<6)return;
    var key=p[0],step=p[1],kind=p[2],minram=+p[3]||0,cols=p[4].split(';'),label=p[5],cmd=p[6]||'';
    if(S.indexOf(key)>=0)return; if(minram&&+ram&&+ram<minram)return;
    var why='',vals=[];
    cols.forEach(function(c){var m=c.match(/^(MR|NT):(.*)$/);if(!m)return;var T=tabs[m[1]];if(!T.r||!T.h.length)return;
      var want=m[2],eq=null,e=want.indexOf('=');if(e>0){eq=want.slice(e+1).trim();want=want.slice(0,e)}
      want=norm(want);var ci=T.h.indexOf(want);if(ci<0){for(var j=0;j<T.h.length;j++){if(T.h[j].indexOf(want)==0){ci=j;break}}}
      if(ci<0)return; var v=String(T.r[ci]||'').trim(); vals.push(snapv(v)); if(why)return;
      if(!v||v=='-'||v=='?')why='blank';else if(BAD.test(v))why='marked: '+v.slice(0,40);
      else if(eq!==null&&v.replace(/,/g,'')!=eq)why='old method ('+v+')'});
    // Nov 22: a sheet mark wins over REDO=, so a marked rerun can't be cleared by an older local run
    // Dec 4: key@snapshot only while the cells still match the snapshot (a newly logged number clears it)
    var sn=hsh(vals.join('|'));SNAP[key]=sn;
    if(!why&&(R.indexOf(key)>=0||R.indexOf('all')>=0||R.indexOf(key+'@'+sn)>=0))why='redo';
    if(!why)return;
    if(kind=='hand'&&H&&H.indexOf(key)<0){out.push('SKIPH|'+key);return}
    out.push(kind=='walk'?['WALK',key,step,label,why].join('|'):['HAND',key,step,label,cmd,why].join('|'))});
  return out.join('\n')}
function run(argv){var rd=function(p){var s=$.NSString.stringWithContentsOfFileEncodingError(p,$.NSUTF8StringEncoding,null);return s.isNil()?'':s.js};
  return gaps(rd(argv[0]),rd(argv[1]),rd(argv[2]),argv[3],argv[4],argv[5],argv[6]||'',argv[7]||'',argv[8]||'')}
if(typeof module!=='undefined'&&typeof require!=='undefined'){module.exports=gaps;gaps.snaps=function(){return SNAP};
  if(require.main===module){var fs=require('fs'),a=process.argv.slice(2),r=function(p){try{return fs.readFileSync(p,'utf8')}catch(e){return ''}};
    if(a[0]=='--snap'){gaps(r(a[1]),r(a[2]),r(a[3]),a[4],a[5],0,'','','');
      console.log(a.slice(6).map(function(k){return k in SNAP?k+'@'+SNAP[k]:'NOKEY:'+k}).join(' '))}
    else console.log(gaps(r(a[0]),r(a[1]),r(a[2]),a[3],a[4],a[5],a[6]||'',a[7]||'',a[8]||''))}}
