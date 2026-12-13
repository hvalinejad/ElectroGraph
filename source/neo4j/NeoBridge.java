import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import org.neo4j.dbms.api.DatabaseManagementService;
import org.neo4j.dbms.api.DatabaseManagementServiceBuilder;
import org.neo4j.graphdb.GraphDatabaseService;
import org.neo4j.graphdb.Result;
import org.neo4j.graphdb.Transaction;
import org.neo4j.configuration.GraphDatabaseSettings;

/** Real Neo4j Community embedded database, private stdin/stdout protocol (no Bolt/HTTP listener). */
public class NeoBridge {
    static final ObjectMapper JSON = new ObjectMapper();
    static final Set<String> TYPES = Set.of("CONCEPT", "DERIVATION", "HISTORICAL");
    static GraphDatabaseService db;
    static void send(Object o) throws IOException {
        System.out.write(("EG:" + JSON.writeValueAsString(o) + "\n").getBytes(StandardCharsets.UTF_8));
        System.out.flush();
    }
    static List<Map<String,Object>> query(String cypher, Map<String,Object> params) {
        try (Transaction tx = db.beginTx(); Result result = tx.execute(cypher, params)) {
            List<Map<String,Object>> rows = new ArrayList<>();
            while (result.hasNext()) rows.add(new LinkedHashMap<>(result.next()));
            tx.commit(); return rows;
        }
    }
    static List<Map<String,Object>> query(String q) { return query(q, Map.of()); }
    @SuppressWarnings("unchecked")
    static List<Map<String,Object>> rows(Map<String,Object> data, String key) {
        return (List<Map<String,Object>>) data.get(key);
    }
    static void seed(Map<String,Object> data) {
        query("CREATE CONSTRAINT formula_id IF NOT EXISTS FOR (n:Formula) REQUIRE n.id IS UNIQUE");
        query("CREATE CONSTRAINT category_id IF NOT EXISTS FOR (n:Category) REQUIRE n.id IS UNIQUE");
        query("UNWIND $rows AS row MERGE (c:Category {id:row.id}) SET c += row", Map.of("rows", rows(data,"categories")));
        query("UNWIND $rows AS row MERGE (n:Formula {id:row.id}) SET n += row WITH n,row MATCH (c:Category {id:row.category}) MERGE (n)-[:IN_CATEGORY]->(c)", Map.of("rows", rows(data,"nodes")));
        for (String type: TYPES) query("UNWIND $rows AS row MATCH (a:Formula {id:row.source}),(b:Formula {id:row.target}) MERGE (a)-[r:"+type+"]->(b) SET r.reference=row.reference", Map.of("rows",rows(data,"edges").stream().filter(e->type.equals(e.get("type"))).toList()));
    }
    static Object graph() {
        return Map.of("categories",query("MATCH (c:Category) RETURN properties(c) AS item ORDER BY c.order,c.id").stream().map(r->r.get("item")).toList(),
                      "nodes",query("MATCH (n:Formula) RETURN properties(n) AS item ORDER BY n.id").stream().map(r->r.get("item")).toList(),
                      "edges",query("MATCH (a:Formula)-[r:CONCEPT|DERIVATION|HISTORICAL]->(b:Formula) RETURN a.id AS source,b.id AS target,type(r) AS type,r.reference AS reference ORDER BY source,target,type"));
    }
    static Object path(Map<String,Object> in) {
        String start = (String)in.get("start"), end = (String)in.get("end"), kind = (String)in.getOrDefault("kind","all");
        if(start==null||end==null||!(kind.equals("all")||TYPES.contains(kind))) throw new IllegalArgumentException("Invalid path parameters");
        List<?> known = (List<?>)query("MATCH (n:Formula) WHERE n.id IN $ids RETURN collect(n.id) AS ids",Map.of("ids",List.of(start,end))).get(0).get("ids");
        if(known.size()!=(start.equals(end)?1:2)) throw new IllegalArgumentException("Unknown formula");
        if(start.equals(end)) return Map.of("nodes",List.of(start),"edges",List.of());
        String rel=kind.equals("all")?"CONCEPT|DERIVATION|HISTORICAL":kind;
        String arrow=Boolean.TRUE.equals(in.get("directed"))?"->":"-";
        var result=query("MATCH (a:Formula {id:$start}),(b:Formula {id:$end}), p=shortestPath((a)-[:"+rel+"*1..20]"+arrow+"(b)) RETURN [n IN nodes(p) | n.id] AS nodes, [r IN relationships(p) | {source:startNode(r).id,target:endNode(r).id,type:type(r),reference:r.reference}] AS edges",Map.of("start",start,"end",end));
        return result.isEmpty()?Map.of("nodes",List.of(),"edges",List.of()):result.get(0);
    }
    @SuppressWarnings("unchecked")
    public static void main(String[] args) throws Exception {
        if(args.length!=2) throw new IllegalArgumentException("graph.json db-directory");
        Map<String,Object> data=JSON.readValue(Path.of(args[0]).toFile(),Map.class);
        DatabaseManagementService service=new DatabaseManagementServiceBuilder(Path.of(args[1])).setConfig(GraphDatabaseSettings.pagecache_memory,128L*1024*1024).build();
        try {
            System.err.println("[NEO4J] Database service started; seeding graph.");
            db=service.database("neo4j"); seed(data);
            long n=((Number)query("MATCH (n:Formula) RETURN count(n) AS n").get(0).get("n")).longValue();
            long e=((Number)query("MATCH (:Formula)-[r:CONCEPT|DERIVATION|HISTORICAL]->(:Formula) RETURN count(r) AS n").get(0).get("n")).longValue();
            if(n!=rows(data,"nodes").size()||e!=rows(data,"edges").size()) throw new IllegalStateException("Seed count mismatch");
            send(Map.of("ok",true,"mode","neo4j","nodes",n,"edges",e));
            try(BufferedReader reader=new BufferedReader(new InputStreamReader(System.in,StandardCharsets.UTF_8))) {
                String line; while((line=reader.readLine())!=null){
                    try {
                        Map<String,Object> request=JSON.readValue(line,Map.class);
                        String op=(String)request.get("op"); if("quit".equals(op)) break;
                        Object result=switch(op){case "health"->{query("RETURN 1 AS ok");yield Map.of("status","ok","mode","neo4j");} case "graph"->graph();case "path"->path(request);default->throw new IllegalArgumentException("Unknown command");};
                        send(Map.of("ok",true,"data",result));
                    }catch(Exception ex){ex.printStackTrace(System.err);send(Map.of("ok",false,"error",ex.toString()));}
                }
            }
        } finally {service.shutdown();}
    }
}
