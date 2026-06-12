package xfl.core;

import xfl.Set;
import xfl.core.Types;

class Shape extends Element {
	public var fillStyles:Array<FillStyle> = [];
	public var strokeStyles:Array<StrokeStyle> = [];
	public var edges:Array<Edge> = [];
	public var isFloating:Bool = false;
	public var graph(get, never):EdgeGraph;
	public var buffer:Dynamic;

	var _graph:EdgeGraph;

	public function new(parent:Entity) {
		super(SHAPE, parent);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			fillStyles: fillStyles,
			strokeStyles: strokeStyles,
			edges: edges,
		});
	}

	public function addFillStyle(fillStyle:FillStyle) {
		for (i in 0...fillStyles.length) {
			var fs = fillStyles[i];
			if (fs.hash == fillStyle.hash) {
				return i;
			}
		}
		fillStyles.push(fillStyle);
		return fillStyles.length - 1;
	}

	public function addStrokeStyle(strokeStyle:StrokeStyle) {
		for (i in 0...strokeStyles.length) {
			var ss = strokeStyles[i];
			if (ss.hash == strokeStyle.hash) {
				return i;
			}
		}
		strokeStyles.push(strokeStyle);
		return strokeStyles.length - 1;
	}

	// ---------------------------------------------------------------------------

	public static function evaluateMorphShape(fromShape:Shape, targetShape:Shape, tween:ShapeTween, t:Float):Shape {
		if (fromShape == null) {
			return null;
		}
		if (t == 0 || targetShape == null) {
			return fromShape;
		} else if (t == 1) {
			return targetShape;
		}
		tween.evaluate(fromShape, targetShape);
		var shapeA = tween.shapeA;
		var shapeB = tween.shapeB;
		return shapeA.lerp(shapeB, t);
	}

	public function lerp(shapeB:Shape, t:Float) {
		var lerpShape = new Shape(null);
		for (i in 0...edges.length) {
			var ea = edges[i];
			var eb = shapeB.edges[i];
			var edge = lerpEdge(ea, eb, this, shapeB, lerpShape, t);
			lerpShape.edges.push(edge);
		}
		return lerpShape;
	}

	static function createShape(edge:Edge, fillStyle0:FillStyle, fillStyle1:FillStyle, strokeStyle:StrokeStyle, t:Float = 1) {
		var shape = new Shape(null);
		edge = edge.copy();
		if (fillStyle0 != null) {
			edge.fillStyle1 = shape.fillStyles.length;
			shape.fillStyles.push(fillStyle0.copy());
		}
		if (fillStyle1 != null) {
			edge.fillStyle1 = shape.fillStyles.length;
			shape.fillStyles.push(fillStyle1.copy());
		}
		if (strokeStyle != null) {
			edge.strokeStyle = shape.strokeStyles.length;
			shape.strokeStyles.push(strokeStyle.copy());
		}
		shape.edges = [edge];
		shape.colorTransform.alphaMultiplier = t;
		return shape;
	}

	static function lerpEdge(edgeA:Edge, edgeB:Edge, shapeA:Shape, shapeB:Shape, shapeTarget:Shape, t:Float) {
		var e = new Edge();
		var x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float;
		for (i in 0...edgeA.edges.length) {
			var a = edgeA.edges[i];
			var b = edgeB.edges[i];
			switch (a) {
				case LINE(ax0, ay0, ax1, ay1):
					switch (b) {
						case LINE(bx0, by0, bx1, by1):
							x0 = Utils.lerp(ax0, bx0, t);
							y0 = Utils.lerp(ay0, by0, t);
							x1 = Utils.lerp(ax1, bx1, t);
							y1 = Utils.lerp(ay1, by1, t);
							e.edges.push(LINE(x0, y0, x1, y1));
						case CURVE(bx0, by0, bx1, by1, bx2, by2):
							var acx = (ax0 + ax1) * 0.5;
							var acy = (ay0 + ay1) * 0.5;
							x0 = Utils.lerp(ax0, bx0, t);
							y0 = Utils.lerp(ay0, by0, t);
							x1 = Utils.lerp(acx, bx1, t);
							y1 = Utils.lerp(acy, by1, t);
							x2 = Utils.lerp(ax1, bx2, t);
							y2 = Utils.lerp(ay1, by2, t);
							e.edges.push(CURVE(x0, y0, x1, y1, x2, y2));
					}

				case CURVE(ax0, ay0, ax1, ay1, ax2, ay2):
					switch (b) {
						case CURVE(bx0, by0, bx1, by1, bx2, by2):
							x0 = Utils.lerp(ax0, bx0, t);
							y0 = Utils.lerp(ay0, by0, t);
							x1 = Utils.lerp(ax1, bx1, t);
							y1 = Utils.lerp(ay1, by1, t);
							x2 = Utils.lerp(ax2, bx2, t);
							y2 = Utils.lerp(ay2, by2, t);
							e.edges.push(CURVE(x0, y0, x1, y1, x2, y2));
						case LINE(bx0, by0, bx1, by1):
							var bcx = (bx0 + bx1) * 0.5;
							var bcy = (by0 + by1) * 0.5;
							x0 = Utils.lerp(ax0, bx0, t);
							y0 = Utils.lerp(ay0, by0, t);
							x1 = Utils.lerp(ax1, bcx, t);
							y1 = Utils.lerp(ay1, bcy, t);
							x2 = Utils.lerp(ax2, bx1, t);
							y2 = Utils.lerp(ay2, by1, t);
							e.edges.push(CURVE(x0, y0, x1, y1, x2, y2));
					}
			}
			if (edgeA.fillStyle0 != -1 || edgeB.fillStyle0 != -1) {
				var fillStyle0 = lerpFillStyle(shapeA.fillStyles[edgeA.fillStyle0], shapeB.fillStyles[edgeB.fillStyle0], t);
				e.fillStyle0 = shapeTarget.addFillStyle(fillStyle0);
			}
			if (edgeA.fillStyle1 != -1 || edgeB.fillStyle1 != -1) {
				var fillStyle1 = lerpFillStyle(shapeA.fillStyles[edgeA.fillStyle1], shapeB.fillStyles[edgeB.fillStyle1], t);
				e.fillStyle1 = shapeTarget.addFillStyle(fillStyle1);
			}
			if (edgeA.strokeStyle != -1 || edgeB.strokeStyle != -1) {
				var strokeStyle = lerpStrokeStyle(shapeA.strokeStyles[edgeA.strokeStyle], shapeB.strokeStyles[edgeB.strokeStyle], t);
				e.strokeStyle = shapeTarget.addStrokeStyle(strokeStyle);
			}
		}
		return e;
	}

	public static function lerpFillStyle(fillStyleA:FillStyle, fillStyleB:FillStyle, t:Float) {
		var result:FillStyle = fillStyleA.copy();
		switch (fillStyleA.fill._type) {
			case SOLID:
				var fillA:SolidFill = cast fillStyleA.fill;
				switch (fillStyleB.fill._type) {
					case SOLID:
						var fillB:SolidFill = cast fillStyleB.fill;
						result.fill = fillA.copy().lerp(fillB, t);
					case GRADIENT:
						var fillB:GradientFill = cast fillStyleB.fill;
						result = fillStyleB.copy();
						result.fill = fillA.toGradientFill(fillB).lerp(fillB, t);
					case BITMAP:
					default:
				}
			case GRADIENT:
				var fillA:GradientFill = cast fillStyleA.fill;
				switch (fillStyleB.fill._type) {
					case SOLID:
						var fillB:SolidFill = cast fillStyleB.fill;
						result.fill = fillA.lerp(fillB.toGradientFill(fillA), t);
					case GRADIENT:
						var fillB:GradientFill = cast fillStyleB.fill;
						result.fill = fillA.copy().lerp(fillB, t);
					case BITMAP:
					default:
				}
			case BITMAP:
			default:
		}
		return result;
	}

	public static function lerpStrokeStyle(strokeStyleA:StrokeStyle, strokeStyleB:StrokeStyle, t:Float) {
		if (strokeStyleA == null) {
			strokeStyleA = strokeStyleB.copy();
			strokeStyleA.weight = 0;
			strokeStyleA.fillStyle.fill.fade(0);
		}
		if (strokeStyleB == null) {
			strokeStyleB = strokeStyleA.copy();
			strokeStyleB.weight = 0;
			strokeStyleB.fillStyle.fill.fade(0);
		}

		var result = strokeStyleA.copy();
		result.weight = Utils.lerp(strokeStyleA.weight, strokeStyleB.weight, t);
		result.fillStyle = lerpFillStyle(strokeStyleA.fillStyle, strokeStyleB.fillStyle, t);
		return result;
	}

	// ---------------------------------------------------------------------------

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
	public var segment:Segment;

	public function new(from:Vertex, to:Vertex, fillLeft:Int, fillRight:Int, segment:Segment) {
		this.from = from;
		this.to = to;
		this.fillLeft = fillLeft;
		this.fillRight = fillRight;
		this.segment = segment;
	}
}

class EdgeGraph {
	var vertices:Map<String, Vertex> = new Map();
	var fillContours:Map<Int, Array<Array<Segment>>> = new Map();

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

	public function addEdge(x0:Float, y0:Float, x1:Float, y1:Float, fill0:Int, fill1:Int, edge:Segment) {
		var a = getVertex(x0, y0);
		var b = getVertex(x1, y1);
		var e = new HEEdge(a, b, fill0, fill1, edge);
		a.edges.push(e);
		b.edges.push(e);
		edges.push(e);
	}

	static inline function angle(ax:Float, ay:Float, bx:Float, by:Float):Float {
		return Math.atan2(by - ay, bx - ax);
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
		if (!outEdges.exists(start)) {
			outEdges.set(start, []);
		}
		outEdges.get(start).push(ae);
	}

	public static function reverseSegment(edge:Types.Segment) {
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
		if (!fillContours.exists(fill)) {
			// ---- Build all active directed edges for the given fill ----
			var activeEdges:Array<ActiveEdge> = [];
			var outEdges:Map<Vertex, Array<ActiveEdge>> = new Map();

			for (he in edges) {
				// ignore edges that don't separate regions
				if (he.fillLeft == he.fillRight)
					continue;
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
			var contours:Array<Array<Segment>> = [];
			for (start in activeEdges) {
				if (start.used)
					continue;

				var contour:Array<Segment> = [];
				var current:ActiveEdge = start;
				while (!current.used) {
					current.used = true;
					var e = current.reversed ? reverseSegment(current.edge.segment) : current.edge.segment;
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
			fillContours.set(fill, contours);
		}
		return fillContours.get(fill);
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
