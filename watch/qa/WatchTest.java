package b01;

import java.nio.file.Files;
import net.minecraft.core.BlockPos;
import net.minecraft.world.entity.npc.Villager;
import net.minecraft.world.inventory.MerchantContainer;
import net.minecraft.world.inventory.MerchantResultSlot;
import net.minecraft.world.entity.monster.Zombie;
import net.minecraft.world.entity.animal.IronGolem;
import net.minecraft.world.InteractionHand;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.client.gui.screens.DemoIntroScreen;
import net.minecraftforge.client.event.ScreenEvent;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.level.block.entity.RandomizableContainerBlockEntity;
import java.nio.file.Path;
import java.util.concurrent.atomic.AtomicBoolean;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.server.MinecraftServer;
import net.minecraft.world.level.levelgen.WorldOptions;
import net.minecraft.world.level.levelgen.presets.WorldPresets;
import net.minecraftforge.common.MinecraftForge;
import net.minecraftforge.fml.common.Mod;
import net.minecraftforge.event.TickEvent;

// Compiled only for the exact installed Forge production mappings. Test code, never ship.
@Mod("watchlab")
public final class WatchTest {
    private static final String WORLD = "Demo_World";
    private final AtomicBoolean finished = new AtomicBoolean();
    private volatile boolean started, rejoin;
    private volatile int counter;
    private int cooldown;
    private final long deadline = System.nanoTime() + 180_000_000_000L;
    private final String step=System.getProperty("b01.step","invalid");
    // Keep the demo help visible without pausing the autonomous test world.
    public static final class LiveHelp extends DemoIntroScreen {
        @Override public boolean m_7043_(){ return false; } // Screen.isPauseScreen
    }
    private void open(ScreenEvent.Opening event){
        if(started && !finished.get() && event.getNewScreen()!=null &&
           event.getNewScreen().getClass()==DemoIntroScreen.class) event.setNewScreen(new LiveHelp());
    }
    private MinecraftServer server;
    private ServerLevel level;
    private ServerPlayer player;
    private static final AABB SITE=new AABB(-69,198,47,-26,207,82);
    private static final AABB CAMP=new AABB(-44,199,71,-31,206,80);
    private static final String STATUS="execute as @p at @s run function bw:";
    private long firstTick;
    private int checks;
    private final String dir = System.getProperty("b01.disposable");
    public WatchTest() {
        if (dir == null || !Files.isRegularFile(Path.of(dir,".watch-qa"))) return;
        try {
            if (!Files.readString(Path.of(dir,".watch-qa")).trim().equals(step)) return;
        } catch(java.io.IOException ex) { return; }
        MinecraftForge.EVENT_BUS.addListener(this::open);
        MinecraftForge.EVENT_BUS.addListener(this::client);
        MinecraftForge.EVENT_BUS.addListener(this::server);
    }
    private void client(TickEvent.ClientTickEvent e) {
        if (e.phase != TickEvent.Phase.END) return;
        Minecraft mc = Minecraft.m_91087_();
        if (!mc.m_91402_() || !mc.f_91069_.toPath().toAbsolutePath().normalize().equals(Path.of(dir))) return;
        if ((finished.get() && ++cooldown > 30) || System.nanoTime() > deadline) {
            System.out.println("[WATCH] exit, finished=" + finished.get());
            mc.m_91395_();
            return;
        }
        if (!started && mc.f_91080_ instanceof TitleScreen title && mc.m_91265_() == null) {
            started=true;
            rejoin=Files.isRegularFile(Path.of(dir,"saves",WORLD,"level.dat"));
            System.out.println("[WATCH] title ready, reopen=" + rejoin);
            if (rejoin == step.equals("seed")) {
                log("FAIL wrong world for step"); finished.set(true); return;
            }
            if (rejoin) mc.m_231466_().m_233133_(title,WORLD);
            else mc.m_231466_().m_233157_(WORLD, MinecraftServer.f_129743_, WorldOptions.f_244225_, WorldPresets::m_246552_);
        }
    }
    private void server(TickEvent.ServerTickEvent e) {
        MinecraftServer s=e.getServer();
        if (!started || finished.get() || e.phase != TickEvent.Phase.END || !s.m_129794_() || s.m_6982_() || s.m_7416_()!=1) return;
        if(++counter < 3) return;
        try {
            server=s;
            level=s.m_129783_();
            player=level.m_6907_().get(0);
            int t=counter-3;
            if(t==0){
                firstTick=level.m_46467_();
                log("BEGIN "+step+" gameTick="+firstTick+" dayTime="+level.m_46468_());
                if(!step.equals("seed")) verifySite();
            }
            switch(step){
                case "seed" -> seed(t);
                case "fork" -> fork(t);
                case "hold","aid" -> observe(t,step.equals("aid"));
                case "readHold","readAid" -> readBack(t,step.equals("readAid"));
                default -> throw new AssertionError("invalid branch");
            }
        } catch(Throwable ex){
            log("FAIL "+step+" "+ex);
            ex.printStackTrace();
            finished.set(true);
        }
    }
    private void log(String s){System.out.println("[WATCH] "+s);}
    private int cmd(String line){return server.m_129892_().m_230957_(server.m_129893_(),line);}
    private void expect(String key,int got,int want){
        log("CHECK "+key+" actual="+got+" expected="+want);
        if(got!=want) throw new AssertionError(key);
        checks++;
    }
    private void require(String key,boolean condition){expect(key,condition?1:0,1);}
    private int entities(String sel){return cmd("execute if entity "+sel);}
    private int score(String name){
        if(cmd("execute if score #"+name+" bw matches -2147483648..2147483647")!=1)
            throw new AssertionError("score missing "+name);
        return cmd("scoreboard players get #"+name+" bw");
    }
    private void checkpoint(int outbreaks,int n1,int n2){
        expect("outbreaks",score("outbreaks"),outbreaks);
        expect("first night",score("n1"),n1);
        expect("second night",score("n2"),n2);
        expect("open count",score("opens"),n1+n2);
    }
    private void verifySite(){
        expect("street sealed",cmd("execute if data storage b01:site {sealed:1b}"),1);
        expect("scenario active",cmd("execute if data storage bw:site {active:1b}"),1);
        expect("one seller",entities("@e[type=minecraft:villager,tag=bw_vendor]"),1);
        expect("sheltered resident",entities("@e[type=minecraft:villager,tag=bw_civil]"),1);
        expect("shelter golem",entities("@e[type=minecraft:iron_golem,tag=bw_police]"),1);
    }
    private void buyOnce(){
        var sellers=level.m_45976_(Villager.class,new AABB(-59,199,51,-56,203,54));
        expect("shop ready",sellers.size(),1);
        var merchant=sellers.get(0);
        var inv=player.m_150109_();
        {
            expect("initial emeralds",cmd("clear @p minecraft:emerald 0"),3);
            int slot=0;
            while(slot<inv.m_6643_() && !inv.m_8020_(slot).m_41720_().toString().equals("emerald")) slot++;
            if(slot==inv.m_6643_()) throw new AssertionError("stock missing");
            var shop=new MerchantContainer(merchant);
            shop.m_40020_(1); // explicitly select the 2-emerald apple offer, not the cheaper potato
            shop.m_6836_(0,inv.m_7407_(slot,1));
            expect("insufficient funds output",shop.m_8020_(2).m_41613_(),0);
            expect("insufficient funds unspent",shop.m_8020_(0).m_41613_(),1);
            var change=shop.m_7407_(0,1);
            shop.m_6836_(0,inv.m_7407_(slot,2));
            expect("quoted output",shop.m_8020_(2).m_41613_(),1);
            require("quoted item is an apple",shop.m_8020_(2).m_41720_().toString().equals("apple"));
            var checkout=new MerchantResultSlot(player,merchant,shop,2,0,0);
            var apple=checkout.m_6201_(1);
            checkout.m_142406_(player,apple);
            expect("price debited",shop.m_8020_(0).m_41613_(),0);
            inv.m_6836_(slot,change);
            player.m_150109_().m_36012_(apple);
        }
        verifyReceipt();
    }
    private void verifyReceipt(){
        expect("remaining emerald",cmd("clear @p minecraft:emerald 0"),1);
        expect("one apple",cmd("clear @p minecraft:apple 0"),1);
        var seller=level.m_45976_(Villager.class,new AABB(-59,199,51,-56,203,54)).get(0);
        require("potatoes still available",!seller.m_6616_().get(0).m_45380_());
        require("sold out",seller.m_6616_().get(1).m_45380_());
    }
    private List<IronGolem> guards(){
        return level.m_45976_(IronGolem.class,CAMP).stream().filter(x->x.m_6084_()&&x.m_19880_().contains("bw_guard")).toList();
    }
    private List<Zombie> attackers(){
        return level.m_45976_(Zombie.class,CAMP).stream().filter(x->x.m_6084_()&&x.m_19880_().contains("bw_siege")).toList();
    }
    private int food(){
        var barrel=(RandomizableContainerBlockEntity)level.m_7702_(new BlockPos(-55,200,73));
        int total=0;
        for(int i=0;i<barrel.m_6643_();i++)total+=barrel.m_8020_(i).m_41613_();
        return total;
    }
    private void moveFood(){
        var src=(RandomizableContainerBlockEntity)level.m_7702_(new BlockPos(-61,200,55));
        var dst=(RandomizableContainerBlockEntity)level.m_7702_(new BlockPos(-55,200,73));
        expect("shelter empty",food(),0);
        src.m_59640_(null);
        for(int i=0;i<src.m_6643_();i++)if(!src.m_8020_(i).m_41619_())dst.m_6836_(i,src.m_7407_(i,64));
        src.m_6596_(); dst.m_6596_();
        expect("moved provisions",food(),5);
    }
    private void stat(String tag,int hp,int atk){
        String one="@e[tag="+tag+",type=minecraft:zombie,limit=1,sort=nearest]";
        int health=cmd("attribute "+one+" minecraft:generic.max_health get 100");
        int damage=cmd("attribute "+one+" minecraft:generic.attack_damage get 100");
        log("ATTR "+tag+" maxHp="+health/100.0+" damage="+damage/100.0);
        expect(tag+" HP x100",health,hp*100);
        expect(tag+" ATK x100",damage,atk*100);
    }
    private void controls(int night){
        // Same position and vanilla attributes. Only the temporary reference entity is discarded.
        cmd("summon minecraft:zombie -48.5 200 63.5 {Tags:[\"bw_reference\"],NoAI:1b,Silent:1b}");
        stat("bw_reference",20,3);
        for(var m:level.m_45976_(Zombie.class,SITE))if(m.m_19880_().contains("bw_reference"))m.m_146870_();
        stat("bw_wave"+night,night==1?20:24,night==1?3:4);
    }
    private void pass(int t){
        long ticks=level.m_46467_()-firstTick;
        log("elapsedGameTicks="+ticks+" serverCallbacks="+t);
        require("world actually ticked",ticks>=t-1 && t>10);
        long[] times=Arrays.stream(server.f_129748_).filter(x->x>0).sorted().toArray();
        if(times.length>0)log(String.format(Locale.ROOT,"MSPT rolling n=%d p50=%.3f p95=%.3f max=%.3f",
            times.length,times[(times.length-1)/2]/1e6,times[(int)Math.ceil(.95*times.length)-1]/1e6,times[times.length-1]/1e6));
        log("PASS "+step+" checks="+checks);
        finished.set(true);
    }
    private void seed(int t){
        if(t==0){
            // Isolated control only. Nothing in the player-facing pack changes these gamerules.
            cmd("gamerule doMobSpawning false");
            cmd("gamerule doWeatherCycle false");
            cmd("weather clear");
            cmd("time set 1000");cmd("difficulty normal");
            cmd(STATUS+"start");
            expect("no accidental placement",cmd("execute if data storage b01:site started"),0);
            cmd("tag @p add bw_test");cmd(STATUS+"start");
            verifySite();
            require("guard waiting",guards().size()==1&&guards().get(0).m_21223_()==1f);
            cmd("tp @p -57.5 200 53.5");
            buyOnce();
            cmd("tag @p add bw_test");cmd(STATUS+"start");verifyReceipt();cmd("tag @p remove bw_test");
            cmd("tp @p -58.5 200 77.5");
            cmd("time set 14000");
        }
        if(t==30){
            checkpoint(0,0,0);
            expect("pre-outbreak street zombies",level.m_45976_(Zombie.class,SITE).size(),0);
            cmd("time set 23997");
        }
        if(t==50){
            checkpoint(1,0,0);
            expect("day 1",score("day"),1);
            moveFood();
            cmd("time set 36996");
        }
        if(t==75){
            checkpoint(1,1,0);
            int count=entities("@e[type=minecraft:zombie,tag=bw_wave1]");
            expect("first wave size",count,2);
            controls(1);
            for(int i=0;i<4;i++)cmd("function bw:check");
            checkpoint(1,1,0);
            expect("same-night replay does not spawn",entities("@e[tag=bw_wave1]"),count);
            expect("HUD balance",cmd("scoreboard players get @p bw_cash"),1);
            pass(t);
        }
    }
    private void fork(int t){
        if(t==0){
            checkpoint(1,1,0);
            expect("night one survived restart",entities("@e[tag=bw_wave1]"),2);
            verifyReceipt();
            expect("saved provisions",food(),5);
            expect("no refill",cmd("execute if data block -61 200 55 LootTable"),0);
            cmd("function bw:check");
            cmd("time set 38000");
        }
        if(t==25){
            checkpoint(1,1,0);
            expect("no duplicate in restored night",entities("@e[tag=bw_wave1]"),2);
            cmd("time set 48005");
        }
        if(t==55){
            expect("day 2",score("day"),2);
            checkpoint(1,1,0);
            expect("guard count",guards().size(),1);
            expect("guard pre-split HP",(int)guards().get(0).m_21223_(),1);
            log("fork guard id="+guards().get(0).m_20148_());
            expect("repair supplies",cmd("clear @p minecraft:iron_ingot 0"),3);
            expect("camp quiet",attackers().size(),0);
            pass(t);
        }
    }
    private void service(IronGolem guard){
        var inv=player.m_150109_();
        cmd("tp @p -39.5 200 75.9");
        require("repair in reach",player.m_20270_(guard)<3);
        int old=inv.f_35977_,slot=0;
        while(slot<9&&!inv.m_8020_(slot).m_41720_().toString().equals("iron_ingot"))slot++;
        require("ingots in hotbar",slot<9);
        inv.f_35977_=slot;
        try {
            for(int n=1;n<=3;n++){
                player.m_36157_(guard,InteractionHand.MAIN_HAND);
                expect("vanilla repair "+n,(int)guard.m_21223_(),1+25*n);
            }
        } finally {inv.f_35977_=old;}
        cmd("tp @p -58.5 200 77.5");
    }
    private int peakAttackers=0;
    private void observe(int t,boolean aid){
        peakAttackers=Math.max(peakAttackers,attackers().size());
        if(t==0){
            checkpoint(1,1,0);
            expect("same input guard",guards().size(),1);
            var guard=guards().get(0);
            log("fork guard id="+guard.m_20148_());
            expect("initial HP",(int)guard.m_21223_(),1);
            expect("initial repair supply",cmd("clear @p minecraft:iron_ingot 0"),3);
            if(aid) service(guard);
            expect("ingots left",cmd("clear @p minecraft:iron_ingot 0"),aid?0:3);
            expect("HP before contact",(int)guard.m_21223_(),aid?76:1);
            cmd("time set 60996");
        }
        if(t==20){
            checkpoint(1,1,1);
            expect("confirmed contact",score("contact"),1);
            expect("second road wave",entities("@e[tag=bw_wave2]"),2);
            controls(2);
        }
        if(t%20==0) reportCamp(t);
        if(t==120){
            cmd("function bw:check");cmd("function bw:check");
            checkpoint(1,1,1);
            expect("second road wave stable",entities("@e[tag=bw_wave2]"),2);
        }
        if(t==360){
            expect("two attackers entered camp",peakAttackers,2);
            reportOutcome(aid);
            pass(t);
        }
    }
    private void readBack(int t,boolean aid){
        if(t==30){
            checkpoint(1,1,1);
            verifyReceipt();
            expect("stored food",food(),5);
            reportOutcome(aid);
            cmd("time set 71000");
        }
        if(t==55){
            checkpoint(1,1,1);
            reportOutcome(aid);
            cmd("time set 72005");
        }
        if(t==85){
            checkpoint(1,1,1);
            expect("dawn after second night",score("end"),1);
            reportOutcome(aid);
            pass(t);
        }
    }
    private void reportCamp(int t){
        var g=guards();var z=attackers();
        log("CAMP t="+t+" dayTime="+level.m_46468_()+" guards="+g.size()+" guardHP="+
            g.stream().map(q->q.m_21223_()).toList()+" invaders="+z.size()+" zombieHP="+
            z.stream().map(q->q.m_21223_()).toList()+" status="+score("camp"));
    }
    private void reportOutcome(boolean aid){
        reportCamp(counter-3);
        int n=0;
        for(var mob:level.m_45976_(net.minecraft.world.entity.LivingEntity.class,CAMP)){
            if(!mob.m_6084_())continue;
            if(aid)require("camp occupied by guard only",mob instanceof IronGolem);
            else require("camp occupied by zombies only",mob instanceof Zombie);
            n++;
        }
        require("camp not empty",n>0);
        expect("surviving guard",guards().size(),aid?1:0);
        // A defender can kill one of the attackers before going down.
        // Check exclusive occupancy, not an invented fixed survivor count.
        int live=attackers().size();
        if(aid) expect("no living attackers in held camp",live,0);
        else require("lost camp has only living raiders",live==n && live>=1 && live<=2);
        expect("camp status",score("camp"),aid?1:-1);
    }
}
