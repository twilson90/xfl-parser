package xfl.core;

import xfl.core.Types;

class ShapeTween extends Tween {
	static var tempRect:Rectangle = new Rectangle();

	public var morphSegments:Array<MorphSegment> = [];
	public var shapeA(get, never):Shape;
	public var shapeB(get, never):Shape;

	var _shapeA:Shape;
	var _shapeB:Shape;

	function get_shapeA():Shape {
		if (_shapeA == null)
			throw "Shapes must be evaluated first";
		return _shapeA;
	}

	function get_shapeB():Shape {
		if (_shapeB == null)
			throw "Shapes must be evaluated first";
		return _shapeB;
	}

	public function evaluate(fromShape:Shape, toShape:Shape) {
		if (_shapeA != null)
			return;
		_shapeA = new Shape(null);
		_shapeB = new Shape(null);
		for (s in morphSegments) {
			var lastPointA = s.startPointA;
			var lastPointB = s.startPointB;
			var edge1 = new Edge();
			var edge2 = new Edge();
			for (c in s.curves) {
				switch (c.isLine) {
					case true:
						edge1.edges.push(LINE(lastPointA.x, lastPointA.y, c.anchorPointA.x, c.anchorPointA.y));
						edge2.edges.push(LINE(lastPointB.x, lastPointB.y, c.anchorPointB.x, c.anchorPointB.y));
						lastPointA = c.anchorPointA;
						lastPointB = c.anchorPointB;
					case false:
						edge1.edges.push(CURVE(lastPointA.x, lastPointA.y, c.controlPointA.x, c.controlPointA.y, c.anchorPointA.x, c.anchorPointA.y));
						edge2.edges.push(CURVE(lastPointB.x, lastPointB.y, c.controlPointB.x, c.controlPointB.y, c.anchorPointB.x, c.anchorPointB.y));
						lastPointA = c.anchorPointA;
						lastPointB = c.anchorPointB;
				}
			}
			_shapeA.edges.push(edge1);
			_shapeB.edges.push(edge2);
		}

		copyStyles(fromShape, _shapeA);
		copyStyles(toShape, _shapeB);
	}

	function copyStyles(src:Shape, dest:Shape) {
		var edges1 = src.edges;
		var edges2 = dest.edges;
		var usedFillStyles = new Map<Int, Int>();
		var usedStrokeStyles = new Map<Int, Int>();
		for (e2 in edges2) {
			var best:Edge = null;
			var bestScore = Math.POSITIVE_INFINITY;

			for (e1 in edges1) {
				Rectangle.difference(e1.bounds, e2.bounds, tempRect);
				var diff = Math.abs(tempRect.x) + Math.abs(tempRect.y) + Math.abs(tempRect.width) + Math.abs(tempRect.height);
				if (diff < bestScore) {
					best = e1;
					bestScore = diff;
				}
			}

			var e1 = best;
			// if (bestScore > 10) {
			// 	Rectangle.difference(e1.bounds, e2.bounds, tempRect);
			// 	trace(e2.bounds, bestScore, tempRect);
			// }

			if (e1.fillStyle0 != -1) {
				if (!usedFillStyles.exists(e1.fillStyle0)) {
					var fillStyle = src.fillStyles[e1.fillStyle0];
					usedFillStyles.set(e1.fillStyle0, dest.fillStyles.length);
					dest.fillStyles.push(fillStyle);
				}
				e2.fillStyle0 = usedFillStyles.get(e1.fillStyle0);
			}
			if (e1.fillStyle1 != -1) {
				if (!usedFillStyles.exists(e1.fillStyle1)) {
					var fillStyle = src.fillStyles[e1.fillStyle1];
					usedFillStyles.set(e1.fillStyle1, dest.fillStyles.length);
					dest.fillStyles.push(fillStyle);
				}
				e2.fillStyle1 = usedFillStyles.get(e1.fillStyle1);
			}
			if (e1.strokeStyle != -1) {
				if (!usedStrokeStyles.exists(e1.strokeStyle)) {
					var strokeStyle = src.strokeStyles[e1.strokeStyle];
					usedStrokeStyles.set(e1.strokeStyle, dest.strokeStyles.length);
					dest.strokeStyles.push(strokeStyle);
				}
				e2.strokeStyle = usedStrokeStyles.get(e1.strokeStyle);
			}

			e2.flip();
		}
	}

	public function new() {
		super();
		tweenType = SHAPE;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			morphSegments: morphSegments,
		});
	}
}

class MorphSegment {
	public var startPointA:Point = new Point();
	public var startPointB:Point = new Point();
	public var strokeIndex1:Int = -1; // completely useless
	public var strokeIndex2:Int = -1; // completely useless
	public var fillIndex1:Int = -1; // completely useless
	public var fillIndex2:Int = -1; // completely useless
	public var curves:Array<MorphCurve> = [];

	public function new() {}

	public function toJSON() {
		return {
			startPointA: startPointA,
			startPointB: startPointB,
			strokeIndex1: strokeIndex1,
			strokeIndex2: strokeIndex2,
			fillIndex1: fillIndex1,
			fillIndex2: fillIndex2,
			curves: curves,
		};
	}
}

class MorphCurve {
	public var anchorPointA:Point = new Point();
	public var anchorPointB:Point = new Point();
	public var controlPointA:Point = new Point();
	public var controlPointB:Point = new Point();
	public var isLine:Bool;

	public function new() {}

	public function toJSON() {
		return {
			anchorPointA: anchorPointA,
			anchorPointB: anchorPointB,
			controlPointA: controlPointA,
			controlPointB: controlPointB,
			isLine: isLine,
		};
	}
}
