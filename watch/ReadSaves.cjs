// Cross-check actual Minecraft 1.20.1 demo saves, read-only. Never reads other instances.
'use strict';
const fs=require('node:fs'), path=require('node:path'), zlib=require('node:zlib'), assert=require('node:assert/strict');
const run=process.argv[2];
assert(/^[A-Za-z0-9_-]{1,36}$/.test(run||''));
const work=path.join(__dirname,'runs',run), ev=path.join(work,'evidence');
assert(fs.existsSync(path.join(work,'.watch-test')));
const phases=['seed','fork','hold','aid','readHold','readAid'];
const options={maxOutputLength:16*1024*1024};
function nbt(bytes){
 let off=0;
 const take=n=>{assert(Number.isSafeInteger(n)&&n>=0&&off+n<=bytes.length);const start=off;off+=n;return start};
 const u8=()=>bytes.readUInt8(take(1)),i32=()=>bytes.readInt32BE(take(4));
 const str=()=>{const size=bytes.readUInt16BE(take(2));return bytes.toString('utf8',take(size),off)};
 function field(type,depth=0){
  assert(depth<64);
  switch(type){
   case 1:return bytes.readInt8(take(1));
   case 2:return bytes.readInt16BE(take(2));
   case 3:return i32();
   case 4:return bytes.readBigInt64BE(take(8));
   case 5:return bytes.readFloatBE(take(4));
   case 6:return bytes.readDoubleBE(take(8));
   case 7:take(i32());return null;
   case 8:return str();
   case 9:{const item=u8(),n=i32();assert(n>=0&&n<1000000);return Array.from({length:n},()=>field(item,depth+1))}
   case 10:{const o=Object.create(null);for(let id=u8();id;id=u8()){const name=str();o[name]=field(id,depth+1)}return o}
   case 11:{const n=i32();assert(n>=0&&n<1000000);return Array.from({length:n},()=>i32())}
   case 12:take(i32()*8);return null;
   default:throw Error('Invalid tag '+type);
  }
 }
 assert.equal(u8(),10);str();return field(10);
}
function chunkAt(file,x,z){
 const region=fs.readFileSync(file);
 const location=region.readUInt32BE(4*((x&31)+32*(z&31)));
 if(!location)return;
 const offset=(location>>>8)*4096,size=region.readUInt32BE(offset);
 assert(size>1 && size+4<=(location&255)*4096 && offset+size+4<=region.length);
 const type=region[offset+4],data=region.subarray(offset+5,offset+4+size);
 assert([1,2,3].includes(type));
 return nbt(type===1?zlib.gunzipSync(data,options):type===2?zlib.inflateSync(data,options):data);
}
function readPhase(phase){
 assert(phases.includes(phase));
 const dir=path.join(work,phase,'saves','Demo_World'), get=f=>nbt(zlib.gunzipSync(fs.readFileSync(path.join(dir,f)),options));
 const scores=get('data/scoreboard.dat').data.PlayerScores;
 const flags=Object.fromEntries(scores.filter(s=>s.Objective==='bw'&&s.Name.startsWith('#')).map(s=>[s.Name.slice(1),s.Score]));
 const playerFiles=fs.readdirSync(path.join(dir,'playerdata')).filter(f=>f.endsWith('.dat'));
 assert.equal(playerFiles.length,1);
 const inv=get('playerdata/'+playerFiles[0]).Inventory;
 const qty=(items,id)=>(items||[]).filter(i=>i.id==='minecraft:'+id).reduce((s,i)=>s+i.Count,0);
 const cells=[],mobs=[];
 for(let x=-5;x<=-2;x++)for(let z=2;z<=5;z++){
   for(const kind of ['entities','region']){
     const entry=chunkAt(path.join(dir,kind,'r.-1.0.mca'),x,z);
     if(entry) (kind==='entities'?mobs:cells).push(...(entry.Entities||entry.block_entities||[]));
   }
 }
 const mob=t=>mobs.filter(m=>m.Tags?.includes(t)&&m.Health>0);
 const drawer=(x,z)=>cells.find(b=>b.x===x&&b.y===200&&b.z===z&&b.id==='minecraft:barrel');
 const stock=drawer(-55,73),shelf=drawer(-61,55);
 assert(stock&&shelf&&!(shelf.Items?.length)&&!shelf.LootTable);
 const vendor=mob('bw_vendor')[0];
 const camp=mobs.filter(m=>m.Pos[0]>=-44&&m.Pos[0]<-31&&m.Pos[1]>=199&&m.Pos[1]<206&&m.Pos[2]>=71&&m.Pos[2]<80&&m.Health>0&&m.DeathTime!==undefined&&!m.id.endsWith('armor_stand'));
 const kinds=camp.map(m=>m.id.replace('minecraft:','')).sort();
 const golem=mob('bw_guard')[0];
 const before=['seed','fork'].includes(phase),helped=['aid','readAid'].includes(phase);
 const row={phase, day:Number(get('level.dat').Data.DayTime),events:[flags.outbreaks,flags.n1,flags.n2,flags.opens],
  emblem:flags.camp,finished:flags.end,secondRoad:mob('bw_wave2').length,emeralds:qty(inv,'emerald'),apples:qty(inv,'apple'),ingots:qty(inv,'iron_ingot'),
  wheat:qty(stock.Items,'wheat'),carrots:qty(stock.Items,'carrot'),appleSales:vendor.Offers.Recipes.find(r=>r.sell.id==='minecraft:apple').uses,
  camp:kinds,guardHP:golem?.Health||0};
 console.log(JSON.stringify(row));
 assert.deepEqual(row.events,[1,1,before?0:1,before?1:2]);
 assert.equal(row.emblem,before?0:helped?1:-1);
 assert.equal(row.finished,phase.startsWith('read')?1:0);
 assert.equal(flags.contact,before?0:1);
 assert.equal(flags.outbreak,1);
 assert.equal(flags.day,phase==='seed'?1:phase.startsWith('read')?3:2);
 assert(before?row.secondRoad===0:row.secondRoad<=2);
 assert.equal(mob('bw_vendor').length,1);
 assert.deepEqual([row.emeralds,row.apples,row.ingots,row.wheat,row.carrots,row.appleSales],[1,1,helped?0:3,3,2,1]);
 if(before||helped) assert.deepEqual(row.camp,['iron_golem']);
 else assert(row.camp.length>=1&&row.camp.length<=2&&row.camp.every(id=>id==='zombie'));
 assert(before?row.guardHP===1:helped?row.guardHP>0:row.guardHP===0);
 const ids=t=>mob(t).map(e=>e.UUID.join('_')).sort();
 return {row,guard:ids('bw_guard'),siege:ids('bw_siege'),vendor:ids('bw_vendor'),wave:ids('bw_wave1'),road:ids('bw_wave2')};
}
if(process.argv[3])readPhase(process.argv[3]);
else{
 const all=phases.map(readPhase);
 assert.equal(all[0].wave.length,2);
 assert.deepEqual(all[0].wave,all[1].wave);
 assert.deepEqual(all[2].siege,all[4].siege);
 assert.equal(all[2].siege.length,all[2].row.camp.length);
 for(const i of [1,3,5])assert.deepEqual(all[i].guard,all[0].guard);
 for(const a of all)assert.deepEqual(a.vendor,all[0].vendor);
 assert.equal(all[0].guard.length,1);
 for(const [branch,read] of [[2,4],[3,5]]){
   const original=all[branch], reopened=all[read];
   // Mobs may die. A fresh ID on the same night would expose a replay.
   for(const name of ['road','wave','guard','siege']){
     for(const id of reopened[name]) assert(original[name].includes(id),name+' unexpectedly replaced after load');
   }
   assert.equal(reopened.row.guardHP,original.row.guardHP);
 }
 fs.writeFileSync(path.join(ev,'saved-worlds.json'),JSON.stringify(all.map(a=>a.row),null,2)+'\n');
 console.log('Disk check OK. Matched first wave, guard, merchant and surviving camp entity identities across saves.');
}
