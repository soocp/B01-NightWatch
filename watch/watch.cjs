// Offline fixture, intentionally limited to two scripted nights in a new, disposable world.
// Build on the immutable Street 1.20.1 pack, without installing a second mod or a timer in Java.
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=process.argv[2];
assert(root && path.basename(root)==='pack');
const street=path.join(root,'data/b01/functions/build.mcfunction');
assert(fs.readFileSync(street,'utf8').includes('b01_label'));
const write=(name,str)=>{
 const file=path.join(root,name);
 fs.mkdirSync(path.dirname(file),{recursive:true});
 fs.writeFileSync(file,str+'\n');
};
const json=(name,data)=>write(name,JSON.stringify(data,null,2));
const fn=(name,lines)=>write('data/bw/functions/'+name+'.mcfunction',lines.join('\n'));
const at='execute in minecraft:overworld positioned -48 200 64 ';
const local='@a[distance=..36,tag=bw_resident]';
const camp='x=-44,y=199,z=71,dx=12,dy=6,dz=8';
const guard='@e[type=minecraft:iron_golem,tag=bw_guard,'+camp+']';
const siege='@e[type=minecraft:zombie,tag=bw_siege,'+camp+']';
const active='if data storage bw:site {active:1b}';
const required='if loaded -69 200 47 if loaded -27 200 81 if loaded -69 200 81 if loaded -27 200 47';
const valid='if entity @s[type=minecraft:player,tag=bw_test,distance=..170] '+required;
const claim='if data storage b01:site {sealed:1b} unless data storage bw:site active';
json('pack.mcmeta',{pack:{pack_format:15,description:'北堤路  •  两夜守望  |  B01 单人离线演练，仅限新测试世界'}});
json('data/minecraft/tags/functions/tick.json',{replace:false,values:['bw:tick']});
// Reserve street, keep position markers for later mod integration. Do not touch any existing site.
write('data/b01/functions/build.mcfunction',fs.readFileSync(street,'utf8').trim()
 .replaceAll(' · 待接入','').replaceAll('军需官','维修点').replaceAll('守军','营门').replaceAll('警员','巡卫'));
fn('start',[
 'execute unless entity @s[type=minecraft:player,tag=bw_test] run tellraw @s {"text":"仅限新测试世界。先阅读安装说明并确认测试标记。","color":"yellow"}',
 'execute if data storage b01:site started run tellraw @s {"text":"这里已有街区，拒绝覆盖或重复补货。","color":"yellow"}',
 'execute if dimension minecraft:overworld positioned -48 200 64 '+valid+' unless data storage b01:site started unless data storage bw:site active run function bw:site/create'
]);
fn('site/create',[
 'execute unless data storage b01:site started if entity @s[tag=bw_test] run tag @s add b01_ready',
 'execute if entity @s[tag=b01_ready,tag=bw_test] unless data storage b01:site started run function b01:start',
 at+valid+' '+claim+' if entity @s[tag=!b01_ready,distance=..3] run function bw:site/open'
]);
const person=(what,x,z,tag,title,opts)=>'summon minecraft:'+what+' '+x+' 200 '+z+' {Tags:["bw_staff","'+tag+'"],CustomName:\''+JSON.stringify({text:title})+'\',CustomNameVisible:1b,PersistenceRequired:1b,'+opts+'}';
const market=person('villager',-57.5,52.5,'bw_vendor','叶姨 · 生鲜铺','NoAI:1b,VillagerData:{type:"minecraft:plains",profession:"minecraft:farmer",level:2},Offers:{Recipes:[{buy:{id:"minecraft:emerald",Count:1b},sell:{id:"minecraft:baked_potato",Count:2b},uses:0,maxUses:1,rewardExp:0b,priceMultiplier:0.0f},{buy:{id:"minecraft:emerald",Count:2b},sell:{id:"minecraft:apple",Count:1b},uses:0,maxUses:1,rewardExp:0b,priceMultiplier:0.0f}]}');
const init=[
 'scoreboard objectives add bw dummy',
 'scoreboard objectives add bw_cash dummy',
 'execute store result score #origin bw run time query day',
 ...['day','clock','opens','outbreak','n1','n2','camp','pulse','end','contact','outbreaks'].map(n=>'scoreboard players set #'+n+' bw 0'),
 'fill -39 200 71 -37 200 71 minecraft:spruce_fence_gate[facing=north,open=false]',
 'fill -59 200 71 -57 200 71 minecraft:spruce_fence_gate[facing=north,open=false]',
 market,
 person('iron_golem',-39.5,74.5,'bw_guard','驻防守卫 · 需要铁锭','NoAI:1b,Health:1.0f,PlayerCreated:1b'),
 person('iron_golem',-58.5,74.5,'bw_police','庇护站巡卫','PlayerCreated:1b'),
 person('villager',-55.5,76.5,'bw_civil','避难者','NoAI:1b,VillagerData:{type:"minecraft:plains",profession:"minecraft:none",level:1}'),
 'tag @s add bw_resident',
 'give @s minecraft:emerald 3',
 'give @s minecraft:iron_ingot 3',
 'give @s minecraft:stone_sword 1',
 'give @s minecraft:shield 1',
 'give @s minecraft:bread 4',
 'tellraw @s [{"text":"北堤路  /  爆发前一天\\n","color":"gold","bold":true},{"text":"西北超市购物，东北住宅找补给。西南是庇护站，东南营地的守卫需要铁锭维修。第二夜前决定是否救援。","color":"white","bold":false}]',
 'data modify storage bw:site active set value 1b'
];
fn('site/open',init.map(c=>at+valid+' '+claim+' if entity @s[distance=..3] run '+c).concat(['tag @s remove bw_test']));
fn('tick',[
 'execute '+active+' run scoreboard players add #pulse bw 1',
 'execute '+active+' if score #pulse bw matches 10.. run function bw:check'
]);
fn('check',[
 'execute '+active+' run scoreboard players set #pulse bw 0',
 at+active+' '+required+' if entity '+local+' run function bw:clock'
]);
fn('clock',[
 'execute store result score #day bw run time query day',
 'scoreboard players operation #day bw -= #origin bw',
 'execute store result score #clock bw run time query daytime',
 'execute if score #day bw matches 1.. if score #outbreak bw matches 0 run function bw:alarm',
 'execute if score #day bw matches 1 if score #clock bw matches 13000.. if score #n1 bw matches 0 run function bw:night1',
 'execute if score #day bw matches 2 if score #clock bw matches 13000.. if score #n2 bw matches 0 run function bw:night2',
 'execute if score #n2 bw matches 1 if score #camp bw matches 0 run function bw:inspect',
 'execute if score #day bw matches 3.. if score #end bw matches 0 run function bw:finish',
 'execute as '+local+' run function bw:hud'
]);
fn('alarm',[
 'scoreboard players set #outbreak bw 1',
 'scoreboard players add #outbreaks bw 1',
 'title '+local+' title {"text":"封锁开始","color":"red"}',
 'tellraw '+local+' {"text":"警报已响。日落后守住主街。驻防守卫受损，第二夜前可持铁锭右键维修。","color":"yellow"}'
]);

function spawn(x,z,tag,hp,attack){
 return 'summon minecraft:zombie '+x+' 200 '+z+' {Tags:["bw_raid","'+tag+'"],PersistenceRequired:1b,IsBaby:0b,CanPickUpLoot:0b,Health:'+hp+'.0f,Attributes:[{Name:"minecraft:generic.max_health",Base:'+hp+'.0d},{Name:"minecraft:generic.attack_damage",Base:'+attack+'.0d},{Name:"minecraft:zombie.spawn_reinforcements",Base:0.0d}]}';
}
for(const i of [1,2]){
 const hp=i===1?20:24,damage=i===1?3:4;
 const alert=[
  'scoreboard players set #n'+i+' bw 1',
  'scoreboard players add #opens bw 1',
  'title '+local+' title {"text":"第'+(i===1?'一':'二')+'夜  /  '+(i===1?'两端来袭':'守住营门')+'","color":"red"}',
  'execute as '+local+' at @s run playsound minecraft:event.raid.horn master @s ~ ~ ~ 0.22 1.2',
  spawn(-65.5,62.5,'bw_wave'+i,hp,damage),spawn(-30.5,65.5,'bw_wave'+i,hp,damage)
 ];
 if(i===2) alert.push(
  'execute as '+guard+' run data merge entity @s {NoAI:0b}',
  spawn(-39.5,72.5,'bw_siege',hp,damage),spawn(-37.5,74.5,'bw_siege',hp,damage),
  'execute if entity '+siege+' run scoreboard players set #contact bw 1');
 fn('night'+i,['execute if score #n'+i+' bw matches 0 if score #day bw matches '+i+' if score #clock bw matches 13000.. run function bw:events/n'+i]);
 fn('events/n'+i,alert);
}
fn('inspect',[
 // Keep the control result unknown unless the street and combatants have actually loaded.
 'execute if score #contact bw matches 1 if entity '+siege+' unless entity '+guard+' run function bw:lost',
 'execute if score #contact bw matches 1 if entity '+guard+' unless entity @e[type=minecraft:zombie,tag=bw_siege] run function bw:held'
]);
fn('lost',[
 'scoreboard players set #camp bw -1',
 'tellraw '+local+' {"text":"驻防站失守，守卫已阵亡。请撤到西南庇护站。","color":"red"}'
]);
fn('held',[
 'scoreboard players set #camp bw 1',
 'tellraw '+local+' {"text":"驻防站保住了。回到主街，继续清理余敌。","color":"green"}'
]);
fn('finish',[
 'scoreboard players set #end bw 1',
 'execute if score #opens bw matches 2 run tellraw '+local+' {"text":"第二夜结束。请查看驻防状态，检查库存并存档。","color":"gold"}',
 'execute unless score #opens bw matches 2 run tellraw '+local+' {"text":"错过了夜间检查点，未补刷跳过的事件。","color":"yellow"}'
]);
function bar(stage,caption,color){
 return 'execute '+stage+' run title @s actionbar '+JSON.stringify([
  {text:caption,color,bold:true},{text:'  •  绿宝石 ',color:'gray',bold:false},
  {score:{name:'@s',objective:'bw_cash'},color:'green',bold:false},
  {text:'  •  警报 ',color:'gray',bold:false},{score:{name:'#opens',objective:'bw'},color:'gold',bold:false},
  {text:'/2',color:'gray',bold:false}
 ]);
}
fn('hud',[
 'execute store result score @s bw_cash run clear @s minecraft:emerald 0',
 bar('if score #outbreak bw matches 0','爆发前一天 · 西北购物','aqua'),
 bar('if score #outbreak bw matches 1 if score #opens bw matches 0','爆发日 · 准备防守','yellow'),
 bar('if score #opens bw matches 1 if score #day bw matches 1','第一夜 · 守住主街','red'),
 bar('if score #opens bw matches 1 if score #day bw matches 2','第二天 · 修复东南守卫','yellow'),
 bar('if score #opens bw matches 2 if score #camp bw matches 0','第二夜 · 驻防交战','red'),
 bar('if score #opens bw matches 2 if score #camp bw matches -1','驻防失守 · 回到庇护站','red'),
 bar('if score #opens bw matches 2 if score #camp bw matches 1','驻防守住 · 检查物资','green')
]);
const dir=path.join(root,'data/bw/functions');
for(const source of fs.readdirSync(dir,{recursive:true}).filter(x=>x.endsWith('.mcfunction'))){
 for(const [,name] of fs.readFileSync(path.join(dir,source),'utf8').matchAll(/\bfunction (bw:[a-z0-9_\/]+)/g)){
   assert(fs.existsSync(path.join(dir,name.slice(3)+'.mcfunction')),name);
 }
}
console.log('Two-night fixture built. Boot requires manual activation on a fresh world.');
