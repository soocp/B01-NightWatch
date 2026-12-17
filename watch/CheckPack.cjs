// Validate the pack produced by Build.ps1, without running a client.
'use strict';
const fs = require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const run=process.argv[2];
assert(/^[A-Za-z0-9_-]{1,36}$/.test(run||''));
const root=path.join(__dirname,'runs',run,'pack');
const files=fs.readdirSync(root,{recursive:true}).filter(p=>fs.statSync(path.join(root,p)).isFile()).map(p=>p.replaceAll('\\','/'));
const read=name=>fs.readFileSync(path.join(root,name),'utf8');
const fn=name=>read('data/bw/functions/'+name+'.mcfunction').trim().split(/\r?\n/);
const scripts=files.filter(f=>f.endsWith('.mcfunction'));
assert(files.every(f=>/^data\/.*\.(json|mcfunction)$/.test(f)||f==='pack.mcmeta'));
for(const f of files.filter(f=>/\.json$|\.mcmeta$/.test(f)))JSON.parse(read(f));
assert.equal(JSON.parse(read('pack.mcmeta')).pack.pack_format,15);
assert.deepEqual(JSON.parse(read('data/minecraft/tags/functions/tick.json')).values,['bw:tick']);
assert(!files.includes('data/minecraft/tags/functions/load.json'));
for(const f of scripts){
 for(const [,ns,name] of read(f).matchAll(/\bfunction (bw|b01):([a-z0-9_\/]+)/g))
   assert(files.includes('data/'+ns+'/functions/'+name+'.mcfunction'),f+' references missing '+name);
 // The pack does not issue damage, force a winner, manipulate the day clock or change any gamerule.
 assert(!/(^| run )(?:damage|kill|time set|gamerule|difficulty|gamemode|forceload|schedule|op|stop) /m.test(read(f)),f);
}
assert(fn('tick').every(l=>l.includes('if data storage bw:site {active:1b}')));
const start=fn('start').find(l=>l.includes('run function bw:site/create'));
assert(start.includes('tag=bw_test')&&start.includes('unless data storage b01:site started'));
assert(fn('site/open').filter(l=>l.includes('run give ')).every(l=>l.includes('unless data storage bw:site active')));
for(const n of [1,2]){
 const list=fn('events/n'+n);
 assert(fn('night'+n)[0].includes('if score #n'+n+' bw matches 0'));
 assert.equal(list[0],'scoreboard players set #n'+n+' bw 1');
 assert.equal(list.filter(l=>l.includes('add #opens bw 1')).length,1);
 assert.equal(list.filter(l=>l.startsWith('summon minecraft:zombie')).length,n*2);
}
const raiders=scripts.flatMap(f=>read(f).split('\n')).filter(l=>l.includes('summon minecraft:zombie'));
assert.equal(raiders.length,6);
assert(!raiders.some(l=>l.includes('NoAI')||l.includes('Invulnerable')));
assert(!fn('inspect').some(l=>l.includes('iron_ingot')||l.includes('bw_cash')));
console.log('Structure OK:',files.length,'files,',scripts.length,'functions,',raiders.length,'scripted spawns, two encounters.');
