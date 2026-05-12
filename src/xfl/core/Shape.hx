package xfl.core;

import xfl.core.Types;

class Shape extends Element {
	public var fillStyles:Array<FillStyle> = [];
	public var strokeStyles:Array<StrokeStyle> = [];
	public var edges:Array<Edge> = [];
	public var graph(get, never):EdgeGraph;

	private var _graph:EdgeGraph;

	public function new(parent:Entity) {
		super(SHAPE, parent);
	}

	function get_graph() {
		if (_graph == null) {
			_graph = new EdgeGraph();
			for (edge in edges) {
				for (seg in edge.edges) {
					switch (seg) {
						case LINE(x0, y0, x1, y1):
							_graph.addEdge(x0, y0, x1, y1, edge.fillStyle0, edge.fillStyle1, seg);
						case CURVE(x0, y0, cx, cy, x1, y1):
							_graph.addEdge(x0, y0, x1, y1, edge.fillStyle0, edge.fillStyle1, seg);
					}
				}
			}
		}
		return _graph;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			fillStyles: fillStyles,
			strokeStyles: strokeStyles,
			edges: edges,
		});
	}
}

class Vertex {
	public var x:Float;
	public var y:Float;
	public var edges:Array<HEEdge> = [];

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

class HEEdge {
	public var from:Vertex;
	public var to:Vertex;
	public var fillLeft:Int;
	public var fillRight:Int;
	public var edge:EdgeType;

	public function new(a:Vertex, b:Vertex, fill0:Int, fill1:Int, edge:EdgeType) {
		from = a;
		to = b;
		fillLeft = fill0;
		fillRight = fill1;
		this.edge = edge;
	}
}

class EdgeGraph {
	var vertices:Map<String, Vertex> = new Map();

	public var edges:Array<HEEdge> = [];

	public function new() {}

	function getVertex(x:Float, y:Float):Vertex {
		var k = x + "_" + y;
		var v = vertices.get(k);
		if (v == null) {
			v = new Vertex(x, y);
			vertices.set(k, v);
		}
		return v;
	}

	public function addEdge(x0:Float, y0:Float, x1:Float, y1:Float, fill0:Int, fill1:Int, edge:EdgeType) {
		var a = getVertex(x0, y0);
		var b = getVertex(x1, y1);
		var e = new HEEdge(a, b, fill0, fill1, edge);
		a.edges.push(e);
		b.edges.push(e);
		edges.push(e);
	}

	static inline function usesFill(e:HEEdge, fill:Int):Bool {
		return e.fillLeft == fill || e.fillRight == fill;
	}

	static inline function edgeDir(e:HEEdge, v:Vertex, fill:Int):{from:Vertex, to:Vertex} {
		if (e.from == v) {
			// edge direction already starts at vertex
			if (e.fillLeft == fill)
				return {from: e.from, to: e.to};
			else
				return {from: e.to, to: e.from};
		} else {
			// reverse
			if (e.fillLeft == fill)
				return {from: e.to, to: e.from};
			else
				return {from: e.from, to: e.to};
		}
	}

	static inline function isReversed(e:HEEdge, at:Vertex, fill:Int):Bool {
		if (e.from == at)
			return e.fillLeft == fill;
		else
			return e.fillRight == fill;
	}

	static inline function angle(ax:Float, ay:Float, bx:Float, by:Float):Float {
		return Math.atan2(by - ay, bx - ax);
	}

	static inline function angleDiff(a:Float, b:Float):Float {
		var d = b - a;
		while (d <= -Math.PI)
			d += Math.PI * 2;
		while (d > Math.PI)
			d -= Math.PI * 2;
		return d;
	}

	function getNext(current:ActiveEdge, outEdges:Map<Vertex, Array<ActiveEdge>>):ActiveEdge {
		var v = current.end;
		var list = outEdges.get(v);
		if (list == null || list.length == 0)
			return null;

		// incoming direction (from current.end back to current.start)
		var inAngle = current.angle + Math.PI;
		inAngle %= 2 * Math.PI;
		if (inAngle < 0)
			inAngle += 2 * Math.PI;

		var best:ActiveEdge = null;
		var bestAngle:Float = -1;
		for (ae in list) {
			// No need to skip "current" because current does not start at v
			if (ae.angle < inAngle && (best == null || ae.angle > bestAngle)) {
				best = ae;
				bestAngle = ae.angle;
			}
		}
		if (best == null) {
			// wrap around: take the largest angle (last in sorted order)
			best = list[list.length - 1];
		}
		return best;
	}

	function addDir(start:Vertex, end:Vertex, he:HEEdge, reversed:Bool, activeEdges:Array<ActiveEdge>, outEdges:Map<Vertex, Array<ActiveEdge>>) {
		var dx = end.x - start.x;
		var dy = end.y - start.y;
		var angle = Math.atan2(dy, dx);
		if (angle < 0)
			angle += 2 * Math.PI;
		var ae = new ActiveEdge(start, end, angle, he, reversed);
		activeEdges.push(ae);
		var list = outEdges.get(start);
		if (list == null) {
			list = [];
			outEdges.set(start, list);
		}
		list.push(ae);
	}

	public static function reverseEdge(edge:Types.EdgeType) {
		return switch (edge) {
			case LINE(x0, y0, x1, y1):
				LINE(x1, y1, x0, y0);
			case CURVE(x0, y0, x1, y1, x2, y2):
				CURVE(x2, y2, x1, y1, x0, y0);
		}
	}

	static function sortByAngle(a:ActiveEdge, b:ActiveEdge) {
		return a.angle < b.angle ? -1 : (a.angle > b.angle ? 1 : 0);
	}

	public function getFillContours(fill:Int) {
		// ---- Build all active directed edges for the given fill ----
		var activeEdges:Array<ActiveEdge> = [];
		var outEdges:Map<Vertex, Array<ActiveEdge>> = new Map();

		for (he in edges) {
			// ignore edges that don't separate regions
			if (he.fillLeft == he.fillRight)
				continue;
			// effectively the same result as above?
			// if (he.fillLeft == fill && he.fillRight == fill)
			// continue
			if (he.fillLeft == fill)
				addDir(he.from, he.to, he, false, activeEdges, outEdges);
			if (he.fillRight == fill)
				addDir(he.to, he.from, he, true, activeEdges, outEdges);
		}

		// ---- Sort outgoing edges at each vertex by angle ----
		for (list in outEdges) {
			list.sort(sortByAngle);
		}

		// ---- Extract all contours ----
		var contours:Array<Array<EdgeType>> = [];
		for (start in activeEdges) {
			if (start.used)
				continue;

			var contour:Array<EdgeType> = [];
			var current:ActiveEdge = start;
			while (!current.used) {
				current.used = true;
				var e = current.reversed ? reverseEdge(current.edge.edge) : current.edge.edge;
				contour.push(e);
				var next = getNext(current, outEdges);
				if (next == null)
					break;
				if (next == start) {
					// closed the loop without adding the start point again
					break;
				}
				current = next;
			}
			if (contour.length > 2) {
				contours.push(contour);
			}
		}
		return contours;
	}
}

// ---- Helper structure for an active directed edge ----
class ActiveEdge {
	public var start:Vertex;
	public var end:Vertex;
	public var angle:Float; // direction angle from start to end in [0, 2π)
	public var edge:HEEdge; // reference to the original half‑edge
	public var used:Bool;
	public var reversed:Bool;

	public function new(start:Vertex, end:Vertex, angle:Float, edge:HEEdge, reversed:Bool) {
		this.start = start;
		this.end = end;
		this.angle = angle;
		this.edge = edge;
		this.reversed = reversed;
	}
}
