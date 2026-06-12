package xfl.core;

import xfl.core.Types;

class Edge {
	public var fillStyle0:Int = -1;
	public var fillStyle1:Int = -1;
	public var strokeStyle:Int = -1;
	public var edges:Array<Segment> = [];
	public var hasFillStyle0(get, never):Bool;
	public var hasFillStyle1(get, never):Bool;
	public var hasStrokeStyle(get, never):Bool;

	public var centroid(get, never):Point;
	public var area(get, never):Float;
	public var perimeter(get, never):Float;
	public var bounds(get, never):Rectangle;

	private var _area:Null<Float>;
	private var _centroid:Point;
	private var _perimeter:Null<Float>;
	private var _bounds:Rectangle;

	function get_area() {
		if (_area == null) {
			compute();
		}
		return _area;
	}

	function get_centroid() {
		if (_centroid == null) {
			compute();
		}
		return _centroid;
	}

	function get_perimeter() {
		if (_perimeter == null) {
			compute();
		}
		return _perimeter;
	}

	function get_bounds() {
		if (_bounds == null) {
			compute();
		}
		return _bounds;
	}

	function compute() {
		_area = 0;
		_perimeter = 0.0;
		var cx = 0.0;
		var cy = 0.0;
		_bounds = new Rectangle(Math.NaN, Math.NaN, Math.NaN, Math.NaN);
		for (e in edges) {
			switch (e) {
				case LINE(x0, y0, x1, y1):
					var cross = (x0 * y1 - x1 * y0);
					_area += cross;
					cx += (x0 + x1) * cross;
					cy += (y0 + y1) * cross;
					_perimeter += Utils.hypot(x1 - x0, y1 - y0);
					_bounds.expand(x0, y0);
					_bounds.expand(x1, y1);
				case CURVE(x0, y0, x1, y1, x2, y2):
					var sum = (x0 * y1 - x1 * y0 + x1 * y2 - x2 * y1 + x2 * y0 - x0 * y2);
					var cross = sum * 2 / 3;
					_area += cross;
					cx += (x0 + x1 + x2) * cross;
					cy += (y0 + y1 + y2) * cross;
					_perimeter += Utils.curveLength(x0, y0, x1, y1, x2, y2);
					Utils.curveBounds(x0, y0, x1, y1, x2, y2, _bounds);
			}
		}
		if (_area != 0) {
			var inv = 1 / (3 * _area);
			_centroid = new Point(cx * inv, cy * inv);
		} else {
			_centroid = new Point(0, 0);
		}
	}

	public function new() {}

	private function get_hasFillStyle0():Bool {
		return fillStyle0 != -1;
	}

	private function get_hasFillStyle1():Bool {
		return fillStyle1 != -1;
	}

	private function get_hasStrokeStyle():Bool {
		return strokeStyle != -1;
	}

	public function copy() {
		var e = new Edge();
		e.fillStyle0 = fillStyle0;
		e.fillStyle1 = fillStyle1;
		e.strokeStyle = strokeStyle;
		e.edges = edges.copy();
		return e;
	}

	public function flip() {
		var temp = fillStyle0;
		fillStyle0 = fillStyle1;
		fillStyle1 = temp;
		// edges.reverse();
		// for (i in 0...edges.length) {
		// 	edges[i] = reverseSegment(edges[i]);
		// }
	}

	static public function reverseSegment(e:Segment) {
		return switch (e) {
			case LINE(x0, y0, x1, y1):
				LINE(x1, y1, x0, y0);
			case CURVE(x0, y0, x1, y1, x2, y2):
				CURVE(x2, y2, x1, y1, x0, y0);
		}
	}

	public function toJSON() {
		return {
			fillStyle0: fillStyle0,
			fillStyle1: fillStyle1,
			strokeStyle: strokeStyle,
			edges: Utils.encodeEnumArray(cast edges),
		};
	}

	// 0 = identical
	public function similarity(other:Edge):Float {
		var a = this;
		var b = other;
		var areaDiff = Math.abs(Math.abs(a.area) - Math.abs(b.area));
		var dx = a.centroid.x - b.centroid.x;
		var dy = a.centroid.y - b.centroid.y;
		var centroidDiff = Math.sqrt(dx * dx + dy * dy);
		var perimeterDiff = Math.abs(a.perimeter - b.perimeter);
		var score = (areaDiff * 0.01) + (centroidDiff * 1.0) + (perimeterDiff * 0.01);
		return score;
	}
}
