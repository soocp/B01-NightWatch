// B01 controlled fixture, MC 1.20.1. No load/tick tags, no spawn or economy hooks.
'use strict';
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const root = path.resolve(__dirname,'../dev/street');
function file(name, data) {
  const f = path.join(root, name);
  fs.mkdirSync(path.dirname(f), {recursive:true});
  fs.writeFileSync(f, (Array.isArray(data) ? data.join('\n') : JSON.stringify(data,null,2))+'\n');
}
file('pack.mcmeta',{pack:{pack_format:15, description:'北堤路 · B01 | 独立测试街区 · 仅限空白测试世界'}});
function fun(name, lines){file('data/b01/functions/'+name+'.mcfunction',lines)}
const at='execute in minecraft:overworld positioned -48 200 64 ';
fun('start',[
 '# For disposable saves only. Explicit player opt-in, no remote build or second placement.',
 'execute if data storage b01:site {started:1b} run tellraw @s {"text":"北堤路已登记，禁止重复铺设。","color":"yellow"}',
 'execute if dimension minecraft:overworld if entity @s[type=minecraft:player,tag=b01_ready] positioned -48 200 64 if entity @s[distance=..170] if loaded ~-21 ~ ~-17 if loaded ~21 ~ ~17 if loaded ~-21 ~ ~17 if loaded ~21 ~ ~-17 unless data storage b01:site started run function b01:reserve'
]);
fun('reserve',[
 'execute if entity @s[type=minecraft:player,tag=b01_ready] unless data storage b01:site started run data modify storage b01:site started set value 1b',
 at+'if entity @s[tag=b01_ready,distance=..170] if data storage b01:site {started:1b} unless data storage b01:site sealed run function b01:build',
 'tag @s remove b01_ready'
]);
const rows=[];
const pos=(x,y,z)=>{
 assert.ok(Number.isInteger(x)&&Number.isInteger(y)&&Number.isInteger(z)&&Math.abs(x)<=21&&Math.abs(z)<=17&&y>=-2&&y<=9);
 return [x,y,z].map(n=>'~'+(n||'')).join(' ');
};
function fill(x,y,z,a,b,c,id){
 assert.ok((Math.abs(a-x)+1)*(Math.abs(b-y)+1)*(Math.abs(c-z)+1)<=32768);
 rows.push('fill '+pos(x,y,z)+' '+pos(a,b,c)+' minecraft:'+id);
}
function set(x,y,z,id){rows.push('setblock '+pos(x,y,z)+' minecraft:'+id)}
function label(x,y,z,t,color){
 const json=JSON.stringify({text:t,color,bold:true});
 rows.push('summon minecraft:text_display '+pos(x,y,z)+' {Tags:["b01_label"],billboard:"center",alignment:"center",background:0,shadow:1b,view_range:0.65f,text:\''+json+'\'}');
}
fill(-21,-2,-17,21,-2,17,'deepslate_tiles');
fill(-21,-1,-17,21,-1,17,'smooth_stone');
fill(-21,0,-17,21,9,17,'air');
for(const z of [-17,17]) fill(-21,0,z,21,1,z,'stone_brick_wall');
for(const x of [-21,21]) fill(x,0,-17,x,1,17,'stone_brick_wall');
fill(-20,-1,-3,20,-1,3,'gray_concrete');
for(let x=-19;x<=17;x+=5)fill(x,-1,0,x+2,-1,0,'yellow_concrete');
for(let z=-3;z<=3;z+=2)fill(-2,-1,z,2,-1,z,'white_concrete');
for(const side of [-1,1]) {
 const z=side*4;
 fill(-20,-1,z,20,-1,z,'polished_andesite');
 for(const x of [-16,-4,4,16]) {
  set(x,0,z,'polished_blackstone_wall');
  fill(x,1,z,x,3,z,'dark_oak_fence');
  set(x,4,z,'sea_lantern'); set(x,5,z,'polished_blackstone_slab');
 }
 for(const x of [-19,19]){
  set(x,0,side*5,'moss_block');fill(x,1,side*5,x,3,side*5,'oak_log');
  fill(x-1,4,side*5-1,x+1,5,side*5+1,'oak_leaves[persistent=true]');
  set(x,6,side*5,'oak_leaves[persistent=true]');
 }
}
function house(x,s,wall,trim,floor,name,color){
 const f=7*s,b=15*s;
 fill(x-6,-1,f,x+6,-1,b,floor);
 fill(x-6,0,f,x+6,4,b,wall);
 fill(x-5,0,8*s,x+5,3,14*s,'air');
 for(const dx of [-6,6]){
   fill(x+dx,0,f,x+dx,4,f,trim);
   fill(x+dx,1,10*s,x+dx,2,12*s,'light_gray_stained_glass');
 }
 for(const dx of [-5,2])fill(x+dx,1,f,x+dx+3,2,f,'light_blue_stained_glass');
 fill(x-1,0,f,x+1,2,f,'air');
 fill(x-6,3,f,x+6,3,6*s,trim);
 for(let dx=-5;dx<=5;dx+=2)set(x+dx,3,6*s,'quartz_slab[type=top]');
 fill(x-6,5,f,x+6,5,b,'stone_brick_slab');
 for(const dx of [-3,3])set(x+dx,4,11*s,'sea_lantern');
 label(x,4,6*s,name,color);
 set(x+5,0,8*s,'spruce_leaves[persistent=true]');
 set(x+5,1,8*s,'potted_fern');
}
house(-10,-1,'smooth_quartz','red_concrete','polished_diorite','01  北堤生鲜','#ffb8aa');
house(10,-1,'bricks','dark_oak_planks','birch_planks','02  河畔公寓','#ffe2ac');
house(-10,1,'white_concrete','blue_concrete','smooth_stone','03  警务与庇护站','#a4ddff');
house(10,1,'stone_bricks','green_concrete','polished_andesite','04  驻防补给站','#c2efb4');
// Market shelves, empty checkout, test-only loot site, apartment and pantry.
for(const dx of [-14,-7]){
 fill(dx,0,-13,dx,1,-10,'bookshelf');
 fill(dx,2,-13,dx,2,-10,'spruce_slab');
}
fill(-11,0,-13,-9,0,-13,'smooth_quartz'); set(-9,1,-13,'lever[face=floor]');
set(-13,0,-9,'barrel[facing=south]{LootTable:"b01:market",LootTableSeed:101L}');
set(7,0,-10,'chest[facing=south]{LootTable:"b01:home",LootTableSeed:102L}');
fill(8,0,-14,13,0,-14,'stripped_spruce_log');
set(9,0,-14,'furnace[facing=south]');set(10,0,-14,'crafting_table');
set(12,1,-14,'lantern');set(13,1,-14,'potted_red_tulip');
fill(13,0,-11,14,0,-11,'spruce_stairs[facing=north]');
fill(9,0,-11,11,0,-9,'red_carpet');
fill(-14,0,9,-12,0,9,'blue_terracotta');set(-13,1,9,'lantern');
fill(-9,0,13,-6,0,13,'white_wool');set(-6,1,13,'red_carpet');
set(-7,0,9,'barrel[facing=north]');set(-6,0,9,'crafting_table');
label(-9,2,11,'庇护 · 仓储','#9edcff');
for(const z of [10,12,14])fill(5,0,z,7,0,z,'hay_block');
fill(11,0,12,14,0,12,'dark_oak_planks');set(13,1,12,'lantern');
set(14,0,14,'smithing_table');set(11,0,14,'anvil');
for(const [x,z,t] of [[-10,-12,'收银'],[-13,11,'警员'],[12,13,'军需官'],[8,9,'守军'],[-7,12,'市民']]){
 rows.push('summon minecraft:marker '+pos(x,0,z)+' {Tags:["b01_slot","b01_'+x+'_'+z+'"]}');
 label(x,2,z,t+' · 待接入','#c8c9cf');
}
// Per-world seal. Commands are inert unless called at the approved site by the opted-in player.
const guard=at+'if entity @s[type=minecraft:player,tag=b01_ready,distance=..170] if data storage b01:site {started:1b} unless data storage b01:site sealed run ';
rows.push('tp @s -47.5 200 64.5 0 0','data modify storage b01:site sealed set value 1b');
fun('build',rows.map(line=>guard+line));
for(const [id,items] of Object.entries({market:[['wheat',3],['carrot',2]],home:[['bread',1],['coal',2]]})){
 file('data/b01/loot_tables/'+id+'.json',{type:'minecraft:chest',pools:items.map(([name,count])=>({
   rolls:1,entries:[{type:'minecraft:item',name:'minecraft:'+name,functions:[{function:'minecraft:set_count',count}]}]
 }))});
}
console.log('B01 street:',rows.length,'guarded operations, two independent loot sites.');
