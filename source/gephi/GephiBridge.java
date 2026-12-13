import java.io.File;
import java.util.*;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.transform.TransformerFactory;
import javax.xml.transform.OutputKeys;
import javax.xml.transform.dom.DOMSource;
import javax.xml.transform.stream.StreamResult;
import org.w3c.dom.Element;
import org.w3c.dom.Document;
import org.gephi.graph.api.GraphController;
import org.gephi.graph.api.GraphModel;
import org.gephi.graph.api.Node;
import org.gephi.project.api.ProjectController;
import org.gephi.layout.plugin.forceAtlas2.ForceAtlas2;
import org.openide.util.Lookup;

/** Real Gephi Toolkit 0.11.3 graph and ForceAtlas2. Preserve the source GEXF attributes and edge types. */
public class GephiBridge {
    public static void main(String[] args) throws Exception {
        if (args.length != 2) throw new IllegalArgumentException("input.gexf output.gexf");
        var parser=DocumentBuilderFactory.newInstance();
        parser.setNamespaceAware(true);
        parser.setFeature("http://apache.org/xml/features/disallow-doctype-decl",true);
        parser.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD,"");
        parser.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA,"");
        Document xml=parser.newDocumentBuilder().parse(new File(args[0]));
        var nodeList=xml.getElementsByTagNameNS("*","node");
        var edgeList=xml.getElementsByTagNameNS("*","edge");
        // Construct a directed, typed multigraph explicitly: three node pairs carry two different relations.
        ProjectController project=Lookup.getDefault().lookup(ProjectController.class);
        project.newProject();
        GraphModel model=Lookup.getDefault().lookup(GraphController.class).getGraphModel(project.getCurrentWorkspace());
        var graph=model.getDirectedGraph();
        Map<String,Node> nodes=new LinkedHashMap<>();
        Map<String,Element> positions=new LinkedHashMap<>();
        for(int i=0;i<nodeList.getLength();i++) {
            Element src=(Element)nodeList.item(i);String id=src.getAttribute("id");
            Node n=model.factory().newNode(id);n.setLabel(src.getAttribute("label"));n.setSize(8f);
            Element pos=(Element)src.getElementsByTagNameNS("*","position").item(0);
            n.setX(Float.parseFloat(pos.getAttribute("x")));n.setY(Float.parseFloat(pos.getAttribute("y")));
            graph.addNode(n);nodes.put(id,n);positions.put(id,pos);
        }
        Map<String,Integer> types=new HashMap<>();
        for(int i=0;i<edgeList.getLength();i++) {
            Element src=(Element)edgeList.item(i);String kind=src.getAttribute("kind");
            int type=types.computeIfAbsent(kind,model::addEdgeType);
            var edge=model.factory().newEdge(src.getAttribute("id"),nodes.get(src.getAttribute("source")),nodes.get(src.getAttribute("target")),type,1.0,true);
            graph.addEdge(edge);
        }
        System.out.printf("[GEPHI] Graph API: %d nodes / %d edges%n",graph.getNodeCount(),graph.getEdgeCount());
        if(graph.getNodeCount()!=165||graph.getEdgeCount()!=289)throw new IllegalStateException("Gephi graph count mismatch");
        ForceAtlas2 layout=new ForceAtlas2(null);
        layout.setGraphModel(model);layout.resetPropertiesValues();layout.initAlgo();
        int passes=0;
        try {
            for(int i=0;i<300&&layout.canAlgo();i++){
                layout.goAlgo();passes++;
                if(i%50==0)System.out.printf("[GEPHI] ForceAtlas2 pass %d%n",i+1);
            }
        }finally{layout.endAlgo();}
        boolean changed=false;
        for(var entry:nodes.entrySet()) {
            Node n=entry.getValue();Element pos=positions.get(entry.getKey());
            if(!Float.isFinite(n.x())||!Float.isFinite(n.y()))throw new IllegalStateException("Non-finite layout coordinate");
            if(Math.hypot(n.x()-Double.parseDouble(pos.getAttribute("x")),n.y()-Double.parseDouble(pos.getAttribute("y")))>0.001)changed=true;
            pos.setAttribute("x",Float.toString(n.x()));pos.setAttribute("y",Float.toString(n.y()));
        }
        if(passes==0||!changed)throw new IllegalStateException("ForceAtlas2 did not change positions");
        // Serialize the original GEXF with the actual Gephi-computed coordinates. Keep all scientific metadata.
        var transformer=TransformerFactory.newInstance();transformer.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD,"");transformer.setAttribute(XMLConstants.ACCESS_EXTERNAL_STYLESHEET,"");
        var writer=transformer.newTransformer();writer.setOutputProperty(OutputKeys.ENCODING,"UTF-8");writer.transform(new DOMSource(xml),new StreamResult(new File(args[1])));
        System.out.printf("[GEPHI] Completed %d real ForceAtlas2 passes; coordinates saved in %s%n",passes,args[1]);
    }
}
