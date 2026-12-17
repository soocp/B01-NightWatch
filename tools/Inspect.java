import com.electronwill.nightconfig.core.UnmodifiableConfig;
import com.electronwill.nightconfig.toml.TomlParser;
import com.google.gson.Gson;
import java.nio.file.Path;
import java.io.StringReader;
import java.util.*;
import java.util.jar.JarFile;
import static java.nio.charset.StandardCharsets.UTF_8;

// Read local declarations only. Do not load, initialize, or extract any mod classes.
public final class Inspect {
  public static void main(String[] args) throws Exception {
    try (JarFile jar=new JarFile(Path.of(args[0]).toFile(),false)) {
      var entry=jar.getJarEntry("META-INF/mods.toml");
      if(entry==null) throw new IllegalArgumentException("Missing Forge mods.toml");
      String source;
      try(var in=jar.getInputStream(entry)){
        var bytes=in.readNBytes(1048577);
        if(bytes.length>1048576) throw new IllegalArgumentException("Large mods.toml");
        source=new String(bytes,UTF_8);
      }
      var meta=new TomlParser().parse(new StringReader(source));
      var manifest=jar.getManifest();
      String impl=manifest==null?null:manifest.getMainAttributes().getValue("Implementation-Version");
      Map<String,Object> res=new LinkedHashMap<>();
      res.put("loader",meta.get("modLoader"));
      res.put("loaderVersion",meta.get("loaderVersion"));
      res.put("license",meta.get("license"));
      res.put("jarInJar",jar.getJarEntry("META-INF/jarjar/metadata.json")!=null);
      List<Map<String,Object>> mods=new ArrayList<>();
      List<? extends UnmodifiableConfig> list=meta.get("mods");
      if(list==null||list.isEmpty()) throw new IllegalArgumentException("Empty mod list");
      for(var mod:list) {
        String id=mod.get("modId"), v=mod.get("version");
        if(impl!=null && v!=null) v=v.replace("$"+"{file.jarVersion}",impl);
        Map<String,Object> record=new LinkedHashMap<>();
        record.put("id",id); record.put("declaredVersion",v);
        List<? extends UnmodifiableConfig> deps=meta.get("dependencies."+id);
        List<Map<String,Object>> edges=new ArrayList<>();
        if(deps!=null) for(var dep:deps){
          Map<String,Object> item=new LinkedHashMap<>();
          for(String key:List.of("modId","mandatory","versionRange","ordering","side"))
            item.put(key,dep.get(key));
          edges.add(item);
        }
        record.put("deps",edges); mods.add(record);
      }
      res.put("mods",mods);
      System.out.println(new Gson().toJson(res));
    }
  }
}
