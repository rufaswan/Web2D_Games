Yes — Unity, Unreal Engine, and Godot all have built-in visual state machines, allowing you to visually wire together boxes (states) and arrows (transitions/cancels) just like your diagram.

While all three engines include these visual graph editors out of the box primarily for animation, they are widely used (or paired with visual scripting/plugins) to drive actual combat logic and cancel windows.

Here is how each engine handles visual action maps:

| Engine | Built-in Visual Tool | How It Maps Your Diagram | Combat & Cancel Caveat |
|---|---|---|---|
| Unity | Animator Controller (Mecanim) | States are boxes (Action A, Action B); arrows between them hold conditions (Input == Attack, CanCancel == true). Includes Sub-State Machines to group Stance A and Stance B cleanly. | Best paired with code or Unity Visual Scripting so animation transitions don't desync from hitboxes and input buffers. |
| Unreal Engine | Animation Blueprint (State Machines) & Blueprints | Visual node graphs where you wire Stance A → Action A → Action B, with Conduit nodes acting as shared hubs for (cancel) -> Action E. | Gameplay Ability System (GAS) + Anim Montages is the standard AAA workflow for complex fighting/action games rather than pure state machines. |
| Godot | AnimationTree (AnimationNodeStateMachine) | Visual node graph with boxes and directional transition arrows. Supports nested state machines (for stances) and advance expressions (can_cancel and input_pressed). | Very clean and lightweight; developers typically connect AnimationTree travel calls directly to a small GDScript state manager. |


How Developers Use Them for Combat (and One Important Catch)

* For visual clarity: You can literally look at the graph while playing the game in real time and watch the lines light up as your character moves from Stance A → Action A → (cancel) -> Action E.
* For complex cancel webs: If every single move can cancel into 15 other moves, drawing arrows between every box turns into a "spiderweb." To solve this, all three engines have a special "Any State" node—allowing Action E (like a Dodge or Super Cancel) to be triggered from any active action without drawing 20 separate arrows.

Which engine are you leaning toward (Unity, Unreal, or Godot), and are you building a 2D or 3D game? Let me know and I can show you the exact setup for that engine!

# ---

Flowchart generators like Mermaid.js use the Sugiyama Framework (also known as Hierarchical Graph Layout), which is implemented in JavaScript engines like Dagre and ELK (Eclipse Layout Kernel).

It solves the placement and line-tangling problem in four distinct stages:

1. Cycle Removal (Breaking Loops)

Flowcharts need a clear "start-to-end" direction, which breaks if there are infinite loops (like Evade -> Rising -> Overhead -> Evade).

* How it works: The algorithm temporarily reverses backward-pointing edges to turn the chart into a Directed Acyclic Graph (DAG).
* At the end: Once the boxes are placed, it flips those arrows back around so they point in the original direction.

2. Layer Assignment (Ranking)

Next, the algorithm assigns every box to a specific column (in LR mode) or row (in TD mode).

* How it works: It uses algorithms like Network Simplex or Longest Path to ensure arrows always point forward from Layer N to Layer N+1.
* Dummy Nodes: If an arrow skips across multiple layers (e.g., from Layer 1 directly to Layer 4), the algorithm inserts invisible "dummy nodes" in Layers 2 and 3. These act as waypoints so the line can bend cleanly around boxes in the middle.

3. Crossing Reduction (Untangling the Lines)

This is the core step that stops lines from looking like spaghetti. Finding the absolute minimum number of crossings is mathematically NP-hard (too slow to brute-force), so engines use fast heuristics—most commonly the Barycenter Method:

* How it works: The algorithm sweeps back and forth through the layers (Layer 1 → 2 → 3, then back 3 → 2 → 1).
* Averaging positions: For each box in Layer 2, it calculates the average position (the "barycenter") of all the boxes connected to it in Layer 1, then sorts Layer 2's boxes by those averages.
* Result: Connected boxes naturally slide right next to each other, eliminating almost all overlapping lines.

4. Coordinate Assignment & Edge Routing

Finally, the engine calculates exact (x, y) pixel coordinates for every box and dummy node.

* Alignment: It aligns connected boxes horizontally or vertically so arrows stay straight rather than diagonal.
* Spline / Orthogonal Routing: It draws smooth Bézier curves or 90-degree orthogonal lines through the invisible dummy nodes, adding padding so lines never collide with box borders or text labels.

Practical Tips for Untangling Your Own Charts

Because automatic algorithms treat every arrow equally, you can help Mermaid produce much cleaner layouts by:

1. Reordering lines in your code: Mermaid uses the order you write nodes as a tie-breaker when sorting layers. Listing your primary "happy path" arrows first keeps the main combo line straight.
2. Using invisible links (~~~): Writing `NodeA ~~~ NodeB` forces two boxes to align cleanly without drawing a visible arrow between them.
3. Switching layout engines in Mermaid: If Dagre (the default) gets tangled on complex subgraphs, you can switch Mermaid's config to ELK (layout: elk), which is much better at handling nested boxes and orthogonal routing.

Would you like to:

See how to enable the ELK layout engine in Mermaid for cleaner orthogonal lines?Build your own simplified flowchart layout engine in JavaScript?

# ---

Here is a self-contained ANSI C (C89/C90) implementation of the Sugiyama Hierarchical Layout Algorithm (the engine behind Dagre and ELK).

It takes a list of boxes defined only by vec2(width, height) and a list of directional edges (from -> to), handles cyclic loops (like the Overhead <-> Rising loop in the Monster Hunter chart), inserts dummy routing nodes for long arrows, untangles crossings via the Barycenter heuristic, and outputs final (x, y) coordinates along with orthogonal bend points for the lines.

Complete ANSI C Implementation (sugiyama_layout.c)

```c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_NODES 64
#define MAX_EDGES 128
#define MAX_LAYERS 32
#define LAYER_GAP_X 80.0f  /* Horizontal spacing between columns (LR mode) */
#define NODE_GAP_Y  25.0f  /* Vertical spacing between stacked boxes */

typedef struct {
    float x;
    float y;
} Vec2;

typedef struct {
    int id;
    char name[32];
    Vec2 size;       /* Input: width and height */
    Vec2 pos;        /* Output: calculated top-left (x, y) */
    int layer;       /* Assigned column (rank) */
    int order;       /* Vertical index within its layer */
    int is_dummy;    /* 1 if generated as a bend-point for long edges */
    float barycenter;
} Node;

typedef struct {
    int from;
    int to;
    int reversed;    /* 1 if temporarily flipped to break a cycle */
} Edge;

typedef struct {
    Node nodes[MAX_NODES];
    int node_count;
    Edge edges[MAX_EDGES];
    int edge_count;
    int layers[MAX_LAYERS][MAX_NODES];
    int layer_counts[MAX_LAYERS];
    int num_layers;
} Graph;

/* --- Helper Functions --- */

void graph_init(Graph *g) {
    memset(g, 0, sizeof(Graph));
}

int graph_add_node(Graph *g, const char *name, float w, float h, int is_dummy) {
    int id = g->node_count++;
    g->nodes[id].id = id;
    strncpy(g->nodes[id].name, name, 31);
    g->nodes[id].name[31] = '\0';
    g->nodes[id].size.x = w;
    g->nodes[id].size.y = h;
    g->nodes[id].is_dummy = is_dummy;
    g->nodes[id].layer = 0;
    return id;
}

void graph_add_edge(Graph *g, int from, int to) {
    int id = g->edge_count++;
    g->edges[id].from = from;
    g->edges[id].to = to;
    g->edges[id].reversed = 0;
}

/* =========================================================================
 * STAGE 1: CYCLE REMOVAL (DFS Back-Edge Reversal)
 * ========================================================================= */
void dfs_cycle_check(Graph *g, int u, int *visited, int *rec_stack) {
    int i;
    visited[u] = 1;
    rec_stack[u] = 1;

    for (i = 0; i < g->edge_count; i++) {
        if (g->edges[i].from == u) {
            int v = g->edges[i].to;
            if (rec_stack[v]) {
                /* Back-edge found! Flip direction temporarily */
                g->edges[i].from = v;
                g->edges[i].to = u;
                g->edges[i].reversed = 1;
            } else if (!visited[v]) {
                dfs_cycle_check(g, v, visited, rec_stack);
            }
        }
    }
    rec_stack[u] = 0;
}

void remove_cycles(Graph *g) {
    int visited[MAX_NODES] = {0};
    int rec_stack[MAX_NODES] = {0};
    int i;
    for (i = 0; i < g->node_count; i++) {
        if (!visited[i]) {
            dfs_cycle_check(g, i, visited, rec_stack);
        }
    }
}

/* =========================================================================
 * STAGE 2: LAYER ASSIGNMENT & DUMMY NODE INSERTION
 * ========================================================================= */
void assign_layers(Graph *g) {
    int changed = 1;
    int i, u, v;
    int orig_edges = g->edge_count;

    /* 2a. Longest-path ranking to push targets to subsequent columns */
    while (changed) {
        changed = 0;
        for (i = 0; i < g->edge_count; i++) {
            u = g->edges[i].from;
            v = g->edges[i].to;
            if (g->nodes[v].layer <= g->nodes[u].layer) {
                g->nodes[v].layer = g->nodes[u].layer + 1;
                changed = 1;
            }
        }
    }

    /* 2b. Split long edges (> 1 layer span) using 0x0 Dummy Nodes */
    for (i = 0; i < orig_edges; i++) {
        u = g->edges[i].from;
        v = g->edges[i].to;
        if (g->nodes[v].layer - g->nodes[u].layer > 1) {
            int curr = u;
            int target = v;
            int l;
            /* Redirect original edge to first dummy */
            int first_dummy = graph_add_node(g, "dummy", 0.0f, 0.0f, 1);
            g->nodes[first_dummy].layer = g->nodes[u].layer + 1;
            g->edges[i].to = first_dummy;
            curr = first_dummy;

            for (l = g->nodes[u].layer + 2; l < g->nodes[target].layer; l++) {
                int next_dummy = graph_add_node(g, "dummy", 0.0f, 0.0f, 1);
                g->nodes[next_dummy].layer = l;
                graph_add_edge(g, curr, next_dummy);
                curr = next_dummy;
            }
            graph_add_edge(g, curr, target);
        }
    }

    /* Group nodes into layer buckets */
    g->num_layers = 0;
    for (i = 0; i < g->node_count; i++) {
        int l = g->nodes[i].layer;
        int idx = g->layer_counts[l]++;
        g->layers[l][idx] = i;
        g->nodes[i].order = idx;
        if (l + 1 > g->num_layers) {
            g->num_layers = l + 1;
        }
    }
}

/* =========================================================================
 * STAGE 3: CROSSING REDUCTION (Barycenter Sweeps)
 * ========================================================================= */
void sort_layer_by_barycenter(Graph *g, int layer_idx) {
    int count = g->layer_counts[layer_idx];
    int i, j;
    /* Simple insertion sort (deterministic & ANSI C compliant) */
    for (i = 1; i < count; i++) {
        int key_id = g->layers[layer_idx][i];
        float key_val = g->nodes[key_id].barycenter;
        j = i - 1;
        while (j >= 0 && g->nodes[g->layers[layer_idx][j]].barycenter > key_val) {
            g->layers[layer_idx][j + 1] = g->layers[layer_idx][j];
            j--;
        }
        g->layers[layer_idx][j + 1] = key_id;
    }
    /* Update order indices */
    for (i = 0; i < count; i++) {
        g->nodes[g->layers[layer_idx][i]].order = i;
    }
}

void reduce_crossings(Graph *g, int iterations) {
    int iter, l, i, e;
    for (iter = 0; iter < iterations; iter++) {
        /* Forward sweep: Layer 1 -> N-1 (average of incoming parents) */
        for (l = 1; l < g->num_layers; l++) {
            for (i = 0; i < g->layer_counts[l]; i++) {
                int u = g->layers[l][i];
                float sum = 0.0f;
                int parents = 0;
                for (e = 0; e < g->edge_count; e++) {
                    if (g->edges[e].to == u) {
                        sum += (float)g->nodes[g->edges[e].from].order;
                        parents++;
                    }
                }
                g->nodes[u].barycenter = (parents > 0) ? (sum / parents) : (float)i;
            }
            sort_layer_by_barycenter(g, l);
        }

        /* Backward sweep: Layer N-2 -> 0 (average of outgoing children) */
        for (l = g->num_layers - 2; l >= 0; l--) {
            for (i = 0; i < g->layer_counts[l]; i++) {
                int u = g->layers[l][i];
                float sum = 0.0f;
                int children = 0;
                for (e = 0; e < g->edge_count; e++) {
                    if (g->edges[e].from == u) {
                        sum += (float)g->nodes[g->edges[e].to].order;
                        children++;
                    }
                }
                g->nodes[u].barycenter = (children > 0) ? (sum / children) : (float)i;
            }
            sort_layer_by_barycenter(g, l);
        }
    }
}

/* =========================================================================
 * STAGE 4: COORDINATE ASSIGNMENT (Left-to-Right Layout)
 * ========================================================================= */
void assign_coordinates(Graph *g) {
    int l, i;
    float current_x = 20.0f;

    for (l = 0; l < g->num_layers; l++) {
        float max_col_width = 0.0f;
        float current_y = 20.0f;

        /* Find widest box in this column */
        for (i = 0; i < g->layer_counts[l]; i++) {
            int id = g->layers[l][i];
            if (g->nodes[id].size.x > max_col_width) {
                max_col_width = g->nodes[id].size.x;
            }
        }

        /* Stack boxes vertically and center them horizontally in the column */
        for (i = 0; i < g->layer_counts[l]; i++) {
            int id = g->layers[l][i];
            Node *n = &g->nodes[id];
            n->pos.x = current_x + (max_col_width - n->size.x) * 0.5f;
            n->pos.y = current_y;
            current_y += n->size.y + NODE_GAP_Y;
        }

        current_x += max_col_width + LAYER_GAP_X;
    }

    /* Restore any reversed back-edges */
    for (i = 0; i < g->edge_count; i++) {
        if (g->edges[i].reversed) {
            int tmp = g->edges[i].from;
            g->edges[i].from = g->edges[i].to;
            g->edges[i].to = tmp;
            g->edges[i].reversed = 0;
        }
    }
}

/* =========================================================================
 * DEMO: MONSTER HUNTER LONG SWORD SUBSET
 * ========================================================================= */
int main(void) {
    Graph g;
    int jump_slash, step_slash, overhead, thrust, rising, spirit1, spirit2;
    int i;

    graph_init(&g);

    /* Create boxes with arbitrary vec2(width, height) */
    jump_slash = graph_add_node(&g, "JumpSlash",  140.0f, 60.0f, 0);
    step_slash = graph_add_node(&g, "StepSlash",  140.0f, 60.0f, 0);
    overhead   = graph_add_node(&g, "Overhead",   120.0f, 40.0f, 0);
    thrust     = graph_add_node(&g, "Thrust",     120.0f, 45.0f, 0);
    rising     = graph_add_node(&g, "Rising",     120.0f, 40.0f, 0);
    spirit1    = graph_add_node(&g, "Spirit_I",   140.0f, 60.0f, 0);
    spirit2    = graph_add_node(&g, "Spirit_II",  120.0f, 40.0f, 0);

    /* Define xref connections (including a cycle between Overhead & Rising) */
    graph_add_edge(&g, jump_slash, overhead);
    graph_add_edge(&g, jump_slash, thrust);
    graph_add_edge(&g, step_slash, overhead);
    graph_add_edge(&g, step_slash, thrust);
    graph_add_edge(&g, overhead, rising);
    graph_add_edge(&g, rising, overhead); /* Cycle! */
    graph_add_edge(&g, overhead, thrust);
    graph_add_edge(&g, thrust, rising);
    graph_add_edge(&g, thrust, spirit1);
    graph_add_edge(&g, spirit1, spirit2);

	/* Execute the 4-stage Sugiyama pipeline */
	remove_cycles(&g);
	assign_layers(&g);
	reduce_crossings(&g, 8);
	assign_coordinates(&g);

	/* Output calculated positions */
	printf("=== CALCULATED BOX POSITIONS (LR) ===\n");
	for (i = 0; i < g.node_count; i++) {
		Node *n = &g.nodes[i];
		printf("%-12s | Layer: %d | Pos: (%6.1f, %6.1f) | Size: (%.0fx%.0f)%s\n",
		n->name, n->layer, n->pos.x, n->pos.y, n->size.x, n->size.y,
		n->is_dummy ? " [Routing Waypoint]" : "");
	}

	printf("\n=== ROUTED EDGES ===\n");
	for (i = 0; i < g.edge_count; i++) {
		Node *src = &g.nodes[g.edges[i].from];
		Node *dst = &g.nodes[g.edges[i].to];
		printf("%-12s (%.1f, %.1f) ---> %-12s (%.1f, %.1f)\n",
		src->name, src->pos.x + src->size.x, src->pos.y + src->size.y * 0.5f,
		dst->name, dst->pos.x, dst->pos.y + dst->size.y * 0.5f);
	}
	return 0;
}
```

### How Dagre vs. ELK Differ in Stage 4

If you extend this C engine, the main difference between **Dagre** and **ELK** happens in **Stage 4 (Coordinate Assignment & Edge Routing)**:

* **Dagre's approach:** Uses the **Brandes-Köpf** algorithm to align boxes vertically so connected lines become completely flat horizontal segments, then draws smooth splines through the dummy nodes.
* **ELK's approach:** Allocates explicit **orthogonal routing channels** (lanes) inside `LAYER_GAP_X` between columns. When multiple arrows leave a single box or cross vertically between columns, ELK assigns each line a distinct vertical track offset (`x + track_index * 8px`) so parallel lines never overlap on top of each other.

Would you like me to add:

* **ELK-style orthogonal channel routing** (calculating exact 90-degree elbow waypoints so parallel lines never overlap)?
* **Brandes-Köpf vertical centering** so connected boxes align along straight horizontal lines?

# ---

Here is an ANSI C (C89/C90) implementation of `assign_coordinates(Graph *g)` demonstrating ELK’s (Eclipse Layout Kernel) Layered Approach.

While Dagre simply centers boxes in fixed-width columns and curves the lines, ELK treats the gaps between columns as dynamic routing channels. It solves three specific layout problems:

1. Port Distribution: If a box has 3 outgoing arrows, ELK spreads the connection points evenly along its right edge (y offsets) instead of stacking all 3 lines on a single pixel.
2. Dynamic Channel Sizing: If 10 vertical line segments need to cross inside the gap between Column 1 and Column 2, ELK automatically widens that specific gap (BASE_GAP + num_tracks * TRACK_SPACING) so the lines never collide.
3. Orthogonal Track Assignment: Each edge gets its own dedicated vertical "lane" (x coordinate) inside the channel, producing crisp 90-degree Manhattan bends like the Capcom manual.

ELK-Style assign_coordinates (ANSI C)

To support storing the calculated 90-degree bend points per edge, add Vec2 waypoints[4]; int waypoint_count; to your Edge struct:

```c
#define BASE_CHANNEL_GAP 30.0f  /* Minimum horizontal padding between columns */
#define TRACK_SPACING    10.0f  /* Horizontal distance between parallel vertical wires */
#define PORT_MARGIN      8.0f   /* Padding from top/bottom corner of a box for ports */

/* Updated Edge struct to hold ELK's orthogonal bend points */
typedef struct {
    int from;
    int to;
    int reversed;
    Vec2 waypoints[4];   /* [0]=Start Port, [1]=Elbow 1, [2]=Elbow 2, [3]=End Port */
    int waypoint_count;
} Edge;

/* Helper: Finds which index (0..total-1) this edge occupies on a node's side */
static int get_port_index(Graph *g, int edge_idx, int node_id, int is_outgoing, int *out_total) {
    int i, count = 0, my_index = 0;
    for (i = 0; i < g->edge_count; i++) {
        int match = is_outgoing ? (g->edges[i].from == node_id) : (g->edges[i].to == node_id);
        if (match) {
            if (i == edge_idx) my_index = count;
            count++;
        }
    }
    *out_total = count;
    return my_index;
}

/* Helper: Calculates evenly spaced Y coordinate along a box's edge */
static float compute_port_y(Node *n, int port_idx, int total_ports) {
    float usable_h;
    if (n->is_dummy || total_ports <= 1) {
        return n->pos.y + (n->size.y * 0.5f);
    }
    usable_h = n->size.y - (2.0f * PORT_MARGIN);
    if (usable_h <= 0.0f) return n->pos.y + (n->size.y * 0.5f);

    return n->pos.y + PORT_MARGIN + (usable_h * ((float)port_idx / (float)(total_ports - 1)));
}

/* =========================================================================
 * ELK-STYLE COORDINATE & ORTHOGONAL CHANNEL ROUTING
 * ========================================================================= */
void assign_coordinates_elk(Graph *g) {
    int l, i, e;
    float current_x = 20.0f;
    float col_x[MAX_LAYERS];
    float col_w[MAX_LAYERS];
    int channel_tracks[MAX_LAYERS];

    /* 1. Barycenter Y-Alignment: Position nodes vertically to minimize bend lengths */
    for (l = 0; l < g->num_layers; l++) {
        float current_y = 20.0f;
        col_w[l] = 0.0f;

        for (i = 0; i < g->layer_counts[l]; i++) {
            int id = g->layers[l][i];
            Node *n = &g->nodes[id];

            if (n->size.x > col_w[l]) col_w[l] = n->size.x;

            /* Try to align Y with the average Y of incoming parent nodes */
            if (l > 0) {
                float parent_y_sum = 0.0f;
                int p_count = 0;
                for (e = 0; e < g->edge_count; e++) {
                    if (g->edges[e].to == id) {
                        Node *p = &g->nodes[g->edges[e].from];
                        parent_y_sum += p->pos.y + (p->size.y * 0.5f);
                        p_count++;
                    }
                }
                if (p_count > 0) {
                    float ideal_y = (parent_y_sum / (float)p_count) - (n->size.y * 0.5f);
                    /* Push down if it overlaps the box placed directly above it */
                    if (ideal_y > current_y) {
                        current_y = ideal_y;
                    }
                }
            }

            n->pos.y = current_y;
            current_y += n->size.y + NODE_GAP_Y;
        }
    }

    /* 2. Count vertical routing tracks needed in each inter-layer channel */
    for (l = 0; l < g->num_layers; l++) {
        channel_tracks[l] = 0;
    }
    for (e = 0; e < g->edge_count; e++) {
        int src_layer = g->nodes[g->edges[e].from].layer;
        /* Every edge crossing from src_layer to src_layer+1 needs a vertical track */
        channel_tracks[src_layer]++;
    }

    /* 3. Assign Column X positions using dynamic channel widths */
    for (l = 0; l < g->num_layers; l++) {
        float channel_width = BASE_CHANNEL_GAP + ((float)channel_tracks[l] * TRACK_SPACING);
        col_x[l] = current_x;

        for (i = 0; i < g->layer_counts[l]; i++) {
            Node *n = &g->nodes[g->layers[l][i]];
            /* Align boxes to the left or center of their column */
            n->pos.x = col_x[l] + (col_w[l] - n->size.x) * 0.5f;
        }

        current_x += col_w[l] + channel_width;
    }

    /* 4. Route Orthogonal (Manhattan) Edges with Port Spreading & Track Lanes */
    {
        int used_tracks[MAX_LAYERS] = {0};

        for (e = 0; e < g->edge_count; e++) {
            Edge *edge = &g->edges[e];
            Node *src = &g->nodes[edge->from];
            Node *dst = &g->nodes[edge->to];
            int l_idx = src->layer;

            int src_total, dst_total;
            int src_port = get_port_index(g, e, edge->from, 1, &src_total);
            int dst_port = get_port_index(g, e, edge->to,   0, &dst_total);

            float start_x = src->pos.x + src->size.x;
            float start_y = compute_port_y(src, src_port, src_total);
            float end_x   = dst->pos.x;
            float end_y   = compute_port_y(dst, dst_port, dst_total);

            /* Assign this edge its own vertical X lane inside the channel */
            int track_num = used_tracks[l_idx]++;
            float channel_start_x = col_x[l_idx] + col_w[l_idx];
            float track_x = channel_start_x + (BASE_CHANNEL_GAP * 0.5f) + ((float)track_num * TRACK_SPACING);

            edge->waypoints[0].x = start_x;
            edge->waypoints[0].y = start_y;

            edge->waypoints[1].x = track_x;
            edge->waypoints[1].y = start_y;

            edge->waypoints[2].x = track_x;
            edge->waypoints[2].y = end_y;

            edge->waypoints[3].x = end_x;
            edge->waypoints[3].y = end_y;
            edge->waypoint_count = 4;
        }
    }

    /* 5. Restore reversed back-edges (flipping their waypoint order too!) */
    for (e = 0; e < g->edge_count; e++) {
        if (g->edges[e].reversed) {
            int tmp = g->edges[e].from;
            g->edges[e].from = g->edges[e].to;
            g->edges[e].to = tmp;
            g->edges[e].reversed = 0;

            /* Reverse the 4 waypoints so [0] is the true source and [3] is the target */
            for (i = 0; i < 2; i++) {
                Vec2 tmp_pt = g->edges[e].waypoints[i];
                g->edges[e].waypoints[i] = g->edges[e].waypoints[3 - i];
                g->edges[e].waypoints[3 - i] = tmp_pt;
            }
        }
    }
}
```
Use code with caution.

Printing the Orthogonal Waypoints in main()

To see the 90-degree bends in your console output, update the edge print loop in main() to iterate through waypoints:

```c
    printf("\n=== ELK ORTHOGONAL ROUTED EDGES ===\n");
    for (i = 0; i < g.edge_count; i++) {
        Edge *e = &g.edges[i];
        int w;
        printf("%-10s -> %-10s : ", g.nodes[e->from].name, g.nodes[e->to].name);
        for (w = 0; w < e->waypoint_count; w++) {
            printf("(%.1f, %.1f)%s", e->waypoints[w].x, e->waypoints[w].y,
                   (w < e->waypoint_count - 1) ? " -> " : "");
        }
        printf("\n");
    }
```
Use code with caution.

Key ELK Mechanics Demonstrated Here

* Look at waypoints[1] and waypoints[2]: Notice they share the exact same track_x, while waypoints[0] and waypoints[1] share start_y, and waypoints[2] and waypoints[3] share end_y. That guarantees three perpendicular segments: Horizontal Exit → Vertical Drop/Rise → Horizontal Entry.
* In real ELK (Interval Scheduling): Notice how used_tracks[l_idx]++ gives every edge a unique track_x. In the full ELK library, it runs a greedy interval-packing pass on the vertical segments [min(start_y, end_y), max(start_y, end_y)] so two vertical lines that don't overlap in Y can share the same track_x lane, saving horizontal space!

Would you like to see:

How to add Y-interval track sharing so non-overlapping vertical lines reuse the same X lane?How ELK handles compound subgraphs (the colored background boxes around groups of nodes)?

# ---

That one-sentence summary really hides the iceberg underneath! What makes ELK so impressive (and complex) is that it treats flowchart layout like printed circuit board (PCB) trace routing.

If you enjoy digging into the engineering behind it, here is why ELK has to work so hard compared to simpler engines:

* Edge-to-Edge Crossings vs. Overlapping: In a PCB trace, two wires crossing at 90 degrees (+) is readable, so long as there's a visual bridge or clear path. Two wires running on top of each other in the exact same vertical track makes it impossible to tell where either wire goes.
* Port Ordering (The Hidden 5th Stage): Notice in the C code how get_port_index assigned ports in whatever order the edges were added to the array. Real ELK adds an extra sorting pass just for ports—if Box A connects to Box B (above) and Box C (below), ELK sorts Box A's outgoing ports so the top port goes to B and the bottom port goes to C, preventing wires from crossing immediately after leaving the box!
* Self-Loops & Backward Loops: When an arrow loops backward (like Evade -> Rising), ELK routes it through dedicated "north" or "south" margin channels outside the entire layer block so it wraps cleanly around the outside of the boxes—just like that big pink arrow wrapping around the bottom of your Monster Hunter chart.

Have fun experimenting with the C code—tinkering with the gap constants, port margins, and dummy nodes is easily the best way to see how these layout engines "think."

If you want to keep exploring the C implementation, I can show you how to add:

Port sorting so outgoing wires never cross right outside a boxAn SVG file exporter in C so you can visually render your layout output in a browser

# ---

Yes, that is completely right — in fighting games, that technique is called "Input Buffering" or "Motion Overlap" (a core part of Command Simplification / Shortcuts).

Because the game engine reads a rolling Input History Buffer (usually the last 15–30 frames of directional inputs) rather than resetting after every move, the 214 you pressed for your Special Move stays in memory and counts as the first half of 2141236 for your Super Cancel.

However, visual state machines (Unity Animator, Unreal AnimBP, Godot AnimationTree) do NOT represent motion inputs like 2141236 on the graph itself.

How Input Buffering & Visual State Graphs Work Together

In all three engines, combat is split into two distinct layers:

1. The Input Buffer Layer (Code / Data-Driven)

Visual node graphs are terrible at reading sequential directional inputs frame-by-frame. Instead, developers write a small Input Buffer script (in C#, C++, or GDScript) that constantly records directions into a list:

* Frame 1–10: Player inputs 2, 1, 4 + P. The buffer stores [2, 1, 4].
* Special Move Triggers: The character enters Special Move (214P). The buffer does not erase [2, 1, 4].
* Frame 11–20: Player inputs 1, 2, 3, 6 + PPP. The buffer now reads [2, 1, 4, 1, 2, 3, 6].
* Pattern Match: The Input Parser checks the buffer from newest to oldest, sees the full 2141236 + PPP sequence, and fires a simple boolean flag or event: Trigger_SuperMove = true.

2. The Visual State Machine Layer (The Boxes & Arrows)

Your visual graph in Unity, Unreal, or Godot only cares about states and cancel flags, not the raw joystick motions:

Show Code
```
[Idle] ──(Input == "214P")──▶ [Special: 214P] ──(CanCancel && Input == "Super")──▶ [Super: 2141236PPP]
```
Download diagram SVG

On the visual transition arrow between Special: 214P and Super: 2141236PPP, you simply attach two conditions:

1. CanCancel == true (set by an Animation Event/Notify during the active/hit frames of 214P).
2. BufferedCommand == "SuperMove" (set by your Input Buffer script).

Where You Can See This Visually

While the engine's built-in state graph won't show the directional motions, fighting game developers and dedicated fighting game frameworks (like UFE - Universal Fighting Engine for Unity or custom Unreal Editor Tools) build Move Data Inspectors alongside the state graph. In those inspectors, you define:

* Motion Sequence: 2, 1, 4, 1, 2, 3, 6
* Input Window (Frames): 20 (how long the 214 stays valid in the buffer)
* Lenient / Shortcut Mode: Checked (allows overlapping motions from previous moves or skipping diagonals like 2426)

Would you like to see a simple code example of how an Input Buffer checks for overlapping motions (like 214P → 41236PPP), or how to set up cancel windows using Animation Events? Let me know which engine you prefer!

# ---

No — the M.U.G.E.N engine does not have a built-in visual node editor or flowchart tool; instead, you define stances, attacks, and cancels entirely through plain-text scripts using a Finite State Machine (FSM) structure.

While you do not draw arrows in a visual chart, M.U.G.E.N's architecture works identically to the diagram you wrote, separated across two text files:

1. How M.U.G.E.N Replicates Your Action Map

* States (.cns files): Every stance, idle pose, and attack is assigned a unique number called a Statedef (e.g., Statedef 0 is neutral standing, Statedef 200 is Light Punch, Statedef 1000 is a Special Move).
* Transitions & Cancels (.cmd file): The Command file acts as your branching flowchart. At the bottom of the .cmd file, [State -1] blocks constantly check what state the character is currently in and what buttons are pressed, then force a ChangeState to jump to the next action.

Here is how your exact diagram translates into M.U.G.E.N .cmd logic:

```ini
; Action B: Follow-up from Action A (State 200)
[State -1, Action B]
type = ChangeState
value = 210                 ; Jump to Action B (State 210)
triggerall = command = "y"  ; Input required
trigger1 = stateno = 200    ; Must currently be in Action A
trigger1 = movecontact      ; Only cancels if Action A hit or was blocked

; Action E: Shared cancel from either Action A (200) or Action C (300)
[State -1, Action E]
type = ChangeState
value = 1000                ; Jump to Action E (State 1000)
triggerall = command = "QCF_x"
trigger1 = stateno = 200    ; Branch from Stance A -> Action A
trigger1 = movecontact
trigger2 = stateno = 300    ; Branch from Stance B -> Action C
trigger2 = movecontact
```
Use code with caution.

2. Tools M.U.G.E.N Creators Use Instead

Because M.U.G.E.N is purely code-driven, creators rely on external editors and visualizers to manage complex state trees:

* Fighter Factory (Studio / Ultimate): The industry-standard M.U.G.E.N character editor. While it doesn't draw a flowchart, it organizes all your states into a searchable tree list and includes a real-time debug overlay in-game that displays your current StateNo, Anim, and MoveContact flags so you can trace transitions live.
* External Flowchart Software: Many M.U.G.E.N and I.K.E.M.E.N GO developers map out their character's state numbers first using draw.io, Mermaid.js, or Twine before writing the .cns and .cmd code, using the chart as a reference sheet so they don't lose track of StateNo IDs.

Are you planning to build a character in M.U.G.E.N / I.K.E.M.E.N GO, or are you looking for a game engine with a built-in visual state graph (like Unreal, Unity, or Godot)? Tell me your goal and I can point you to the best workflow or template!
